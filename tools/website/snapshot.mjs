// Only approved download fields enter the artifact. Exclude release HTML,
// uploader metadata, credentials and arbitrary links.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { readRelease } from '../../website/release.js';

export function snapshotOf(raw) {
  const release = readRelease(raw);
  if (!release) return {};
  const assets = [release.windows, release.mac, release.installer, release.checksums]
    .filter(Boolean)
    .map(({ name, url, size, sha256 }) => ({
      name, browser_download_url: url, size,
      state: 'uploaded', digest: sha256 ? `sha256:${sha256}` : null
    }));
  return { checked: Date.now(), tag_name: release.tag, draft: false, prerelease: false, assets };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const snapshot = snapshotOf(JSON.parse(readFileSync(0, 'utf8')));
  if (!snapshot.checked) console.error('::warning::Unknown release format. Keeping GitHub Releases links.');
  console.log(JSON.stringify(snapshot));
}
