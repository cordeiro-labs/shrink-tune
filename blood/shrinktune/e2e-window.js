// End-to-end run of the real window on generated clips. Source files are hashed before and after.
// Needs Node 22+, ffmpeg and a built dist\ (build-window.ps1). Run: node e2e-window.js
const {spawn,execFileSync}=require('child_process'),fs=require('fs'),crypto=require('crypto');
const root=require('os').tmpdir()+'\\shrinktune-e2e-window'+Date.now(), src=root+'\\src', outDir=root+'\\out';
for(const d of [src,outDir,root+'\\local'])fs.mkdirSync(d,{recursive:true});
const ff=a=>execFileSync('ffmpeg',['-nostdin','-y','-v','error',...a]);
const big=(n,sec)=>ff(['-f','lavfi','-i',`testsrc2=size=1280x720:rate=30:duration=${sec}`,'-f','lavfi','-i',`sine=duration=${sec}`,'-c:v','libx264','-preset','ultrafast','-crf','8','-pix_fmt','yuv420p','-c:a','aac','-shortest',src+'\\'+n]);
big('Vídeo grande 🎤.mp4',6);
ff(['-f','lavfi','-i','color=c=black:size=64x64:rate=5:duration=2','-c:v','libx264','-crf','40','-pix_fmt','yuv420p',src+'\\tiny.mp4']);
fs.writeFileSync(src+'\\broken.mkv','not a video');
ff(['-i',src+'\\tiny.mp4','-c','copy','-metadata','comment=CONVERTIDO_LEVE',src+'\\marked.mp4']);
big('long.mov',120);
// Long and already compressed (the samples must skip it), and a short one (stopped while encoding).
for(const [n,sec] of [['squeezed-long.mp4',150],['squeezed-short.mp4',60]])
  ff(['-f','lavfi','-i',`testsrc2=size=640x360:rate=30:duration=${sec},noise=alls=20:allf=t`,'-c:v','libx264','-preset','medium','-crf','38','-pix_fmt','yuv420p',src+'\\'+n]);
const hash=f=>crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const snap=()=>JSON.stringify(fs.readdirSync(src).sort().map(f=>[f,hash(src+'\\'+f)]));
const before=snap();
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const dir=__dirname+'\\dist';
const p=spawn(dir+'\\ShrinkTune.exe',[],{cwd:dir,env:{...process.env,LOCALAPPDATA:root+'\\local',SHRINKTUNE_OUTPUT:outDir,WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS:'--remote-debugging-port=9371'},stdio:'ignore'});
let code=null;p.on('exit',c=>code=c);
let failed=0;const check=(what,ok,got)=>{console.log((ok?'PASS ':'FAIL ')+what+(ok?'':' -> '+got));if(!ok)failed++};
const out=()=>fs.readdirSync(outDir).join(', ')||'(empty)';
const ffcount=()=>execFileSync('powershell',['-NoProfile','-c',"@(Get-CimInstance Win32_Process -Filter \"Name='ffmpeg.exe'\" | Where-Object CommandLine -like '*e2e-window*').Count"]).toString().trim();
(async()=>{try{
let page;for(let i=0;i<60&&!page;i++){await wait(500);try{page=(await(await fetch('http://127.0.0.1:9371/json')).json()).find(t=>t.type==='page')}catch{}}
if(!page){check('the window opens',false,code);return}
const ws=new WebSocket(page.webSocketDebuggerUrl);await new Promise(r=>ws.onopen=r);
let id=0;const pend={};ws.onmessage=m=>{const d=JSON.parse(m.data);pend[d.id]?.(d)};
const call=(method,params={})=>new Promise(r=>{pend[++id]=r;ws.send(JSON.stringify({id,method,params}))});
const ev=async e=>(await call('Runtime.evaluate',{expression:e,returnByValue:true})).result.result.value;
const add=async names=>{const d=await call('DOM.getDocument');const q=await call('DOM.querySelector',{nodeId:d.result.root.nodeId,selector:'#picker'});await call('DOM.setFileInputFiles',{files:names.map(n=>src+'\\'+n),nodeId:q.result.nodeId})};
const shot=async n=>fs.writeFileSync(root+'\\'+n+'.png',Buffer.from((await call('Page.captureScreenshot')).result.data,'base64'));
const states=()=>ev("files.map(f=>f.name+': '+f.state+(f.detail&&f.state!=='working'?' ('+f.detail+')':'')).join(' | ')");
const idle=async()=>{for(let i=0;i<120;i++){await wait(500);if(!await ev("files.some(live)"))return}};
await wait(1500);
const foot=await ev("document.getElementById('foot').textContent");
check('the footer shows the output folder',foot.includes(outDir.split('\\').at(-1))&&foot.includes('Change folder'),foot);
await add(['Vídeo grande 🎤.mp4','tiny.mp4','broken.mkv','marked.mp4']);await wait(500);await idle();
const first=await states(),sum=await ev("document.getElementById('sum').textContent");
check('the big video is converted',/Vídeo grande 🎤.mp4: done/.test(first),first);
check('bad and marked videos are refused',/broken.mkv: failed/.test(first)&&/marked.mp4: already/.test(first),first);
check('the header says how much was saved',/smaller/.test(sum)&&/1 converted/.test(sum),sum);
await shot('done');console.log('out:',out());
const codecs=()=>fs.readdirSync(outDir).filter(f=>f.endsWith('.mp4')&&!f.endsWith('.tmp.mp4')).map(f=>f+'='+execFileSync('ffprobe',['-v','error','-select_streams','v:0','-show_entries','stream=codec_name','-of','default=nw=1:nk=1',outDir+'\\'+f]).toString().trim()).join(', ');
check('the default codec is AV1',codecs()==='Vídeo grande 🎤.mp4=av1',codecs());
await ev("document.querySelector('[data-options]').click()");await wait(350);
await ev("document.querySelector('input[value=h264]').click()");await wait(100);
await ev("document.querySelector('[data-close-options]').click()");await wait(350);
await add(['Vídeo grande 🎤.mp4']);await wait(500);await idle();check('a repeat is numbered, not replaced',out()==='Vídeo grande 🎤 (2).mp4, Vídeo grande 🎤.mp4',out());
for(const n of ['squeezed-long.mp4','squeezed-short.mp4']){const t0=Date.now();await add([n]);await wait(500);await idle();
  const state=await ev("files.at(-1).state");check(n+' is kept as it is',state==='kept'&&!out().includes('squeezed'),state+' '+out()+' '+Math.round((Date.now()-t0)/1000)+'s');}
await add(['long.mov','tiny.mp4','long.mov']);await wait(2500);
const mid=await ev("(f=>f.state+' '+Math.round(f.p*100)+'%')(files.filter(f=>f.name==='long.mov')[0])");
check('one ffmpeg converts in the background',mid.startsWith('working')&&ffcount()==='1',mid+' '+ffcount());
await shot('working');
await ev("host.postMessage('cancel:'+files.findIndex(f=>f.name==='long.mov'))");await wait(3000);
const cancelled=await states();
check('cancel stops the video and leaves nothing',/long.mov: cancelled/.test(cancelled)&&/long.mov: duplicate/.test(cancelled)&&ffcount()==='0'&&!out().includes('.tmp.'),cancelled+' '+out());
await add(['Vídeo grande 🎤.mp4']);await idle();await ev("window.seen=[];host.addEventListener('message',e=>{if(e.data.includes('|working|'))seen.push(+e.data.split('|')[2])})");
await add(['Vídeo grande 🎤.mp4']);await wait(500);await idle();const seen=await ev('seen.join()');check('progress restarts for each video',seen.split(',').every(v=>+v<100),seen);
await ev("document.querySelector('[data-tab=video]').click()");await add(['long.mov']);for(let i=0;i<40&&ffcount()!=='1';i++)await wait(250);check('a conversion is running before closing',ffcount()==='1',ffcount());
execFileSync('powershell',['-NoProfile','-c',`(Get-Process -Id ${p.pid}).CloseMainWindow()|Out-Null`]);await wait(3000);
check('closing stops ffmpeg and removes the temporary file',code===0&&ffcount()==='0'&&!out().includes('.tmp.'),code+' '+ffcount()+' '+out());ws.close();
check('H.264 when chosen, AV1 before',codecs().includes('(2).mp4=h264')&&codecs().includes('🎤.mp4=av1'),codecs());
check('originals unchanged',before===snap(),'changed');
}finally{if(code===null)p.kill();process.exitCode=failed?1:0}})();
