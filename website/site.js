import { chapters, drivers, gallery, modes, tracks } from './game.js';
import { detectPlatform, watchRelease, RELEASES } from './release.js';
import { rivals } from './rivals.js';
import { roadSparks } from './effects.js';

const $ = selector => document.querySelector(selector);
const all = selector => document.querySelectorAll(selector);
const langButton = $('.lang');
const stage = $('.stage');
const film = $('#film');
const player = $('video');
const viewer = $('#viewer');
const duel = $('#duel');
const field = $('#field');
const get = $('#get');
const platform = detectPlatform();
const spark = roadSparks(stage);
const wrap = (index, count) => (index + count) % count;
const asset = id => 'media/cars/' + id;
let ar = false;
const local = (en, arabic) => ar ? arabic : en;
const pick = pair => pair[ar ? 1 : 0];

function menu(open) {
  $('#header').classList.toggle('open', open);
  $('.menu').setAttribute('aria-expanded', open);
  if (open) $('#nav a').focus({preventScroll:true});
}
$('.menu').onclick = () => menu(!$('#header').classList.contains('open'));
$('#nav').onclick = () => menu(false);
document.addEventListener('click', event => {
  if (!event.target.closest('.menu')) menu(false);
});
document.addEventListener('focusin', event => {
  if (!event.target.closest('header')) menu(false);
});
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && $('#header').classList.contains('open')) {
    menu(false);
    $('.menu').focus();
  }
});
const navLinks = Array.from(all('nav a'));
function locate() {
  $('#header').classList.toggle('solid', scrollY > 30);
  const atEnd = window.scrollY + innerHeight >= document.documentElement.scrollHeight - 4;
  const current = atEnd ? navLinks.at(-1)
    : navLinks.filter(a => $(a.hash).getBoundingClientRect().top <= innerHeight * .33).at(-1);
  for (const a of navLinks) {
    if (current === a) a.setAttribute('aria-current', 'location');
    else a.removeAttribute('aria-current');
  }
}
addEventListener('scroll', locate, {passive:true});
addEventListener('resize', locate);
locate();

function swipe(element, action) {
  let start;
  element.addEventListener('touchstart', event => {
    start = event.touches.length === 1 ? event.touches[0] : null;
  }, {passive:true});
  element.addEventListener('touchend', event => {
    if (!start || event.touches.length) return;
    const dx = start.clientX - event.changedTouches[0].clientX;
    const dy = start.clientY - event.changedTouches[0].clientY;
    if (Math.abs(dx) > 45 && Math.abs(dx) > Math.abs(dy)*1.6) action(Math.sign(dx));
    start = null;
  }, {passive:true});
}

// There is no media request or AudioContext until an explicit sound gesture.
const soundButton = $('.sound');
let score, rev, sound = false;
function soundState() {
  const label = sound ? local('Sound on','الصوت مفعّل') : local('Sound off','الصوت مغلق');
  $('.sound-copy').textContent = label;
  soundButton.setAttribute('aria-pressed', sound);
  if (!score) return;
  if (!sound || document.hidden || film.open) {
    score.pause();
    rev.pause();
  } else {
    score.play().catch(error => {
      if (error.name !== 'AbortError') {sound = false; soundState();}
    });
  }
}
soundButton.onclick = () => {
  if (!score) {
    score = new Audio('media/redline.m4a');
    score.loop = true;
    score.volume = .35;
    rev = new Audio('media/rev.m4a');
    rev.volume = .47;
  }
  sound = !sound;
  soundState();
};
document.addEventListener('visibilitychange', soundState);
function revEngine() {
  if (!sound) return;
  rev.currentTime = 0;
  rev.play().catch(() => {});
}

// Keep the last decoded scene on screen until the chosen vehicle is ready.
let selected = 0, request = 0;
const carPath = (id, small) => asset(id)+(small ? '-small' : '')+'.webp';
function renderDriver() {
  const d = drivers[selected];
  for (const list of [$('#rides'),$('#faces')]) {
    Array.from(list.children).forEach((button,i) => {
      const driver = drivers[i];
      button.setAttribute('aria-pressed', i === selected);
      button.title = pick(driver.name)+' · '+driver.car;
      button.setAttribute('aria-label', button.title);
    });
  }
  const chapter = chapters[d.id];
  const [,english,arabic] = tracks.find(t => t[0] === chapter.scene);
  $('#car-name').textContent = pick(d.name)+'  /  '+d.car;
  $('.feature img').src = 'media/portraits/'+d.id+'-small.webp';
  $('.scene-link span').textContent = local(english,arabic);
  $('.profile-link').title = local('Meet ','تعرّف على ')+pick(d.name);
  $('.drivers').style.setProperty('--accent', d.color);
  $('.number').textContent = d.number;
  $('.driver-picture img').src = 'media/portraits/'+d.id+'.webp';
  if (duel.open) renderChapter();
  // Only static strings shipped in game.js enter these templates.
  $('#profile').innerHTML = `
    <h2>${pick(d.name)}</h2>
    <div class="driver-id"><bdi>${d.car} #${d.number}</bdi><i></i>${pick(d.place)} · ${pick(d.role)}</div>
    <p class="story">${pick(d.story)}</p>
    <div class="skill"><b>${d.special}</b><span>${pick(d.effect)}</span></div>`;
  $('.see-car span').textContent = local('View ','شاهد سيارة ')+d.car;
}
async function selectDriver(index) {
  if (selected === index) return;
  selected = index;
  const ticket = ++request;
  const d = drivers[index];
  renderDriver();
  const next = new Image();
  next.alt = pick(d.name)+' · '+d.car+' #'+d.number;
  next.id = 'keyart';
  next.sizes = $('#keyart').sizes;
  next.srcset = carPath(d.id,true)+' 1080w, '+carPath(d.id,false)+' 1920w';
  next.src = carPath(d.id,false);
  try { await next.decode(); }
  catch {
    if (ticket === request) {
      selected = Number($('#keyart').dataset.index || 0);
      renderDriver();
    }
    return;
  }
  if (ticket !== request) return;
  const prev = $('#keyart');
  prev.removeAttribute('id');
  prev.alt = '';
  next.dataset.index = index;
  next.className = 'enter';
  prev.after(next);
  setTimeout(() => prev.remove(), 565);
  spark(d.color);
  revEngine();
}
function cycleDriver(direction) {selectDriver(wrap(selected+direction, drivers.length));}
function selector(list, portraits) {
  drivers.forEach((d,i) => {
    const button = document.createElement('button');
    button.className = portraits ? 'face' : 'ride';
    const src = portraits ? 'media/portraits/'+d.id+'-small.webp' : asset(d.id)+'-thumb.webp';
    button.innerHTML = '<span><img alt="" '+(portraits ? 'loading="lazy"' : '')+' src="'+src+'"></span>';
    button.onclick = () => selectDriver(i);
    list.append(button);
  });
  list.onkeydown = event => {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    event.preventDefault();
    cycleDriver(event.key === 'ArrowRight' ? 1 : -1);
    list.children[selected].focus({preventScroll:true});
  };
}
selector($('#rides'),false);
selector($('#faces'),true);
$('.rides .next').onclick = () => cycleDriver(1);
$('.rides .prev').onclick = () => cycleDriver(-1);
swipe(stage,cycleDriver);
swipe($('#drivers'),cycleDriver);

let activeMode = 0;
function showMode(n) {
  activeMode = n;
  all('.mode').forEach((element,i) => {
    element.querySelector('button').setAttribute('aria-expanded', n === i);
    element.querySelector('p').hidden = n !== i;
  });
  $('.still img').src = 'media/game/'+modes[n].shot+'.webp';
}
function renderGame() {
  renderDriver();
  $('#mode-list').replaceChildren();
  modes.forEach((mode,i) => {
    const item = document.createElement('div');
    item.className = 'mode';
    item.innerHTML = `<button class="mode-heading" aria-controls="mode${i}">
      <small>0${i+1}</small><span>${mode.name}</span><svg aria-hidden="true"><use href="#arrow"/></svg>
      </button><p id="mode${i}">${pick(mode.copy)}</p>`;
    item.querySelector('button').onclick = () => showMode(i);
    $('#mode-list').append(item);
  });
  showMode(activeMode);
  const reel = $('#tracks');
  reel.replaceChildren();
  tracks.forEach(([id,name,title,tip,arabic],i) => {
    const btn = document.createElement('button');
    btn.className = 'track';
    btn.innerHTML = `<img loading="lazy" width="640" height="360" src="media/game/${id}-small.webp" alt="">
      <svg aria-hidden="true"><use href="#expand"/></svg>
      <span class="track-info" dir="${ar ? 'rtl' : 'ltr'}"><span class="track-title">${local(name,title)}</span>
      <span class="track-copy">${local(tip,arabic)}</span></span>`;
    btn.onclick = () => openViewer(tracks,i);
    reel.append(btn);
  });
  trackArrows();
}
function trackArrows() {
  const reel = $('#tracks');
  $('.controls .prev').disabled = reel.scrollLeft <= 1;
  $('.controls .next').disabled = reel.scrollLeft+reel.clientWidth >= reel.scrollWidth-1;
}
$('#tracks').onscroll = trackArrows;
addEventListener('resize',trackArrows);
function scrollTracks(dir) {
  const reel = $('#tracks');
  reel.scrollBy({left:dir * (reel.children[1].offsetLeft - reel.children[0].offsetLeft),
    behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth'});
}
$('.controls .next').onclick = () => scrollTracks(1);
$('.controls .prev').onclick = () => scrollTracks(-1);

for (const panel of all('dialog')) {
  panel.addEventListener('close', () => resetShare(panel));
  panel.querySelector('[data-close]').onclick = () => panel.close();
  panel.onclick = e => {
    const box = panel.getBoundingClientRect();
    if (e.target === panel && (e.clientX < box.left || e.clientX > box.right ||
      e.clientY < box.top || e.clientY > box.bottom)) panel.close();
  };
}
$('[data-film]').onclick = event => {
  event.preventDefault();
  film.showModal();
  soundState();
  if (!player.src) {
    player.poster = 'media/poster.webp';
    player.src = 'media/trailer.mp4';
  }
  player.play().catch(() => {});
};
film.onclose = () => {
  player.pause();
  player.currentTime = 0;
  soundState();
};
let album, viewing;
function viewImage(change) {
  viewing = wrap(viewing+change, album.length);
  const [name,english,arabic] = album[viewing];
  $('#view-title').textContent = local(english,arabic);
  $('#viewer img').src = 'media/game/'+name+'.webp';
  $('#viewer img').alt = local(english,arabic);
  resetShare(viewer);
  $('#viewer output').textContent = (viewing+1)+' / '+album.length;
}
function openViewer(items,index) {
  album = items;
  viewing = index;
  viewImage(0);
  viewer.showModal();
}
$('.still').onclick = () => openViewer(gallery, gallery.findIndex(s => s[0] === modes[activeMode].shot));
$('#viewer .next').onclick = () => viewImage(1);
$('#viewer .prev').onclick = () => viewImage(-1);
viewer.onkeydown = e => {
  if (e.key === 'ArrowLeft') viewImage(-1);
  if (e.key === 'ArrowRight') viewImage(1);
};
swipe(viewer,viewImage);
$('.scene-link').onclick = () => {
  const scene = chapters[drivers[selected].id].scene;
  openViewer(tracks, tracks.findIndex(t => t[0] === scene));
};

// The playable cast, their home duels and the hero share one selection.
// No racing results or spoilers. The first two lines are from each duel.
function renderChapter() {
  const lead = drivers[selected];
  const c = chapters[lead.id];
  const rival = drivers.find(d => d.id === c.rival);
  const [,en,arabic] = tracks.find(t => t[0] === c.home);
  $('.duel-frame').style.backgroundImage = 'url(media/game/'+c.home+'.webp)';
  $('.lead').src = 'media/portraits/'+lead.id+'.webp';
  $('.opponent').src = 'media/portraits/'+rival.id+'.webp';
  $('.venue').textContent = local(en,arabic);
  $('#story-title').textContent = pick(c.title);
  resetShare(duel);
  $('#duel output').textContent = (selected+1)+' / '+drivers.length;
  $('.exchange').replaceChildren();
  for (const [character,lines] of [[lead,c.pitch],[rival,c.quip]]) {
    const line = document.createElement('p');
    const name = document.createElement('strong');
    name.textContent = pick(character.name);
    name.style.color = character.color;
    line.append(name,document.createTextNode(pick(lines)));
    $('.exchange').append(line);
  }
  duel.scrollTop = 0;
}
$('.chapter-link').onclick = () => {
  renderChapter();
  duel.showModal();
};
$('#duel .prev').onclick = () => cycleDriver(-1);
$('#duel .next').onclick = () => cycleDriver(1);
duel.onkeydown = event => {
  if (event.key === 'ArrowLeft') cycleDriver(-1);
  if (event.key === 'ArrowRight') cycleDriver(1);
};
swipe(duel, cycleDriver);

// Guest portraits download only when the visitor opens the field.
let guest = 0;
const grid = $('.rival-grid');
function showRival(index) {
  resetShare(field);
  guest = wrap(index,rivals.length);
  const r = rivals[guest];
  field.style.setProperty('--paint',r.color);
  $('.rival-art img').src = 'media/rivals/'+r.id+'.webp';
  $('.rival-info h2').textContent = pick(r.name);
  $('.rival-id').textContent = '#'+r.number+' / '+pick(r.place)+' · '+pick(r.role);
  $('.rival-info p').textContent = pick(r.story);
  $('#field output').textContent = (guest+1)+' / '+rivals.length;
  Array.from(grid.children).forEach((btn,i) => {
    btn.setAttribute('aria-pressed', i === guest);
    btn.title = pick(rivals[i].name);
    btn.setAttribute('aria-label', btn.title);
    btn.tabIndex = i === guest ? 0 : -1;
  });
}
function openField(index) {
  if (!grid.childElementCount) {
    rivals.forEach((r,i) => {
      const btn = document.createElement('button');
      btn.innerHTML = '<img alt="" src="media/rivals/'+r.id+'-small.webp">';
      btn.onclick = () => showRival(i);
      grid.append(btn);
    });
  }
  showRival(index);
  field.showModal();
  field.scrollTop = 0;
}
$('.field-link').onclick = () => openField(guest);
$('#field .prev').onclick = () => showRival(guest-1);
$('#field .next').onclick = () => showRival(guest+1);
field.onkeydown = event => {
  if (!['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'].includes(event.key)) return;
  event.preventDefault();
  const columns = getComputedStyle(grid).gridTemplateColumns.split(' ').length;
  const step = {ArrowLeft:-1, ArrowRight:1, ArrowUp:-columns, ArrowDown:columns};
  showRival(guest+step[event.key]);
  grid.children[guest].focus({preventScroll:true});
};
swipe($('.rival-body'), dir => showRival(guest+dir));

// Deep links point at specific in-game chapters, locations and drivers.
// All URL parameters are looked up in the local roster before rendering.
function resetShare(panel) {
  panel.querySelector('.share-url')?.remove();
  const button = panel.querySelector('.share');
  if (button) button.textContent = local('Share','مشاركة');
}
const home = location.hostname.endsWith('.github.io')
  ? location.href.split(/[?#]/)[0] : $('link[rel=canonical]').href;
for (const button of all('.share')) {
  button.onclick = async () => {
    const panel = button.closest('dialog');
    const url = new URL(home);
    if (panel === field) url.searchParams.set('rival',rivals[guest].id);
    if (panel === duel) url.searchParams.set('story',drivers[selected].id);
    if (panel === viewer) url.searchParams.set(album === tracks ? 'arena' : 'shot',album[viewing][0]);
    try {
      if (navigator.share) {
        await navigator.share({url:url.href,title:'Junkyard Heat'});
        return;
      }
      await navigator.clipboard.writeText(url.href);
      button.textContent = local('Copied','تم النسخ');
    } catch (error) {
      if (error.name === 'AbortError') return;
      resetShare(panel);
      const input = document.createElement('input');
      input.className = 'share-url';
      input.value = url.href;
      input.readOnly = true;
      input.setAttribute('aria-label',local('Link','الرابط'));
      panel.append(input);
      input.select();
    }
  };
}

// The primary in-dialog link is a real anchor so the browser handles the
// large ZIP, native download UI, retries and redirects to GitHub's CDN.
let release, system = platform || 'windows';
function renderFile() {
  const mac = system === 'mac';
  const file = release?.[system];
  const target = mac ? 'macOS' : 'Windows';
  const cpu = mac ? 'Apple Silicon + Intel' : '64-bit';
  const selection = target+' · '+cpu;
  for (const b of all('[data-platform]')) b.setAttribute('aria-pressed', b.dataset.platform === system);
  $('.guide.mac').hidden = !mac;
  $('.guide.windows').hidden = mac;
  $('.file-info').textContent = file ? selection+' · '+release.tag+' · '+Math.ceil(file.size/1e6)+' MB' : selection;
  $('#file').href = file?.url ?? RELEASES;
  $('#file span').textContent = file ? local('Download ','تنزيل ')+target+' ZIP' : local('View latest on GitHub','أحدث إصدار على GitHub');
  $('.checksum').hidden = !file || !release?.checksums;
  $('.checksum').href = release?.checksums?.url ?? RELEASES;
  $('.version').textContent = release?.tag || local('Latest release','آخر إصدار');
}
for (const b of all('[data-platform]')) b.onclick = () => {system = b.dataset.platform;renderFile();};
for (const a of all('[data-get]')) a.onclick = event => {
  event.preventDefault();
  system = a.dataset.get || platform || system;
  $('.device-note').hidden = !/Android|iPad|iPhone|Mobile/i.test(navigator.userAgent)
    && !(navigator.maxTouchPoints>1 && /Mac/.test(navigator.platform));
  $('#copy').textContent = local('Copy game link','انسخ رابط اللعبة');
  $('#link').hidden = true;
  renderFile();
  get.showModal();
  get.scrollTop = 0;
};
$('#copy').onclick = async () => {
  const url = home;
  try {
    await navigator.clipboard.writeText(url);
    $('#copy').textContent = local('Link copied','تم نسخ الرابط');
  } catch {
    const field = $('#link');
    field.value = url;
    field.hidden = false;
    field.select();
  }
};
watchRelease(data => {release = data;renderFile();});

const language = {
  copy: Array.from(all('[data-ar]'), node => [node,node.innerHTML]),
  labels: Array.from(all('[data-label]'), node => [node,node.getAttribute('aria-label')])
};
function setLanguage(isArabic) {
  ar = isArabic;
  document.documentElement.lang = local('en','ar');
  document.documentElement.dir = local('ltr','rtl');
  document.title = local('Junkyard Heat — Free car combat for Windows & Mac','Junkyard Heat — قتال سيارات مجاني لويندوز وماك');
  langButton.lang = local('ar','en');
  langButton.textContent = local('عربي','EN');
  langButton.setAttribute('aria-label',local('العربية','English'));
  for (const [element,english] of language.copy) {
    if (ar) element.textContent = element.dataset.ar;
    else element.innerHTML = english;
  }
  for (const [element,label] of language.labels) element.setAttribute('aria-label',local(label,element.dataset.label));
  renderGame();
  soundState();
  renderFile();
}
langButton.onclick = () => {
  setLanguage(!ar);
  try { localStorage.setItem('jh-language',document.documentElement.lang); } catch {}
};
let preference;
try { preference = localStorage.getItem('jh-language'); } catch {}
setLanguage((preference || navigator.language).startsWith('ar'));


function openSharedLink() {
  const q = new URLSearchParams(location.search);
  const story = drivers.findIndex(d => d.id === q.get('story'));
  const rival = rivals.findIndex(r => r.id === q.get('rival'));
  const arena = tracks.findIndex(t => t[0] === q.get('arena'));
  const shot = gallery.findIndex(g => g[0] === q.get('shot'));
  if (story !== -1) {
    selectDriver(story);
    $('.chapter-link').click();
  } else if (rival !== -1) openField(rival);
  else if (arena !== -1) openViewer(tracks,arena);
  else if (shot !== -1) openViewer(gallery,shot);
}
openSharedLink();
