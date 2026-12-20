using System.IO;
using System.Threading;
using Xunit.Runners;

// Runs every test in WindowsAudioSwitcher.Tests.dll and exits 1 when one fails, 2 when none ran.
var assembly = Path.Combine(AppContext.BaseDirectory, "WindowsAudioSwitcher.Tests.dll");
var done = new ManualResetEventSlim();
int passed = 0, failed = 0, skipped = 0;
var gate = new object();
void Say(string line) { lock (gate) Console.Out.WriteLine(line); }

using var runner = AssemblyRunner.WithoutAppDomain(assembly);
runner.OnTestPassed = _ => Interlocked.Increment(ref passed);
runner.OnTestSkipped = t => { Interlocked.Increment(ref skipped); Say($"SKIP {t.TestDisplayName}: {t.SkipReason}"); };
runner.OnTestFailed = t =>
{
    Interlocked.Increment(ref failed);
    Say($"FAIL {t.TestDisplayName}\n     {t.ExceptionMessage}\n{t.ExceptionStackTrace}");
};
runner.OnExecutionComplete = _ => done.Set();
runner.Start(new AssemblyRunnerStartOptions { Parallel = false, MaxParallelThreads = 1 });
done.Wait();
while (runner.Status != AssemblyRunnerStatus.Idle) Thread.Sleep(50);
Say($"{passed} passed, {failed} failed, {skipped} skipped");
return failed > 0 ? 1 : passed == 0 ? 2 : 0;
