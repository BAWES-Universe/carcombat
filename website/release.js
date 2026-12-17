// Shared by the browser and the Pages job. Keep one set of validation rules
// for the live response and for the small outage snapshot.
const REPO = 'BAWES-Universe/carcombat';
const DOWNLOADS = `https://github.com/${REPO}/releases`;
export const RELEASES = `${DOWNLOADS}/latest`;
export const API = `https://api.github.com/repos/${REPO}/releases/latest`;

export function detectPlatform(nav = navigator) {
  const ua = nav.userAgent || '';
  const platform = [nav.userAgentData?.platform, nav.platform, ua].join(' ');
  // Desktop Safari on an iPad can expose MacIntel.
  if (nav.userAgentData?.mobile || /Android|iPhone|iPad|iPod|Mobile/i.test(ua)) return null;
  if (/Mac/i.test(platform)) return nav.maxTouchPoints > 1 ? null : 'mac';
  if (/\bWin(?:32|64|dows)/i.test(platform)) return 'windows';
  return null;
}

export function readRelease(data) {
  const tag = data?.tag_name;
  if (typeof tag !== 'string' || !/^v\d+\.\d+\.\d+$/.test(tag) ||
      data.draft !== false || data.prerelease !== false || !Array.isArray(data.assets)) return null;
  const version = tag.slice(1);
  const prefix = `Junkyard-Heat-${version}`;

  function asset(name) {
    const url = `${DOWNLOADS}/download/${tag}/${name}`;
    const item = data.assets.find(a => a?.name === name);
    if (item?.state !== 'uploaded' || item.browser_download_url !== url ||
        !Number.isSafeInteger(item.size) || item.size <= 0) return null;
    const sha256 = typeof item.digest === 'string' && /^sha256:[a-f0-9]{64}$/.test(item.digest)
      ? item.digest.slice(7) : null;
    return { name, url, size: item.size, sha256 };
  }

  return {
    version, tag,
    windows: asset(`${prefix}-win64.zip`),
    mac: asset(`${prefix}-macos.zip`),
    installer: asset(`${prefix}-Setup.exe`),
    checksums: asset('SHA256SUMS.txt')
  };
}

async function request(url) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 4000);
  try {
    const response = await fetch(url, {
      cache: 'no-cache', credentials: 'omit', referrerPolicy: 'no-referrer',
      signal: controller.signal
    });
    // A 404 is authoritative too. The old release may have been withdrawn.
    if (response.status === 404) return null;
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return await response.json();
  } finally {
    clearTimeout(timeout);
  }
}

export async function latestRelease() {
  try {
    // If a live release is partial, never mix its downloads with an older one.
    return readRelease(await request(API));
  } catch {
    try {
      const snapshot = await request(new URL('release.json', import.meta.url));
      const age = Date.now() - snapshot?.checked;
      if (age >= 0 && age < 60 * 60 * 1000) return readRelease(snapshot);
    } catch { /* Leave the permanent GitHub link available. */ }
    return null;
  }
}

// A player returning to a long-lived tab or a restored page gets a fresh
// lookup. Avoid polling hidden tabs and overlapping calls on focus changes.
export function watchRelease(update) {
  let pending = false;
  let stopped = false;
  let last = 0;
  async function refresh() {
    if (document.hidden || pending || Date.now() - last < 60_000) return;
    pending = true;
    const result = await latestRelease();
    pending = false;
    last = Date.now();
    if (!stopped) update(result);
  }
  refresh();
  const timer = setInterval(refresh, 10 * 60_000);
  document.addEventListener('visibilitychange', refresh);
  window.addEventListener('pageshow', refresh);
  return () => {
    stopped = true;
    clearInterval(timer);
    document.removeEventListener('visibilitychange', refresh);
    window.removeEventListener('pageshow', refresh);
  };
}
