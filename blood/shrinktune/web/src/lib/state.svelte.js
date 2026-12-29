// The page only shows the queue. Paths and every file operation belong to the Blood side.
import { flushSync } from 'svelte';
import { extension, live, KINDS, FORMATS } from './format.js';

export const TABS = ['video', 'mp3', 'image'];
// `files` is append-only: the index is the id shared with the program.
export const app = $state({
  files: [], pictures: [], folder: '', missing: false, unusable: false,
  recycle: false, codec: 'av1', level: 'medium', rate: '192',   // all reset every time the app opens
  tab: 'video', side: 1, format: 'avatar', quality: 80, current: 0, glide: false, dragging: false
});

const host = () => window.chrome?.webview;
export const post = message => host()?.postMessage(message);

// The program reads the kind, then the ids, then the files, in this order.
function send(kind, rows) {
  // In groups, so the program reads one group before the next arrives.
  for (let i = 0; i < rows.length; i += 200) {
    const group = rows.slice(i, i + 200);
    post('kind:' + kind);
    post('add:' + app.files.length);
    app.files.push(...group);
    host()?.postMessageWithAdditionalObjects('files', group.map(r => r.file));
  }
}
const row = (file, tab) => ({ file, tab, name: file.name, bytes: file.size, state: 'waiting', p: 0, detail: '', fresh: false });

let pictureIds = 0;
export function add(list) {
  const rows = [...list].map(f => row(f, app.tab));
  const good = rows.filter(r => KINDS[app.tab].includes(extension(r.name)));
  if (app.tab === 'image') app.files.forEach(f => { if (f.tab === 'image' && f.state === 'unsupported') f.state = 'gone'; });
  rows.filter(r => !good.includes(r)).forEach(r => { r.state = 'unsupported'; app.files.push(r); });
  if (app.tab === 'image') {
    // Pictures wait for a format and a frame: nothing is sent until Save copy.
    good.forEach(r => app.pictures.push({ id: ++pictureIds, file: r.file, url: URL.createObjectURL(r.file), frames: {}, ratio: 0, saved: {} }));
    if (good.length) app.current = app.pictures.length - good.length;
  } else send(app.tab, good);
}

export function receive(data) {
  const [id, state, ...rest] = data.split('|'), detail = rest.join('|');
  if (state === 'folder' || state === 'unusable') { app.folder = detail; app.unusable = state === 'unusable'; return; }
  if (state === 'missing') { app.missing = true; return; }
  const f = app.files[+id];
  if (!f) return;
  if (state === 'duplicate') { f.state = 'duplicate'; return; }
  if (state === 'done' && f.state !== 'done') f.fresh = true;
  f.state = state; f.detail = detail;
  if (state === 'working') f.p = +detail / 100;
}

export function show(next) {
  if (next === app.tab) return;
  app.side = TABS.indexOf(next) > TABS.indexOf(app.tab) ? 1 : -1;
  app.files.forEach(f => f.fresh = false);
  app.tab = next;
}
export const shown = f => f.tab === app.tab && f.state !== 'duplicate' && f.state !== 'gone';
export const clearFinished = () => app.files.forEach(f => { if (f.tab === app.tab && !live(f)) f.state = 'gone'; });
export function retry(id) {
  const f = app.files[id];
  f.state = 'gone';
  send(f.tab, [row(f.file, f.tab)]);
}
export const cancel = id => post('cancel:' + id);

/* ---- pictures ---- */
// A frame is kept as fractions of the picture, so it does not depend on the window size.
export function frameOf(pic, key) {
  if (pic.frames[key]) return pic.frames[key];
  const r = FORMATS[key].r;
  if (!r || !pic.ratio) return null;
  let w = key === 'avatar' ? .7 : 1, h = w * pic.ratio / r;
  if (h > 1) { w /= h; h = 1; }
  return { x: (1 - w) / 2, y: (1 - h) / 2, w, h };
}
export function moveFrame(pic, key, from, dx, dy, grow) {
  const f = pic.frames[key] ||= { ...from }, r = FORMATS[key].r;
  if (grow) { f.w = Math.max(.05, Math.min(from.w + grow, 1 - from.x, (1 - from.y) * r / pic.ratio)); f.h = f.w * pic.ratio / r; }
  f.x = Math.max(0, Math.min(1 - f.w, from.x + dx)); f.y = Math.max(0, Math.min(1 - f.h, from.y + dy));
}
function request(pic) {
  const f = frameOf(pic, app.format) || { x: 0, y: 0, w: 1, h: 1 };
  const n = v => Math.floor(v * 10000 + 1e-6);
  const x = n(f.x), y = n(f.y), w = Math.min(n(f.w), 10000 - x), h = Math.min(n(f.h), 10000 - y);
  return `img:${app.format}:${app.quality}:${x}:${y}:${w}:${h}`;
}
// A result belongs to one exact request: anything different has not been saved yet.
export const jobOf = pic => app.files[pic.saved[request(pic) + '|' + app.folder]];
export function save(pic) {
  const job = jobOf(pic);
  if (job && (live(job) || job.state === 'done' || job.state === 'kept')) return;
  pic.saved[request(pic) + '|' + app.folder] = app.files.length;
  send(request(pic), [row(pic.file, 'image')]);
  flushSync();   // the button must answer before a second click lands
}
export function removePicture(id) {
  const i = app.pictures.findIndex(p => p.id === id);
  if (i < 0) return;
  URL.revokeObjectURL(app.pictures[i].url);
  app.pictures.splice(i, 1);
  if (app.current > i || app.current >= app.pictures.length) app.current = Math.max(0, app.current - 1);
}
