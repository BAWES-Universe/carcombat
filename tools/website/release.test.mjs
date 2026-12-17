import test from 'node:test';
import assert from 'node:assert/strict';
import { snapshotOf } from './snapshot.mjs';
import { API, detectPlatform, latestRelease, readRelease, watchRelease } from '../../website/release.js';

function fixture(version = '1.2.3') {
  const tag_name = 'v' + version;
  return {
    tag_name, draft: false, prerelease: false, body: 'Release notes',
    assets: ['macos.zip', 'Setup.exe', 'win64.zip', 'Maincloud.zip', 'SHA256SUMS.txt'].map(suffix => {
      const name = suffix.endsWith('.txt') ? suffix : `Junkyard-Heat-${version}-${suffix}`;
      return {
        name, state: 'uploaded', size: 120_001_123, digest: 'sha256:' + 'a'.repeat(64),
        browser_download_url: `https://github.com/BAWES-Universe/carcombat/releases/download/${tag_name}/${name}`
      };
    })
  };
}

test('Windows and universal Mac, explicit choice for phones and other platforms', () => {
  assert.equal(detectPlatform({ platform: 'Win32' }), 'windows');
  assert.equal(detectPlatform({ userAgentData: { platform: 'Windows', mobile: false } }), 'windows');
  assert.equal(detectPlatform({ userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)' }), 'windows');
  assert.equal(detectPlatform({ platform: 'MacIntel' }), 'mac');
  assert.equal(detectPlatform({ userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X)' }), 'mac');
  for (const nav of [
    {}, { platform: 'MacIntel', maxTouchPoints: 5 }, { userAgent: 'iPhone like Mac OS X' },
    { userAgent: 'Android' }, { platform: 'Linux x86_64' },
    { userAgentData: { platform: 'Windows', mobile: true } }
  ]) assert.equal(detectPlatform(nav), null);
});

test('use the versioned portable archives even with server packs and an installer', () => {
  const release = readRelease(fixture('12.30.44'));
  assert.equal(release.version, '12.30.44');
  assert.equal(release.windows.name, 'Junkyard-Heat-12.30.44-win64.zip');
  assert.equal(release.windows.size, 120_001_123);
  assert.equal(release.mac.name, 'Junkyard-Heat-12.30.44-macos.zip');
  assert.equal(release.installer.name, 'Junkyard-Heat-12.30.44-Setup.exe');
  assert.equal(release.mac.sha256, 'a'.repeat(64));
  assert.equal(release.checksums.name, 'SHA256SUMS.txt');
});

test('a missing archive never resolves to the installer, a different release or an external URL', () => {
  for (const change of [
    { name: 'Junkyard-Heat-1.2.3-win64.zip.exe' }, { size: 0 }, { state: 'new' },
    { browser_download_url: fixture('1.0.0').assets[2].browser_download_url },
    { browser_download_url: 'https://github.com.example.org/BAWES-Universe/carcombat' }
  ]) {
    const raw = fixture();
    Object.assign(raw.assets[2], change);
    assert.equal(readRelease(raw).windows, null);
    assert.ok(readRelease(raw).mac);
  }
  for (const invalid of [null, {}, { ...fixture(), draft: true }, { ...fixture(), prerelease: true },
    fixture('0.0.1-beta'), fixture('1.2.3/other')]) assert.equal(readRelease(invalid), null);
});

test('snapshot contains only validated download metadata and expires after one hour', async t => {
  const snapshot = snapshotOf(fixture());
  assert.equal(snapshot.body, undefined);
  assert.equal(snapshot.assets.length, 4);
  assert.deepEqual(readRelease(snapshot), readRelease(fixture()));
  t.mock.method(globalThis, 'fetch', async url => url === API
    ? new Response(null, { status: 429 })
    : Response.json(snapshot));
  assert.equal((await latestRelease()).tag, 'v1.2.3');
  snapshot.checked -= 3600000;
  assert.equal(await latestRelease(), null);
});

test('a newer partial release or a withdrawal must not mix in old archives', async t => {
  const newer = fixture('2.0.0');
  newer.assets.shift();
  let response = Response.json(newer);
  const fetchMock = t.mock.method(globalThis, 'fetch', async () => response);
  const release = await latestRelease();
  assert.equal(release.version, '2.0.0');
  assert.equal(release.mac, null);
  response = new Response(null, { status: 404 });
  assert.equal(await latestRelease(), null);
  assert.equal(fetchMock.mock.callCount(), 2);
});

test('offline, private browsing or a blocked API leaves a permanent fallback', async t => {
  t.mock.method(globalThis, 'fetch', async () => { throw new Error('offline'); });
  assert.equal(await latestRelease(), null);
});

test('refresh on a restored page without polling a hidden tab', async t => {
  globalThis.document = new EventTarget();
  globalThis.window = new EventTarget();
  let now = Date.now();
  t.mock.method(Date, 'now', () => now);
  const fetchMock = t.mock.method(globalThis, 'fetch', async () => Response.json(fixture()));
  const calls = [];
  const stop = watchRelease(result => calls.push(result.tag));
  t.after(() => {
    stop();
    delete globalThis.document;
    delete globalThis.window;
  });
  await new Promise(setImmediate);
  document.hidden = true;
  now += 60_001;
  document.dispatchEvent(new Event('visibilitychange'));
  assert.equal(fetchMock.mock.callCount(), 1);
  document.hidden = false;
  window.dispatchEvent(new Event('pageshow'));
  document.dispatchEvent(new Event('visibilitychange'));
  await new Promise(setImmediate);
  assert.deepEqual(calls, ['v1.2.3', 'v1.2.3']);
});
