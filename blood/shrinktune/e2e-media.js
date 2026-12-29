// MP3 and Image tabs through the real window, on generated files. Run after build-window.ps1: node e2e-media.js
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), os = require('os'), path = require('path'), crypto = require('crypto');
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'st-media-'));
const src = path.join(root, 'src'), out = path.join(root, 'out');
fs.mkdirSync(src); fs.mkdirSync(out); fs.mkdirSync(path.join(root, 'local'));
const ffmpeg = args => execFileSync('ffmpeg', ['-y', '-v', 'error', ...args]);
const make = (name, args) => ffmpeg([...args, path.join(src, name)]);
make('Canção #1 🎤.mp4', ['-f', 'lavfi', '-i', 'testsrc=size=320x240:rate=24:d=6', '-f', 'lavfi', '-i', 'sine=d=6', '-shortest']);
make('short sound.mp4', ['-f', 'lavfi', '-i', 'testsrc=size=320x240:rate=24:d=10', '-f', 'lavfi', '-i', 'sine=d=5']);
make('grain.jpg', ['-f', 'lavfi', '-i', 'nullsrc=size=1600x1000,geq=r=random(1)*255:g=X/8:b=Y/5', '-frames:v', '1', '-q:v', '1', '-pix_fmt', 'yuvj444p']);
make('grain.png', ['-f', 'lavfi', '-i', "nullsrc=size=600x400,format=rgba,geq=r=random(1)*255:g=random(2)*255:b=128:a='if(lt(X,300),120,255)'", '-frames:v', '1']);
make('mute.mp4', ['-f', 'lavfi', '-i', 'testsrc=size=320x240:rate=24:d=3']);
make('plain.jpg', ['-f', 'lavfi', '-i', 'testsrc2=size=2000x1000', '-frames:v', '1']);
make('big.mp4', ['-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=24:d=5', '-f', 'lavfi', '-i', 'sine=d=5', '-b:v', '6M', '-shortest']);
for (const name of ['light.mp4', 'strong.mp4', 'radio safe.mp4']) fs.copyFileSync(path.join(src, 'big.mp4'), path.join(src, name));
make('logo.png', ['-f', 'lavfi', '-i', 'color=c=red@0.0:size=900x600,format=rgba', '-frames:v', '1']);
// A photo stored sideways: EXIF orientation 6, so it is shown as 1000 x 2000.
const jpeg = fs.readFileSync(path.join(src, 'plain.jpg'));
// Orientation 6 and a GPS block (latitude ref "S").
const tiff = Buffer.from('4d4d002a00000008' + '0002' + '011200030000000100060000' + '882500040000000100000026' + '00000000' +
  '0001' + '000100020000000253000000' + '00000000', 'hex');
const head = Buffer.from([0xff, 0xe1, 0, tiff.length + 8, 0x45, 0x78, 0x69, 0x66, 0, 0]);
fs.writeFileSync(path.join(src, 'sideways.jpg'), Buffer.concat([jpeg.subarray(0, 2), head, tiff, jpeg.subarray(2)]));
const hashes = () => fs.readdirSync(src).map(n => n + ':' + crypto.createHash('sha1').update(fs.readFileSync(path.join(src, n))).digest('hex')).join();
const before = hashes();
const probe = f => execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'stream=codec_name,width,height,pix_fmt:format_tags=comment', '-of', 'csv=p=0', f]).toString().trim().replace(/\r?\n/g, ' ');
const list = dir => fs.existsSync(dir) ? fs.readdirSync(dir, { withFileTypes: true }).filter(e => e.isFile()).map(e => e.name) : [];

const dist = path.join(__dirname, 'dist');
const app = spawn(path.join(dist, 'ShrinkTune.exe'), [], { cwd: dist, stdio: 'ignore', env: { ...process.env,
  LOCALAPPDATA: path.join(root, 'local'), SHRINKTUNE_OUTPUT: out, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS: '--remote-debugging-port=9373' } });
const wait = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const check = (what, ok, got) => { console.log((ok ? 'PASS ' : 'FAIL ') + what + (ok ? '' : ' -> ' + got)); if (!ok) failed++; };
(async () => {
  try {
    let page;
    for (let i = 0; i < 60 && !page; i++) { await wait(500); try { page = (await (await fetch('http://127.0.0.1:9373/json')).json()).find(t => t.type === 'page'); } catch {} }
    if (!page) throw new Error('no page');
    const ws = new WebSocket(page.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let id = 0; const pending = {}, errors = [];
    ws.onmessage = m => { const d = JSON.parse(m.data); if (d.method === 'Runtime.exceptionThrown') errors.push(d.params.exceptionDetails.exception?.description); pending[d.id]?.(d.result); };
    const call = (method, params = {}) => new Promise(r => { pending[++id] = r; ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => (await call('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true })).result.value;
    const pick = async names => {
      const doc = await call('DOM.getDocument');
      const node = await call('DOM.querySelector', { nodeId: doc.root.nodeId, selector: '#picker' });
      await call('DOM.setFileInputFiles', { files: names.map(n => path.join(src, n)), nodeId: node.nodeId });
      await wait(500);
    };
    const idle = async () => { for (let i = 0; i < 120; i++) { await wait(300); if (!await ev('files.some(live)')) return; } };
    const click = async selector => { await ev(`document.querySelector('${selector}').click()`); await wait(400); };
    const openOptions = async () => { await click('[data-options]'); await wait(120); };
    const closeOptions = async () => { await ev("document.querySelector('[data-close-options]').click()"); await wait(320); };
    const setOption = async selector => { await openOptions(); await click(selector); await closeOptions(); };
    const shot = async name => fs.writeFileSync(path.join(root, name + '.png'), Buffer.from((await call('Page.captureScreenshot')).data, 'base64'));
    const states = tab => ev(`files.filter(f => f.tab === '${tab}').map(f => f.state + (f.state === 'failed' ? ' ' + f.detail : '')).join()`);
    await call('Runtime.enable'); await wait(1500);

    const type = await ev("JSON.stringify(['h1', '.tabs button'].map(q => (c => [c.fontFamily.split(',')[0], c.fontStretch])(getComputedStyle(document.querySelector(q)))))");
    check('the display font keeps its narrow shape', type === JSON.stringify([['Anybody', '68%'], ['Anybody', '72%']]), type);
    await click('[data-tab=mp3]');
    await pick(['Canção #1 🎤.mp4', 'mute.mp4']); await idle();
    check('one song saved, the silent video refused', await states('mp3') === 'done,failed no sound could be read from this file', await states('mp3'));
    const radio = path.join(out, 'Radio');
    check('plain ASCII name in Radio', list(radio).join() === 'Cancao 1.mp3', list(radio));
    check('MP3 with the source tag', list(radio).length === 1 && /mp3.*radio:[0-9a-f]{40}/.test(probe(path.join(radio, list(radio)[0]))), list(radio));
    await pick(['Canção #1 🎤.mp4']); await idle();
    check('the same song is not made twice', (await states('mp3')).endsWith(',already') && list(radio).length === 1, await states('mp3'));
    await pick(['short sound.mp4']); await idle();
    check('sound shorter than the picture is accepted', (await states('mp3')).endsWith(',done'), await states('mp3'));
    await shot('mp3');

    await click('[data-tab=image]');
    const saveAs = async format => { await click(`[data-format=${format}]`); await click('#save'); await idle(); };
    await pick(['sideways.jpg']); await wait(800);
    check('the sideways photo is shown upright', await ev("document.getElementById('shot').naturalHeight") === 2000, await ev("document.getElementById('shot').naturalHeight"));
    await click('[data-format=avatar]');
    const top = () => ev("parseFloat(document.getElementById('frame').style.top)");
    const from = await top();
    const at = JSON.parse(await ev("JSON.stringify((r=>({x:r.x+r.width/2,y:r.y+r.height/2}))(document.getElementById('frame').getBoundingClientRect()))"));
    const mouse = (type, y) => call('Input.dispatchMouseEvent', { type, x: at.x, y, button: 'left', buttons: 1, clickCount: 1 });
    await mouse('mousePressed', at.y); await mouse('mouseMoved', at.y - 60); await mouse('mouseReleased', at.y - 60);
    const dragged = await top();
    check('the frame follows the mouse', dragged < from, from + ' -> ' + dragged);
    await call('Input.dispatchKeyEvent', { type: 'keyDown', key: 'ArrowDown', code: 'ArrowDown', windowsVirtualKeyCode: 40 });
    check('the frame follows the arrows', await top() > dragged, await top());
    await saveAs('avatar'); await shot('avatar');
    await saveAs('linkedin');
    await saveAs('youtube');
    await saveAs('light');
    const size = name => fs.existsSync(path.join(out, name)) ? probe(path.join(out, name)) : 'missing';
    check('avatar 800x800', size('sideways (avatar).jpg').startsWith('mjpeg,800,800'), size('sideways (avatar).jpg'));
    check('LinkedIn 1584x396', size('sideways (LinkedIn).jpg').startsWith('mjpeg,1584,396'), size('sideways (LinkedIn).jpg'));
    check('YouTube 2560x1440', size('sideways (YouTube).jpg').startsWith('mjpeg,2560,1440'), size('sideways (YouTube).jpg'));
    check('lighter copy stays upright', ['missing'].includes(size('sideways.jpg')) ? await ev("document.getElementById('status').textContent").then(t => t.includes('Would not get smaller')) : size('sideways.jpg').startsWith('mjpeg,1000,2000'), size('sideways.jpg'));
    await pick(['logo.png']); await wait(800);
    await saveAs('avatar');
    check('transparent PNG becomes a JPEG on white', size('logo (avatar).jpg').startsWith('mjpeg,800,800'), size('logo (avatar).jpg'));
    const pixel = execFileSync('ffmpeg', ['-v', 'error', '-i', path.join(out, 'logo (avatar).jpg'), '-vf', 'scale=1:1,format=rgb24', '-f', 'rawvideo', '-']);
    check('the background is white', pixel[0] > 250 && pixel[1] > 250 && pixel[2] > 250, [...pixel]);
    const shown_ = "(b => [...b.querySelectorAll('.btn-label')].filter(l => getComputedStyle(l).visibility === 'visible').map(l => l.textContent).join() + (b.getAttribute('aria-disabled') === 'true' ? ' (off)' : ''))";
    const button = () => ev(shown_ + "(document.getElementById('save'))");
    check('a saved copy is shown on the button', await button() === 'Saved (off)', await button());
    const look = await ev("JSON.stringify((b => [b.disabled, getComputedStyle(b).boxShadow !== 'none', !!b.querySelector('.btn-done svg'), b.offsetWidth])(document.getElementById('save')))");
    check('the saved button keeps its shadow and draws its check', /^\[false,true,true,\d+\]$/.test(look), look);
    await saveAs('avatar');
    check('clicking again makes no extra copy', !fs.existsSync(path.join(out, 'logo (avatar) (2).jpg')), list(out));
    await ev("document.getElementById('frame').focus()");
    await call('Input.dispatchKeyEvent', { type: 'keyDown', key: 'ArrowRight', code: 'ArrowRight', windowsVirtualKeyCode: 39 });
    check('a new frame brings the button back', await button() === 'Save copy', await button());
    const widthNow = await ev("document.getElementById('save').offsetWidth");
    check('the button keeps its width in every state', look.endsWith(',' + widthNow + ']'), [look, widthNow]);
    await saveAs('avatar');
    check('a second copy is numbered, not replaced', fs.existsSync(path.join(out, 'logo (avatar) (2).jpg')), list(out));
    await shot('image');

    const jobs = () => ev("files.filter(f => f.tab === 'image' && f.state !== 'unsupported' && f.state !== 'gone').length");
    const slide = v => ev("(e => { e.value = " + v + "; e.dispatchEvent(new Event('input', { bubbles: true })); })(document.getElementById('quality'))");
    const arrow = "document.getElementById('frame').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft', bubbles: true }));";
    await slide(70);
    const pressed = await ev("(() => { const b = document.getElementById('save'), n = files.length, label = " + shown_ + "; b.click(); const first = label(b); b.click(); b.click(); b.click(); return first + ' ' + (files.length - n); })()");
    check('four quick clicks make one copy', pressed === 'Saving… (off) 1', pressed);
    await idle();
    await ev(arrow + "document.getElementById('save').click();" + arrow); await idle();
    check('a frame moved while saving is not shown as saved', await button() === 'Save copy', await button());
    await saveAs('avatar'); await click('[data-format=linkedin]'); await slide(60); await click('[data-format=avatar]');
    check('a quality changed on another format frees the button', await button() === 'Save copy', await button());
    await slide(70);
    check('going back to a saved setting shows it as saved', await button() === 'Saved (off)', await button());
    await ev("window.was = folder; folder += '2'; draw()");
    check('another output folder frees the button', await button() === 'Save copy', await button());
    await ev("folder = window.was; draw()");
    check('the editor has a button to add pictures', await ev("!!document.querySelector('#main [data-pick]')"), 'none');
    fs.writeFileSync(path.join(root, 'phone.heic'), 'x');
    await pick(['../phone.heic']);
    check('a refused file is named while a picture is open', await ev("$('main').textContent.includes('phone.heic')"), 'silent');
    await pick(['grain.jpg']); await wait(800);
    await saveAs('light'); await shot('light');
    const bytes = f => fs.existsSync(f) ? fs.statSync(f).size : 0;
    check('a lighter JPEG is written and is smaller', size('grain.jpg').startsWith('mjpeg,1600,1000') && bytes(path.join(out, 'grain.jpg')) < bytes(path.join(src, 'grain.jpg')), size('grain.jpg'));
    await pick(['grain.png']); await wait(800);
    await saveAs('light');
    check('a lighter PNG is a smaller WebP that keeps transparency', /webp,600,400,.*a/.test(size('grain.webp')) && bytes(path.join(out, 'grain.webp')) < bytes(path.join(src, 'grain.png')), size('grain.webp'));
    // Motion runs even when Windows has animations off (owner's choice).
    await call('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
    await click('[data-tab=video]'); await wait(600);
    // Read in one call: the leaving page lasts 150ms, less than two round trips can take on a busy PC.
    const tabSlide = JSON.parse(await ev("new Promise(done => { document.querySelector('[data-tab=mp3]').click(); setTimeout(() => done(JSON.stringify([document.getAnimations().length, !!document.querySelector('.leaving-page')])), 20); })"));
    check('tabs animate with Windows animations off', tabSlide[0] > 1 && tabSlide[1], tabSlide);
    await wait(900);
    check('the old page is gone after the slide', await ev("!document.querySelector('.leaving-page')"), 'still there');
    check('every bar has the full width', await ev("new Set([...document.querySelectorAll('.ghost')].map(g => g.style.width)).size === 1 && document.querySelector('.ghost').style.width === '100%'"), 'uneven');
    check('an MP3 row shows one size', await ev("!document.querySelector('li.done .size s')"), 'two sizes');
    check('footer buttons say what they act on', await ev("$('foot').textContent.includes('Change folder') && $('foot').textContent.includes('Open folder') && $('foot').textContent.includes('Options')"), await ev("$('foot').textContent"));
    check('the footer is one 62px row on MP3', await ev("Math.round(document.querySelector('footer').getBoundingClientRect().height) === 62 && !!document.querySelector('[data-options]')"), await ev("document.querySelector('footer').getBoundingClientRect().height"));
    const rows = await ev("document.querySelectorAll('#main li').length");
    await ev("document.querySelector('[data-retry]').focus(); draw()");
    check('a redraw keeps the keyboard focus', await ev("document.activeElement.dataset.retry !== undefined"), await ev("document.activeElement.outerHTML.slice(0, 80)"));
    // A real press, with a redraw while the button is down, as happens during a conversion.
    const spot = JSON.parse(await ev("JSON.stringify((b=>{b.scrollIntoView({block:'center'});const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2,old:+b.dataset.retry,n:files.length}})(document.querySelector('[data-retry]')))"));
    const press = type => call('Input.dispatchMouseEvent', { type, x: spot.x, y: spot.y, button: 'left', clickCount: 1 });
    await press('mouseMoved'); await wait(300); await press('mousePressed'); await ev('draw()'); await press('mouseReleased'); await idle();
    const after = JSON.parse(await ev("JSON.stringify([files.length, files[" + spot.old + "].state, document.querySelectorAll('#main li').length])"));
    check('try again survives a redraw and replaces the failed row', after[0] === spot.n + 1 && after[1] === 'gone' && after[2] === rows, [spot.n, ...after]);
    await ev("document.querySelector('[data-clear]').click()"); await wait(900);
    check('clear finished empties the list', await ev("!!document.querySelector('#main .empty')"), await ev("$('main').textContent.slice(0, 80)"));
    await click('[data-tab=video]'); await wait(600);
    await pick(['big.mp4']); await idle(); await wait(900);
    const done = JSON.parse(await ev("JSON.stringify([...document.querySelectorAll('#list li.done')].map(li => [li.querySelector('.bar').style.width, li.querySelector('.note').textContent]))"));
    check('a finished video fills its bar and says how much smaller', done.length === 1 && done[0][0] === '100%' && /\d+% smaller/.test(done[0][1]), JSON.stringify(done) + ' ' + await states('video'));
    await shot('video');
    check('the footer is one 62px row on Video', await ev("Math.round(document.querySelector('footer').getBoundingClientRect().height) === 62 && !!document.querySelector('[data-options]')"), await ev("document.querySelector('footer').getBoundingClientRect().height"));
    const pressed_ = key => ev(`document.querySelector('#options-panel [data-${key}][aria-pressed=true]')?.dataset.${key}`);
    await openOptions();
    check('the app opens in Medium', await pressed_('level') === 'medium', await pressed_('level'));
    const panel = JSON.parse(await ev("(() => { const p = document.getElementById('options-panel'), m = document.querySelector('.mask'), r = p.getBoundingClientRect(), w = document.querySelector('.win').getBoundingClientRect(); return JSON.stringify({ mask: m.classList.contains('open'), modal: p.getAttribute('aria-modal'), label: p.getAttribute('aria-labelledby'), offCenter: Math.round((r.left + r.right) / 2 - (w.left + w.right) / 2), focus: document.activeElement.getAttribute('aria-label'), av1: document.querySelector('#options-panel input[value=av1]').checked, h264: document.querySelector('#options-panel input[value=h264]').checked, recycle: document.querySelector('[data-recycle]').getAttribute('aria-checked'), hint: document.getElementById('opts-hint').textContent }); })()"));
    check('Options is a centered modal card with the defaults', panel.mask && panel.modal === 'true' && panel.label === 'options-title' && panel.offCenter === 0 && panel.focus === 'Close options' && panel.av1 && !panel.h264 && panel.recycle === 'false' && panel.hint === 'Hard to notice. About half the size', JSON.stringify(panel));
    await click('[data-level=strong]');
    check('choosing Strong keeps Options open and updates the hint', await ev("JSON.stringify([...document.querySelectorAll('#options-panel .seg button')].map(b => b.textContent.trim() + ':' + b.getAttribute('aria-pressed')))") === JSON.stringify(['Light:false', 'Medium:false', 'Strong:true']) && await ev("document.getElementById('opts-hint').textContent") === 'Softer picture. About a third of the size', await ev("document.getElementById('opts-hint').textContent"));
    await click('[data-recycle]');
    const recOn = await ev("document.querySelector('[data-recycle]').getAttribute('aria-checked')");
    await click('#recycle-lbl');
    const recOff = await ev("document.querySelector('[data-recycle]').getAttribute('aria-checked')");
    check('the Recycle Bin switch toggles by button and label', recOn === 'true' && recOff === 'false', [recOn, recOff]);
    await ev("window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }))"); await wait(300);
    check('Esc closes Options and returns focus to the Options button', await ev("!document.querySelector('.mask').classList.contains('open') && document.activeElement.hasAttribute('data-options')"), await ev("document.activeElement.outerHTML.slice(0, 80)"));
    await openOptions();
    await ev("document.querySelector('.mask').click()"); await wait(300);
    check('clicking the mask closes Options and returns focus', await ev("!document.querySelector('.mask').classList.contains('open') && document.activeElement.hasAttribute('data-options')"), await ev("document.activeElement.outerHTML.slice(0, 80)"));
    for (const level of ['light', 'strong']) { await setOption(`[data-level=${level}]`); await pick([level + '.mp4']); await idle(); }
    const weight = n => fs.existsSync(path.join(out, n)) ? fs.statSync(path.join(out, n)).size : 0;
    check('Strong makes a smaller file than Light', weight('strong.mp4') > 0 && weight('strong.mp4') < weight('light.mp4') * .8, [weight('light.mp4'), weight('strong.mp4')]);
    await click('[data-tab=mp3]'); await wait(600);
    await openOptions();
    check('MP3 opens at 192', await pressed_('rate') === '192', await pressed_('rate'));
    check('MP3 Options shows Quality only', await ev("document.querySelectorAll('#options-panel .opt').length === 1 && document.getElementById('options-panel').textContent.includes('Quality') && !document.querySelector('#options-panel input[name=codec]')"), await ev("document.getElementById('options-panel').textContent"));
    await click('[data-rate="128"]'); await closeOptions();
    await pick(['radio safe.mp4']); await idle();
    const safe = path.join(radio, 'radio safe.mp3');
    const kbps = fs.existsSync(safe) ? execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'stream=bit_rate', '-of', 'csv=p=0', safe]).toString().trim() : list(radio).join();
    check('Radio safe writes 128 kbps', kbps === '128000', kbps);
    // The radio test: the same song in the other rate is a second file; the same rate is not repeated.
    const song = 'Canção #1 🎤.mp4', count_ = () => list(radio).length, had_ = count_();
    await pick([song]); await idle();
    check('a song already at 192 can also be made at 128', count_() === had_ + 1 && (await states('mp3')).endsWith(',done'), list(radio));
    await pick([song]); await idle();
    check('the same song at the same rate is not repeated', count_() === had_ + 1 && (await states('mp3')).endsWith(',already'), await states('mp3'));
    await setOption('[data-rate="192"]'); await pick(['radio safe.mp4']); await idle();
    check('a song made at 128 can also be made at 192', count_() === had_ + 2, list(radio));
    await click('[data-tab=image]'); await wait(600);
    check('Image has no Options button and keeps the 62px row', await ev("!document.querySelector('[data-options]') && !document.getElementById('options-panel') && Math.round(document.querySelector('footer').getBoundingClientRect().height) === 62"), await ev("$('foot').textContent"));
    const count = () => ev('pictures.length');
    const had = await count();
    await ev("document.querySelector('[data-remove]').click(); document.querySelector('[data-remove]')?.click()"); await wait(600);
    check('one picture is removed from the tab', await count() === had - 1, had + ' -> ' + await count());
    // Dragging is the owner's main way in: the program must get the real path of a dropped file.
    for (const [name, tabName] of [['dropped.mp4', 'video'], ['dropped song.mp4', 'mp3'], ['dropped.jpg', 'image']]) {
      fs.copyFileSync(path.join(src, tabName === 'image' ? 'plain.jpg' : 'short sound.mp4'), path.join(root, name));
      await click('[data-tab=' + tabName + ']'); await wait(500);
      const data = { items: [], files: [path.join(root, name)], dragOperationsMask: 1 };
      const drag = type => call('Input.dispatchDragEvent', { type, x: 300, y: 300, data });
      await drag('dragEnter'); await drag('dragOver');
      const veil = await ev("document.body.classList.contains('dragging')");
      await drag('drop'); await wait(800);
      if (tabName === 'image') { await saveAs('avatar'); }
      await idle();
      const made = tabName === 'video' ? list(out).some(n => n.startsWith('dropped')) || (await states('video')).includes('kept') : tabName === 'mp3' ? list(radio).some(n => n.startsWith('dropped')) : list(out).some(n => n.startsWith('dropped (avatar)'));
      check('a file dragged into ' + tabName + ' is processed', veil && made && !await ev("document.body.classList.contains('dragging')"), veil + ' ' + await states(tabName));
    }
    // The bar of a row that starts converting must not run backwards from full.
    await click('[data-tab=mp3]'); await wait(600);
    const width = await ev("(() => { const i = files.findIndex(f => f.tab === 'mp3' && f.state === 'done'), f = files[i], bar = () => document.querySelector('li[data-row=\"' + i + '\"] .bar').getBoundingClientRect().width; f.state = 'working'; f.p = 0; draw(); const w = bar(); f.state = 'done'; draw(); return w; })()");
    check('a bar starts from empty when converting starts', width < 2, width);
    const exif = list(out).filter(n => /Exif|EXIF/.test(fs.readFileSync(path.join(out, n)).toString('latin1')));
    check('no camera data in any copy', fs.readFileSync(path.join(src, 'sideways.jpg')).includes('Exif') && !exif.length, exif);
    // Every button answers the press, filled or not. Only a real mouse sets :active.
    const pressedScale = async selector => {
      const spot = JSON.parse(await ev(`JSON.stringify((r => ({ x: r.x + r.width / 2, y: r.y + r.height / 2 }))(document.querySelector('${selector}').getBoundingClientRect()))`));
      const send = type => call('Input.dispatchMouseEvent', { type, ...spot, button: 'left', buttons: 1, clickCount: 1 });
      await send('mouseMoved'); await send('mousePressed'); await wait(300);
      const scale = await ev(`getComputedStyle(document.querySelector('${selector}')).transform`);
      await call('Input.dispatchMouseEvent', { type: 'mouseReleased', x: 0, y: 0, button: 'left', clickCount: 1 });
      return scale;
    };
    await click('[data-tab=image]'); await pick(['grain.jpg']); await wait(800);
    const presses = [];
    for (const selector of ['[data-remove]', '[data-tab=image]', '[data-format=avatar]']) presses.push(await pressedScale(selector));
    await click('[data-tab=video]'); await wait(600);
    await openOptions();
    presses.push(await pressedScale('[data-level=light]'));
    await closeOptions();
    check('every kind of button shrinks while pressed', presses.every(t => t.startsWith('matrix(0.97,')), presses);
    check('no temporary files left', ![...list(out), ...list(radio)].some(n => n.includes('.tmp.')), list(out));
    check('originals unchanged', hashes() === before, 'changed');
    check('no page errors', !errors.length, errors);
    console.log('out:', list(out).join(' | '));
    console.log('shots in', root);
    ws.close();
  } finally {
    execFileSync('powershell', ['-NoProfile', '-c', `(Get-Process -Id ${app.pid} -ErrorAction SilentlyContinue).CloseMainWindow() | Out-Null`]);
    await wait(1500); app.kill();
    process.exitCode = failed ? 1 : 0;
  }
})();
