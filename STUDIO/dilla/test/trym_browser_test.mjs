// Real Chromium/Web Audio smoke test. No packages; Node >= 22 and Chromium.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { access, mkdtemp, readFile, writeFile, mkdir, rm } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { setTimeout as sleep } from "node:timers/promises";

const root=fileURLToPath(new URL("../",import.meta.url));
const candidates=[process.env.CHROME_BIN,"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome","/usr/bin/chromium","/usr/bin/google-chrome"].filter(Boolean);
let chrome;
for(const candidate of candidates){try{await access(candidate);chrome=candidate;break;}catch{}}
if(!chrome){console.log("capability: chromium unavailable; set CHROME_BIN to run this smoke test");process.exit(0);}
// Chrome's own sandbox needs user namespaces, which a container lane lacks. The
// unsandboxed switch is defensible only on a host that is already isolated, so
// both switches must be set, as SharedChromeOptions requires.
const unsandboxed=process.env.CHROME_NO_SANDBOX==="1";
if(unsandboxed&&process.env.MASTER_BROWSER_ISOLATED!=="1")throw Error("unsandboxed browser runs require network isolation");
const profile=await mkdtemp(join(tmpdir(),"trym-browser-"));
const assets=new Map([
["/dilla.html","text/html"],["/data/dilla.json","application/json"],
["/sw.js","text/javascript"],["/manifest.webmanifest","application/manifest+json"],
["/icon.svg","image/svg+xml"],["/icon-maskable.svg","image/svg+xml"]
]);
const server=createServer(async(req,res)=>{
const path=new URL(req.url,"http://127.0.0.1").pathname;
if(!assets.has(path)){res.writeHead(404).end();return;}
try{res.writeHead(200,{"content-type":assets.get(path)});res.end(await readFile(join(root,path.slice(1))));}
catch{res.end();}
});
let child,client;
const waitFor=async(fn,label,timeout=15000)=>{
const deadline=Date.now()+timeout;let error;
while(Date.now()<deadline){try{const value=await fn();if(value)return value;}catch(e){error=e;}await sleep(150);}
throw Error(label+(error?": "+error.message:""));
};
class CDP{
constructor(url){this.ws=new WebSocket(url);this.pending=new Map();this.id=0;
this.ready=new Promise((resolve,reject)=>{this.ws.addEventListener("open",resolve,{once:true});this.ws.addEventListener("error",reject,{once:true});});
this.ws.addEventListener("message",event=>{const msg=JSON.parse(event.data),job=this.pending.get(msg.id);if(!job)return;clearTimeout(job.timer);this.pending.delete(msg.id);if(msg.error)job.reject(Error(msg.error.message));else job.resolve(msg.result);});
this.ws.addEventListener("close",()=>{for(const job of this.pending.values()){clearTimeout(job.timer);job.reject(Error("CDP closed"));}this.pending.clear();});
}
async call(method,params={},timeout=10000){await this.ready;const id=++this.id;return new Promise((resolve,reject)=>{
const timer=setTimeout(()=>{this.pending.delete(id);reject(Error(method+" timed out"));},timeout);
this.pending.set(id,{resolve,reject,timer});this.ws.send(JSON.stringify({id,method,params}));});}
async eval(expression,timeout=10000){const result=await this.call("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true},timeout);
if(result.exceptionDetails)throw Error(result.exceptionDetails.exception?.description||result.exceptionDetails.text);
return result.result.value;}
}
async function click(selector,touch){
const p=await client.eval("(()=>{const e=document.querySelector("+JSON.stringify(selector)+");if(!e||e.disabled)throw Error('Unavailable control');e.scrollIntoView({block:'center',inline:'center',behavior:'instant'});const r=e.getBoundingClientRect();return {x:r.left+r.width/2,y:r.top+r.height/2};})()");
if(touch){
await client.call("Input.dispatchTouchEvent",{type:"touchStart",touchPoints:[p]});
await client.call("Input.dispatchTouchEvent",{type:"touchEnd",touchPoints:[]});
}else{
await client.call("Input.dispatchMouseEvent",{type:"mousePressed",button:"left",clickCount:1,...p});
await client.call("Input.dispatchMouseEvent",{type:"mouseReleased",button:"left",clickCount:1,...p});
}
}
const status=()=>client.eval("document.querySelector('#status')?.textContent");
try{
await new Promise((resolve,reject)=>{server.once("error",reject);server.listen(0,"127.0.0.1",resolve);});
const port=server.address().port;
child=spawn(chrome,["--headless=new","--no-first-run","--no-default-browser-check","--remote-debugging-port=0","--user-data-dir="+profile,"--autoplay-policy=user-gesture-required","--disable-background-timer-throttling","--disable-renderer-backgrounding",...(unsandboxed?["--no-sandbox","--disable-dev-shm-usage"]:[]),"about:blank"],{stdio:["ignore","ignore","pipe"]});
let launchError,browserLog="";child.once("error",e=>{launchError=e;});child.stderr.on("data",chunk=>{browserLog+=chunk;});
let debug;
try{debug=await waitFor(async()=>{if(launchError)throw launchError;return (await readFile(join(profile,"DevToolsActivePort"),"utf8")).split("\n")[0];},"Chromium debugger");}
catch(error){
if(/No usable sandbox/.test(browserLog)){console.log("capability: chromium sandbox unavailable; set CHROME_NO_SANDBOX=1 and MASTER_BROWSER_ISOLATED=1 on an isolated host");process.exit(0);}
throw error;}
const pages=await waitFor(async()=>{const response=await fetch("http://127.0.0.1:"+debug+"/json/list");return (await response.json()).find(p=>p.type==="page");},"page target");
client=new CDP(pages.webSocketDebuggerUrl);
await client.call("Page.enable");
await client.call("Page.addScriptToEvaluateOnNewDocument",{source:"try { localStorage.removeItem('trym_session_evening'); } catch {}"});
for(const [name,url] of [["file",pathToFileURL(join(root,"dilla.html")).href],["http","http://127.0.0.1:"+port+"/dilla.html"]]){
for(const width of [390,1280]){
const touch=width===390;
await client.call("Emulation.setDeviceMetricsOverride",{width,height:touch?844:900,deviceScaleFactor:1,mobile:touch});
await client.call("Emulation.setTouchEmulationEnabled",{enabled:touch});
await client.call("Emulation.setEmulatedMedia",{features:[{name:"prefers-reduced-motion",value:touch?"reduce":"no-preference"}]});
await client.call("Page.navigate",{url});
await waitFor(()=>client.eval("document.readyState==='complete'&&typeof st_!=='undefined'&&document.querySelector('#tracks')?.children.length>=9"),"initialized interface: "+name);
assert(await client.eval("document.documentElement.scrollWidth<=innerWidth+1"),"horizontal overflow at "+width);
assert(await client.eval("[...document.querySelectorAll(\x27#track-preset optgroup\x27)].map(g=>g.label).join(\x27|\x27)===\x27Ethereal|Hard|Soul|Techno\x27"),"preset groups: three hip-hop feels, then techno");
assert(await client.eval("pat_.d===\x27splinter\x27&&aud_.bpm===82&&st_.stepCount===16"),"new sessions start on the slow hard piece, Splinter Moon");
if(name==="http"&&width===1280){
const sessionBefore=await client.eval("JSON.stringify(session())");
await client.eval("(()=>{const select=document.querySelector('#track-preset');select.value='Life Study';select.dispatchEvent(new Event('change'));})()");
await click("#track-preview",touch);
await waitFor(()=>client.eval("!!previewSound&&!st_.offlineRendering"),"four-bar audition rendered and started",45000);
const preview=await client.eval("({seconds:previewSound.source.buffer.duration,samples:renderMetrics(previewSound.source.buffer),unchanged:JSON.stringify(session())==="+JSON.stringify(sessionBefore)+"})");
assert(preview.unchanged&&preview.samples.peakDb>-65&&preview.samples.invalid===0,"preview audio without session changes");
assert(Math.abs(preview.seconds-(4*4*60/90+.7))<.02,"four bars plus tail");
await click("#track-preview",touch);
assert.equal(await client.eval("previewSound"),null,"audition can stop");
}
await click("#play",touch);
await waitFor(()=>client.eval("st_.playing&&st_.signalSeen&&st_.playedVoices?.keys"),"fresh techno preset has audible input: "+name+" "+width);
await click("#stop",touch);
await client.eval("document.querySelector('#track-preset').value='Submarine Divorce'");
await click("#track-load",touch);
assert(await client.eval("pat_.d==='track:sublevel'&&aud_.bpm===132&&aud_.tape===47&&aud_.drumSonitex===51&&st_.stepCount===64"),"complete authored track load");
await client.eval("document.querySelector('#track-preset').value='Evening Canon'");
await click("#track-load",touch);
assert(await client.eval("pat_.d==='evening-canon'&&st_.stepCount===16&&pat_.keysVoice==='rhodes_mark1'&&aud_.tape===54&&aud_.drumSonitex===82"),"hip-hop brings its own desk");
if(touch)assert.equal(await client.eval("getComputedStyle(document.querySelector('#viz')).visibility"),"hidden","reduced motion");
const layout=await client.eval("(()=>{const r=s=>document.querySelector(s).getBoundingClientRect();return {sequencer:r('#tracks').top,nav:r('.studio_nav').top,play:r('#play').width,lane:r('.track .steps_grid').height}})()");
assert(layout.play>=92,"prominent play control");
assert(layout.nav<layout.sequencer,"tabs above the panel they change");
assert(layout.lane<60,"each lane is one row");
await click("#scene-capture",touch);
await click("#play",touch);
try{await waitFor(()=>client.eval("st_.playing&&st_.signalSeen&&Object.keys(st_.playedVoices||{}).length>0"),"no measured output: "+name+" "+width);}
catch(e){throw Error(e.message+"; "+await status());}
const evidence=await client.eval("({state:Tone.getContext().rawContext.state,clock:Tone.getContext().clockSource,time:audioTime(),voices:st_.playedVoices,output:peakDb(analyser)})");
if(name==="http"&&width===1280&&process.env.TRYM_SUSTAIN_TEST){
await sleep(12000);
const sustained=await client.eval("({playing:st_.playing,tick:st_.tick,voices:st_.playedVoices,errors:st_.audioErrors,signal:st_.signalSeen})");
assert(sustained.playing&&sustained.tick>=64&&sustained.signal&&Object.keys(sustained.errors).length===0,"sustained playback");
console.log(JSON.stringify({sustained}));
}
assert.equal(evidence.state,"running");
assert.equal(evidence.clock,"timeout","same audio clock for both origins");
assert(evidence.time>0);
if(process.env.TRYM_SCREENSHOTS){
await mkdir(process.env.TRYM_SCREENSHOTS,{recursive:true});
const image=await client.call("Page.captureScreenshot",{format:"png"});
await writeFile(join(process.env.TRYM_SCREENSHOTS,name+"-"+width+".png"),Buffer.from(image.data,"base64"));
}
await client.eval("document.querySelector('#scene-select').value='3'");
await click("#scene-launch",touch);
await waitFor(()=>client.eval("st_.queuedScene==null&&st_.tick>=448"),"quantized breakdown");
assert(await client.eval("st_.scenePlan?.jumps.some(j=>j.tick===448)"),"captured live scene jump");
await click("#play",touch);
assert.equal(await client.eval("st_.playing"),false,"pause");
await click("#drum-pads button",touch);
await sleep(1700);
assert(await client.eval("outputGate.gain.getValueAtTime(audioTime())<.001"),"audition gate returns to silence");
if(name==="http"&&width===1280&&process.env.TRYM_RENDER_TEST){
const result=await client.eval(`(async()=>{
const take=session(),ctx=Tone.getContext(),sec=60/take.aud.bpm/4,lead=.05,len=64*sec;
take.drums[take.pat.d]=deepClone(DRUM_PATTERNS[take.pat.d]);
const buf=await renderNativeOffline(async()=>{
const graph=createAudioGraph(take.aud,take.mix,take.fxSeed,{offline:true,duration:len+lead,patches:take.pat});await graph.ready;
for(let i=0;i<64;i++)playStep(i%take.steps,lead+i*sec,graph.instruments,{session:take,tick:i,stepCount:take.steps,muteMap:take.mute,sampleGraph:graph,applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:sec});
},len+lead+1,2,44100);
return {restored:Tone.getContext()===ctx,seconds:buf.get().duration,metrics:renderMetrics(buf.get())};
})()`,60000);
assert(result.restored&&result.metrics.peakDb>-90&&result.metrics.invalid===0&&result.metrics.clipped===0,"rendered PCM and live context restoration");
console.log(JSON.stringify({render:result}));
}
if(name==="http"&&width===1280&&process.env.TRYM_SIDECAR_TEST){
const sidecar=JSON.parse(await readFile(join(root,"dilla.session.json"),"utf8"));
const reference=JSON.parse(await readFile(join(root,"dilla.quality.json"),"utf8"));
await client.eval("document.querySelector('#track-preset').value="+JSON.stringify(sidecar.preset));
await click("#track-load",touch);
await client.eval("restoreSession({pat:"+JSON.stringify(sidecar.pat)+",aud:"+JSON.stringify(sidecar.aud_overrides)+",mix:"+JSON.stringify(sidecar.mix)+",seed:"+sidecar.seed+",song:"+sidecar.song+",steps:"+sidecar.steps+"})");
const applied=await client.eval("({pat:pat_,aud:aud_,mix:mix_,seed:sessionSeed,song:st_.song,steps:st_.stepCount})");
for(const [key,value] of Object.entries(sidecar.aud_overrides))assert.equal(applied.aud[key],value,"sidecar audio override "+key);
assert.deepEqual(applied.mix,sidecar.mix);assert.deepEqual(applied.pat,sidecar.pat);
const result=await client.eval(`(async()=>{
const take=session(),sec=60/take.aud.bpm/4,lead=.05,bars=${sidecar.bars},len=bars*4*(60/take.aud.bpm),tail=Math.max(4,trymAudioProfile.tone.pads.release+1);
take.drums[take.pat.d]=deepClone(DRUM_PATTERNS[take.pat.d]);
const buf=await renderNativeOffline(async()=>{
const graph=createAudioGraph(take.aud,take.mix,take.fxSeed,{offline:true,duration:len+lead,patches:take.pat});await graph.ready;
for(let i=0;i<bars*16;i++)playStep(i%take.steps,lead+i*sec,graph.instruments,{session:take,tick:i,stepCount:take.steps,muteMap:take.mute,sampleGraph:graph,applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:sec});
},len+lead+tail,2,44100);
const buffer=buf.get(),left=buffer.getChannelData(0),right=buffer.getChannelData(1);let last=0;
for(let i=0;i<buffer.length;i++)if(Math.abs(left[i])>.0001||Math.abs(right[i])>.0001)last=i;
return {seconds:Math.min(buffer.duration,last/buffer.sampleRate+.5),metrics:renderMetrics(buffer)};
})()`,240000);
const tolerances={seconds:.08,peakDb:1.5,rmsDb:1.5,stereoCorrelation:.12};
assert(Math.abs(result.seconds-reference.duration_s)<=tolerances.seconds,"sidecar duration: "+result.seconds);
assert(Math.abs(result.metrics.peakDb-reference.peak_dbfs)<=tolerances.peakDb,"sidecar peak: "+result.metrics.peakDb);
assert(Math.abs(result.metrics.rmsDb-reference.rms_dbfs)<=tolerances.rmsDb,"sidecar RMS: "+result.metrics.rmsDb);
assert(Math.abs(result.metrics.stereoCorrelation-reference.stereo_correlation)<=tolerances.stereoCorrelation,"sidecar stereo correlation");
console.log(JSON.stringify({sidecar:"PASS",preset:sidecar.preset,result,reference,tolerances}));
}
if(name==="http"&&width===1280&&process.env.TRYM_TRACK_TEST){
const ids=await client.eval("TRACK_SCORES.map(p=>p.id)");
for(const id of ids){
await client.eval("document.querySelector('#track-preset').value=clubPreset("+JSON.stringify(id)+").name");
await click("#track-load",touch);
assert.equal(await client.eval("pat_.d"),id,"track selection");
await click("#play",touch);
await waitFor(()=>client.eval("st_.playing&&st_.signalSeen&&['kick','bass','keys'].every(v=>st_.playedVoices?.[v]>0)"),"authored track output: "+id);
const live=await client.eval("({voices:st_.playedVoices,errors:st_.audioErrors,output:peakDb(analyser)})");
assert.equal(Object.keys(live.errors).length,0,"voice errors: "+id);
await click("#stop",touch);
const pcm=await client.eval(`(async()=>{
const take=session(),ctx=Tone.getContext(),sec=60/take.aud.bpm/4,lead=.05,len=32*sec;
take.drums[take.pat.d]=deepClone(DRUM_PATTERNS[take.pat.d]);
const buf=await renderNativeOffline(async()=>{
const graph=createAudioGraph(take.aud,take.mix,take.fxSeed,{offline:true,duration:len+lead,patches:take.pat});await graph.ready;
for(let i=0;i<32;i++)playStep(i%take.steps,lead+i*sec,graph.instruments,{session:take,tick:i,stepCount:take.steps,muteMap:take.mute,sampleGraph:graph,applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:sec});
},len+lead+1,2,44100);
return {restored:Tone.getContext()===ctx,seconds:buf.get().duration,metrics:renderMetrics(buf.get())};
})()`,60000);
assert(pcm.restored&&pcm.metrics.peakDb>-90&&pcm.metrics.invalid===0&&pcm.metrics.clipped===0,"track PCM: "+id);
console.log(JSON.stringify({track:id,live,pcm}));
}
}
console.log(JSON.stringify({status:"PASS",origin:name,width,evidence}));
}
}
}finally{
client?.ws.close();
if(child&&child.exitCode===null){child.kill();await Promise.race([new Promise(resolve=>child.once("exit",resolve)),sleep(2000)]);}
server.closeAllConnections();
await new Promise(resolve=>server.close(resolve));
await rm(profile,{recursive:true,force:true,maxRetries:10,retryDelay:200});
}
