import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chapters, drivers, gallery, modes, tracks } from '../../website/game.js';
import { rivals } from '../../website/rivals.js';
import { RELEASES } from '../../website/release.js';

const site = new URL('../../website/', import.meta.url);
const html = readFileSync(new URL('index.html', site), 'utf8');

test('Pages publishes only local game-site files', () => {
  assert.equal(readFileSync(new URL('CNAME', site), 'utf8').trim(), 'junkyardheat.bawes.net');
  assert.ok(existsSync(new URL('.gdignore', site)), 'Godot must ignore the website media');
  assert.ok(html.includes(RELEASES), 'keep a permanent GitHub link when scripts are unavailable');
  for (const entry of readdirSync(site, { withFileTypes: true, recursive: true })) {
    assert.ok(!entry.isSymbolicLink(), `Pages would follow symlink ${entry.name}`);
    assert.doesNotMatch(entry.name, /\.(?:zip|exe|pck|dmg|wasm|pem|key|env)$/i);
  }
});

test('relative page assets resolve on the custom domain and at the GitHub project path', () => {
  // Only local page resources should be loaded from a project subdirectory.
  const base = new URL('https://bawes-universe.github.io/carcombat/');
  const refs = Array.from(html.matchAll(/\s(?:src|href|poster)=["']([^"']+)["']/gi), m => m[1]);
  for (const ref of refs) {
    if (ref.startsWith('#') || /^[a-z]+:/i.test(ref)) continue;
    const url = new URL(ref, base);
    assert.ok(url.href.startsWith(base.href), `Outside the project site: ${ref}`);
    const path = decodeURIComponent(url.pathname.slice(base.pathname.length));
    const file = join(fileURLToPath(site), path || 'index.html');
    assert.ok(existsSync(file) && statSync(file).isFile(), `Missing page asset: ${ref}`);
  }
});

function verify(path) {
  const file = new URL(path, site);
  assert.ok(file.href.startsWith(site.href) && existsSync(file) && statSync(file).size, path);
}

test('the whole cast and all six duel and scene links have local artwork and both languages', () => {
  const playable = drivers.map(d => d.id);
  const mapIds = tracks.map(t => t[0]);
  assert.equal(playable.length, 6);
  assert.equal(rivals.length, 26);
  const cast = [...drivers, ...rivals];
  assert.equal(new Set(cast.map(d => d.id)).size, 32);
  for (const d of cast) {
    const dir = playable.includes(d.id) ? 'portraits' : 'rivals';
    for (const field of [d.name, d.place, d.role, d.story]) {
      assert.ok(field[0] && field[1], d.id);
    }
    for (const suffix of ['', '-small']) verify('media/' + dir + '/' + d.id + suffix + '.webp');
  }
  for (const id of playable) {
    const c = chapters[id];
    assert.ok(mapIds.includes(c.home) && mapIds.includes(c.scene), id);
    assert.ok(playable.includes(c.rival) && c.rival !== id, id);
    for (const field of [c.title, c.pitch, c.quip]) assert.ok(field[0] && field[1], id);
    for (const suffix of ['', '-small', '-thumb']) verify('media/cars/' + id + suffix + '.webp');
  }
});

test('all 12 venues, gameplay stills, textures, video, sound and social card ship with the site', () => {
  assert.equal(new Set(tracks.map(t => t[0])).size, 12);
  for (const [id] of tracks) {
    verify('media/game/' + id + '-small.webp');
    verify('media/game/' + id + '.webp');
  }
  for (const [id] of gallery) verify('media/game/' + id + '.webp');
  for (const mode of modes) assert.ok(gallery.some(g => g[0] === mode.shot), mode.name);
  for (const file of ['poster.webp', 'share.jpg', 'rev.m4a', 'redline.m4a', 'trailer.mp4']) verify('media/' + file);
  const css = readFileSync(new URL('site.css', site), 'utf8');
  for (const [, path] of css.matchAll(/url\(([^)]+)\)/g)) verify(path);
});

test('the 30-second trailer stays off the initial network path', () => {
  const tag = html.match(/<video\b[^>]*>/)[0];
  assert.match(tag, /preload="none"/);
  assert.doesNotMatch(tag, /\bsrc=|autoplay/);
  assert.doesNotMatch(html, /<source\b/);
  for (const language of ['en', 'ar']) assert.ok(html.includes('srclang="' + language + '"'));
});
