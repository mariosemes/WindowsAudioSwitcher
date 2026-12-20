// Publishes a CI-built Windows Audio Switcher installer on the public Gitea repository
// msemes/WindowsAudioSwitcher-Releases, where installed copies (0.8.0 and later) look for updates
// (src/WindowsAudioSwitcher/Updates/UpdateUrls.cs). The release shape the updater reads:
//   tag v<version>, name <version>, one asset WindowsAudioSwitcher-<version>-setup.exe, and a body
//   with "- SHA-256: `<hex>`" (the updater refuses to run an installer it can't verify).
//
// Checks first, as build/release.ps1's: the version is x.y.z and higher than the latest release,
// neither the release nor the source tag exists yet. Then a draft, the upload checked by size,
// published, and the source tagged v<version>.
//
//   node ci/publish-release.mjs <dir with the installer>              (checks only)
//   PUBLISH=true node ci/publish-release.mjs <dir>                     (publishes)
//
// Env: RELEASE_TOKEN (write:repository), VERSION, COMMIT_SHA (full), RELEASE_NOTES, PUBLISH.
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

const SERVER = 'https://git.mariosem.es/api/v1/repos/msemes';
const RELEASES = `${SERVER}/WindowsAudioSwitcher-Releases`;
const SOURCE = `${SERVER}/WindowsAudioSwitcher`;

const dir = process.argv[2];
const { RELEASE_TOKEN: token, VERSION: version, COMMIT_SHA: commit, RELEASE_NOTES } = process.env;
const publish = process.env.PUBLISH === 'true';
if (!dir || !token || !version || !commit) {
  console.error('usage: RELEASE_TOKEN=... VERSION=... COMMIT_SHA=... node publish-release.mjs <dir>');
  process.exit(2);
}
const auth = { Authorization: `token ${token}` };

async function api(base, method, path, body) {
  const res = await fetch(`${base}${path}`, {
    method,
    headers: { ...auth, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!res.ok && !(method === 'GET' && res.status === 404)) {
    throw new Error(`${method} ${path} -> ${res.status} ${await res.text()}`);
  }
  return res.status === 404 ? null : res.status === 204 ? {} : res.json();
}
const newer = (a, b) => {
  const [x, y] = [a, b].map((v) => v.split('.').map(Number));
  for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] > y[i];
  return false;
};

if (!/^\d+\.\d+\.\d+$/.test(version)) throw new Error(`Version must look like 0.8.0, got '${version}'.`);
const tag = `v${version}`;
const asset = `WindowsAudioSwitcher-${version}-setup.exe`;
const problems = [];

const latest = await api(RELEASES, 'GET', '/releases/latest');
const latestVersion = latest?.tag_name?.replace(/^v/, '') ?? null;
if (latestVersion && !newer(version, latestVersion)) problems.push(`Version ${version} is not higher than the published ${latestVersion}.`);
if (await api(RELEASES, 'GET', `/releases/tags/${encodeURIComponent(tag)}`)) problems.push(`Release ${tag} already exists.`);
const sourceTag = await api(SOURCE, 'GET', `/tags/${encodeURIComponent(tag)}`);
if (sourceTag && sourceTag.commit?.sha !== commit) problems.push(`The source tag ${tag} is already on ${sourceTag.commit?.sha}, not on ${commit}.`);

const installer = await readFile(join(dir, asset));
const sha = createHash('sha256').update(installer).digest('hex');
const sizeMb = (installer.length / 1048576).toFixed(1);
console.log(`Windows Audio Switcher ${version} (latest published ${latestVersion ?? 'none'}): ${asset}, ${sizeMb} MB, SHA-256 ${sha}`);

if (problems.length) {
  if (publish) throw new Error(problems.join('\n'));
  for (const p of problems) console.log(`Dry run, would stop a release: ${p}`);
}
if (!publish) {
  console.log('Dry run: nothing was published.');
  process.exit(0);
}

const notes = (RELEASE_NOTES ?? '').trim();
const body = `## Windows Audio Switcher ${version}\n\n${notes ? `${notes}\n\n` : ''}Download **\`${asset}\`** below and run it. Per-user install, no admin required.\n\n- SHA-256: \`${sha}\`\n- Size: ${sizeMb} MB\n`;
const repo = await api(RELEASES, 'GET', '');
const release = await api(RELEASES, 'POST', '/releases', {
  tag_name: tag,
  target_commitish: repo.default_branch,
  name: version,
  body,
  draft: true,
  prerelease: false,
});
try {
  const form = new FormData();
  form.append('attachment', new Blob([installer], { type: 'application/vnd.microsoft.portable-executable' }), asset);
  const up = await fetch(`${RELEASES}/releases/${release.id}/assets?name=${encodeURIComponent(asset)}`, {
    method: 'POST',
    headers: auth,
    body: form,
  });
  if (!up.ok) throw new Error(`Uploading ${asset} -> ${up.status} ${await up.text()}`);
  const got = await up.json();
  if (got.size !== installer.length) throw new Error(`${asset} arrived with ${got.size} bytes, not ${installer.length}`);
  const done = await api(RELEASES, 'PATCH', `/releases/${release.id}`, { draft: false });
  if (done.draft) throw new Error('The server kept the release as a draft.');
} catch (err) {
  console.error('Publishing failed; removing the draft.');
  await api(RELEASES, 'DELETE', `/releases/${release.id}`).catch(() => {});
  await api(RELEASES, 'DELETE', `/tags/${encodeURIComponent(tag)}`).catch(() => {});
  throw err;
}
if (!sourceTag) await api(SOURCE, 'POST', '/tags', { tag_name: tag, target: commit, message: `Windows Audio Switcher ${version}` });

// Read it back as an installed copy will.
const check = await (await fetch(`${RELEASES}/releases/latest`)).json();
if (check.tag_name !== tag) throw new Error(`Published, but the latest release is ${check.tag_name}, not ${tag}.`);
console.log(`Released Windows Audio Switcher ${version}: https://git.mariosem.es/msemes/WindowsAudioSwitcher-Releases/releases/tag/${tag}`);
