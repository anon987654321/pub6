import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

// Run the real inline event compiler, without browser or audio mocks.
const html=readFileSync(new URL('../dilla.html',import.meta.url),'utf8');
const extract=(a,b)=>{const i=html.indexOf(a),j=html.indexOf(b,i+1);assert(i>=0&&j>i,a);return html.slice(i,j);};
const script=html.match(/<script>\s*([\s\S]*?)<\/script>/)[1];
new Function(script);
const ranges=[["const DRUM_PATTERNS=","const TECHNO_PRESETS="],["const LANES=","const tpCache="],["function swingOffsetSeconds(","function scheduleLoop("],["function detectSlices(","async function loadSample("],["function midiBytes(","function exportMIDI("]];
const fixture="\nconst tp=(a,t)=>Array.isArray(a)?a:Array(t||16).fill(a);\nconst tpP=object=>Object.fromEntries(Object.entries(object).map(([key,value])=>[key,tp(value)]));\nconst crypto={getRandomValues:a=>(a[0]=42,a)};\nconst deepClone=x=>JSON.parse(JSON.stringify(x));\nconst syncUIFromState=()=>{};\nconst st_={started:false,stepCount:16,bank:0,laneLengths:{},muteState:{}};\nconst aud_={bpm:96,swing:35,pocket:68},mix_={master:75},pat_={d:\"basic\",b:Object.keys(BASS_PATS)[0],k:Object.keys(KEYS_PATS)[0],p:Object.keys(PAD_PATS)[0]};\nconst seq_=Object.fromEntries(LANES.map(l=>[l,Array.from({length:64},(_,i)=>({v:.9,t:i%2?25:-25,p:100,r:4,g:1,cond:1,pitch:0}))]));\nconst trymAudioProfile={notes:{kick:60,kickSub:30,kickBody:65,snareRing:180,hat:9000,open:6000}};\n";
const checks="\nlet cases=0,steps=0,events=0;\nfor(const bpm of [60,170])for(const count of [8,16,32,64])for(const swing of [0,100])for(const pocket of [0,100]){\nconst take=session();take.steps=count;take.aud={bpm,swing,pocket};take.lengths={h:5,s:7};\ntake.drums[take.pat.d]=Object.fromEntries(DRUM_LANES.map(l=>[l,Array(16).fill(.9)]));\nconst sixteenth=60/bpm/4,last={};\nfor(let i=0;i<256;i++){\nconst args=[i%count,.05+i*sixteenth,{session:take,tick:i,stepCount:count,muteMap:{},applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth}];\nconst result=compileStep(...args);\nassert(JSON.stringify(result)===JSON.stringify(compileStep(...args)),\"seed mismatch\");\nfor(let j=0;j<result.length;j++){\nconst e=result[j];\nassert(e.args.length===(NOISE_VOICES.has(e.voice)?3:4),\"argument count\");\nassert(Number.isFinite(e.time)&&e.time>=0,\"invalid time\");\nassert(j===0||e.time>=result[j-1].time,\"event order\");\nassert(e.time>=(last[e.voice]??0)-1e-9,\"voice order \"+e.voice);\nlast[e.voice]=e.time;events++;\n}\nsteps++;\n}\ncases++;\n}\nconst take=session();take.drums[take.pat.d]=Object.fromEntries(DRUM_LANES.map(l=>[l,Array(16).fill(1)]));\ntake.seq.k[0].p=0;take.seq.s[0].p=100;\nconst muted=compileStep(0,.05,{session:take,tick:0,stepCount:16,muteMap:{s:1},applyProb:true,applyRatchet:true,addSwing:true});\nassert(!muted.some(e=>[\"kick\",\"kickSub\",\"kickClk\",\"kickBody\",\"snare\",\"snareRng\"].includes(e.voice)),\"mute/probability\");\nconst midi=midiBytes(take,1),view=new DataView(midi.buffer);\nassert(String.fromCharCode(...midi.slice(0,4))===\"MThd\"&&String.fromCharCode(...midi.slice(14,18))===\"MTrk\",\"MIDI header\");\nassert(view.getUint32(18)===midi.length-22,\"MIDI length\");\nconst original=session();seq_.k[0].hit=.22;restoreSession(original);\nassert(seq_.k[0].hit===undefined,\"session override restoration\");\nconst pcm=new Float32Array(8000);for(let i=500;i<pcm.length;i+=1000)pcm.fill(.8,i,i+30);\nconst buffer={duration:1,sampleRate:8000,getChannelData:()=>pcm};\nassert(detectSlices(buffer,\"equal\").length===16,\"equal slices\");\nassert(detectSlices(buffer).length>=4,\"transient slices\");\nconst fugueKey=Object.keys(HARMONIES).find(k=>!isTechno(k));take.pat.k=fugueKey;take.pat.d='basic';take.aud.fugue=80;take.steps=16;take.song=false;take.aud.swing=0;take.aud.pocket=0;\nconst fugueOpts={session:take,tick:0,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true};\nconst fugueNotes=compileStep(0,.05,fugueOpts).filter(e=>e.voice==='fugue');\nassert(fugueNotes.length>0,'fugue layer schedules');\nassert(fugueNotes.every(e=>e.args.length===4),'fugue argument count');\nassert(JSON.stringify(compileStep(0,.05,fugueOpts))===JSON.stringify(compileStep(0,.05,fugueOpts)),'fugue deterministic');\ntake.aud.fugue=0;\nreturn {cases,steps,events,seed:\"deterministic\",midi:\"valid header and track length\",session:\"override restoration\",samples:\"slice detection passed\"};\n";
const sources=ranges.map(([a,b])=>extract(a,b));
sources[0]=extract("const DRUM_MACHINES=","function createDrumBank(")+sources[0];
const techno=extract("const TECHNO_DRUMS=","function setStylePocket(");
const prefix='const location={pathname:"/"};'+fixture.slice(0,fixture.indexOf('const aud_='));
const state=fixture.slice(fixture.indexOf('const aud_='));
const run=new Function('assert',prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join('\n')+checks);
console.log(JSON.stringify(run(assert),null,2));

const archiveCheck=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
for(const preset of ARCHIVE_PRESETS){
  assert(DRUM_PATTERNS[preset.d]&&BASS_PATS[preset.b]&&KEYS_PATS[preset.k]&&PAD_PATS[preset.p]);
  assert.deepEqual(preset.voice.slice(1),["archive_dark_pad"]);
  assert.equal(songBars(preset),48);
}
const preset=ARCHIVE_PRESETS.find(p=>p.n==="Off-Grid Rattle"),take=session();
Object.assign(take.pat,preset); take.song=true; take.aud.bpm=85;
const events=tick=>compileStep(tick%16,2,{session:take,tick,stepCount:16,applyProb:true});
const breakTick=7*16+14;
assert(!events(breakTick).some(e=>e.voice==="kick"),"phrase break makes room");
assert(events(breakTick).some(e=>e.voice==="snare"),"drum response");
take.song=false;
assert(events(breakTick).some(e=>e.voice==="kick"),"loop keeps its kick");
take.song=true;
take.seq.k[14].hit=.7;
assert(events(breakTick).some(e=>e.voice==="kick"),"explicit kick wins");
const replyTick=8*16+14,keys=events(replyTick).filter(e=>e.voice==="keys");
assert.equal(keys.length,2);
assert(keys[1].time>keys[0].time&&keys[1].time<2+60/85/4,"off-grid answer fits the step");
assert.deepEqual(events(replyTick),events(replyTick),"archive answer must repeat exactly");
take.seq.keys[14].off=true;
assert(!events(replyTick).some(e=>e.voice==="keys"),"silent step stays silent");
const melProfile=MELODY_PROFILES[take.aud.melodyProfile??"dilla"],melKeys=(KEYS_PATS[take.pat.k]||[]).filter(n=>n);
const melFor=seed=>{let s=seed>>>0;const rng=()=>{s=(Math.imul(s,1664525)+1013904223)>>>0;return s/4294967296;};return JSON.stringify(melodyGenerate(melProfile,melKeys,1,60/take.aud.bpm/4,rng,0));};
assert.notEqual(melFor(20261223),melFor(20261224),"seed must change the melody");
assert.equal(melFor(20261223),melFor(20261223),"same seed must repeat the melody");
return "archive preset, break, reply and seeded melody checks passed";
`);console.log(archiveCheck(assert));

const clockSource=extract("const audioTime=()=>","let stepUiByIndex=");
const clockTest=new Function("assert",clockSource+`
let now=0,callback=null,steps=0,failures=0;
const st_={playing:true,idx:-1,tick:-1,stepCount:16},aud_={bpm:120};
const Tone={getContext:()=>({rawContext:{currentTime:now}})};
const setTimeout=fn=>(callback=fn,1),clearTimeout=()=>{callback=null;};
const log=()=>{failures++},st=()=>{},console={warn(){}},$id=()=>({children:[]});
const releaseOwner=()=>{},document={querySelectorAll:()=>[]},vizContext=null,vizCanvas=null;
const scheduleLoop=time=>{steps++;if(steps===1)throw Error("synthetic voice failure");st_.idx=(st_.idx+1)%16;st_.tick++;};
startClock();assert(callback&&failures===1,"clock must survive first-step failure");
for(let i=0;i<120;i++){now+=.02;callback();}
assert(steps>=18&&steps<=22,"clock must advance at 120 BPM");
const before=steps;now+=20;callback();assert(steps-before<=4,"late clock must not flood audio");
const stale=callback;pauseClock();stale();assert(callback===null,"paused clock cannot reschedule");
st_.playing=true;startClock();assert(callback,"restart must arm clock");
return {clock:"passed",steps,failures};
`);
console.log(JSON.stringify(clockTest(assert),null,2));

const profileSource=extract("const httpPage=","function createToneInstruments");
const loadProfile=new Function("location","fetch","let trymAudioProfile={name:'embedded'},trymAudioProfileLocked=false;const log=()=>{},resolveTRYMAudioProfile=x=>x;"+profileSource+"\nreturn trymAudioProfileReady;");
const origins=[["file:","file://",0],["file:","null",0],["data:","null",0],["about:","null",0],["https:","null",0],["http:","http://localhost",1],["https:","https://example.com",1]];
for(const [protocol,origin,expected] of origins){
let calls=0;
const profile=await loadProfile({protocol,origin},()=>{calls++;return Promise.resolve({ok:true,json:async()=>({name:"catalogue"})});});
assert(calls===expected,"unexpected fetch "+protocol+" "+origin);
assert(profile.name===(expected?"catalogue":"embedded"),"incorrect profile");
}
console.log("profile origin checks: "+origins.length);

 // Strict graph mock: reject undefined instrument and connection endpoints.
const graphRanges=[["const PARAMS=","window.trymConsoleSink="],["const TRYM_AUDIO_FALLBACK=","function resolveTRYMAudioProfile"],["const DRUM_MACHINES=","const DRUM_PATTERNS="],["const MIRROR=","// dilla.rb's approach note."],["const PATCH_CATALOGUE=","const ARCHIVE_PRESETS="],["function createDefaultFX(","const DENSITIES="],["function createRecordingStage(","function applyFX("]];
const graphFixture=`
let httpPage=true;const location={origin:"https://example.test"};
const edges=[];
const param=()=>({audioParam:true,value:0,rampTo(){},setValueAtTime(v){this.value=v;},linearRampToValueAtTime(v){this.value=v;},exponentialRampToValueAtTime(v){this.value=v;},cancelScheduledValues(){},setTargetAtTime(v){this.value=v;}});
class Node {
constructor(){this.numberOfOutputs=1;this.numberOfInputs=1;for(const key of ["gain","wet","frequency","detune","volume","Q","attack","ratio","width","threshold","knee","release","feedback","delayTime","pan","playbackRate"])this[key]=param();this.ready=Promise.resolve();}
connect(to){assert(to instanceof Node||to?.audioParam===true,"undefined or invalid connection destination");edges.push([this,to]);return this;}
disconnect(){}
start(){return this;}
stop(){return this;}
triggerAttackRelease(){}
setPeriodicWave(){}
dispose(){}
}
const raw={sampleRate:8000,currentTime:0,destination:new Node(),createGain:()=>new Node(),createStereoPanner:()=>new Node(),createDynamicsCompressor:()=>new Node(),createBufferSource:()=>new Node(),createBiquadFilter:()=>new Node(),createWaveShaper:()=>new Node(),createDelay:()=>new Node(),createOscillator:()=>new Node(),createChannelSplitter:()=>new Node(),createChannelMerger:()=>new Node(),createConvolver:()=>new Node(),createAnalyser:()=>Object.assign(new Node(),{frequencyBinCount:4096}),createPanner:()=>Object.assign(new Node(),{positionX:param(),positionY:param(),positionZ:param()}),createPeriodicWave:()=>({}),createBuffer:(channels,length)=>({getChannelData:()=>new Float32Array(length)})};
const Tone=Object.fromEntries("Gain Delay Filter Distortion Compressor StereoWidener Limiter Reverb FeedbackDelay Noise LFO Chebyshev Chorus Tremolo Panner Synth MonoSynth FMSynth PolySynth".split(" ").map(name=>[name,Node]));
Object.assign(Tone,{getContext:()=>({rawContext:raw}),mtof:n=>440*2**((n-69)/12),connect:(from,to)=>{assert(from.numberOfOutputs>0,"Cannot connect from node with no outputs");if(to instanceof Node)assert(to.numberOfInputs>0,"Cannot connect to node with no inputs");return from.connect(to);}});
const log=()=>{};
const noteHz=note=>440;
`;
const graphCheck=`
const trymAudioProfile=finalizeTRYMAudioProfile(TRYM_AUDIO_FALLBACK);
const aud={bpm:150,drive:90,filter:80,comp:60,width:50,delay:20,tape:5,reverb:20,vinyl:0,crackle:0,wobble:0};
const mix={drum:80,bass:70,keys:60,pads:50,master:75};
const g=createAudioGraph(aud,mix,null),offline=createAudioGraph(aud,mix,null,{offline:true,duration:8});
httpPage=false;const local=createAudioGraph(aud,mix,null);const localOffline=createAudioGraph(aud,mix,null,{offline:true,duration:8});
const club=createAudioGraph({...aud,bpm:138,rumble:34,clubCutoff:58,resonance:45},mix,null,{patches:{d:"club-concrete",keysVoice:"concrete_voice",padsVoice:"juno_106",drumMachine:"club909"}});
const expected=["kick","kickSub","kickClk","kickBody","snare","snareRng","clap","hat","open","ghostKick","lowTom","steelRim","relayHit","noiseBlast","bass","bassSub","keys","pads","tune","fugue"];
for(const graph of [g,offline,local,localOffline,club]){
assert(typeof graph.analog?.update==="function","the analog stage runs however the page was opened");
assert(!("monitorGate" in graph),"no duplicate transport gate");
assert(graph.consoleStrips.length===5,"five console strips");
assert(graph.monoBass,"low-side reduction connected");
graph.duck(.25,.9,{bpm:150,duck:20});
graph.analog?.update({...aud,tape:100,wobble:100,vinyl:100,crackle:100},mix);
graph.analog?.update({...aud,tape:0,wobble:0,vinyl:0,crackle:0},mix);
assert(JSON.stringify(Object.keys(graph.instruments).sort())===JSON.stringify(expected.slice().sort()),"instrument registry disagrees with scheduler");
for(const name of expected)assert(typeof graph.instruments[name].triggerAttackRelease==="function","missing "+name);
for(const id of Object.keys(PATCH_CATALOGUE))for(const lane of ["keys","pads"]){graph.instruments[lane].setPatch(id);graph.instruments[lane].triggerAttackRelease(["C4","Eb4","G4"],.2,.1,.8);graph.instruments[lane].setPatch("original");}
}
assert(edges.some(([source,target])=>target===raw.destination),"master output is connected");
club.instruments.kick.triggerAttackRelease(trymAudioProfile.notes.kick,.22,.1,.9);
club.rumble.hit(.1,{bpm:138});
club.instruments.keys.triggerAttackRelease(["F3","C4"],.08,.2,.8,{cutoff:1});
return {graphs:5,voices:expected.length,connections:edges.length,patches:Object.keys(PATCH_CATALOGUE).length,analog:"constructed and extremes applied",strictToneConnect:true,clubNoteScheduling:true};
`;
const graphResult=new Function("assert",graphFixture+graphRanges.map(([a,b])=>extract(a,b)).join("\n")+extract("const TECHNO_STYLES=[","for(const style of TECHNO_STYLES){")+techno+graphCheck)(assert);
console.log(JSON.stringify(graphResult,null,2));

const harmonySources=[["const DRUM_PATTERNS=","const TECHNO_PRESETS="],["const LANES=","const tpCache="]].map(([a,b])=>extract(a,b));
const harmonyCheck=new Function("assert",prefix+harmonySources.join("\n")+techno+state+`
assert(HARMONY_CATALOGUE.length>=40,"missing recovered catalogue entries");
for(const [id,row] of Object.entries(HARMONIES)){
const duration=row.segments.reduce((sum,chord)=>sum+chord.steps,0);
assert(KEYS_PATS[id].length===duration&&PAD_PATS[id].length===duration&&BASS_PATS[id].split(",").length===duration,"cycle length "+id);
const pat={b:id,k:id,p:id};
let offset=0;
for(const chord of row.segments){
assert(chord.keys.length>=3&&chord.pads.length>=3,"complete chord "+id);
for(const lane of ["keys","p","b"]){
const got=laneNote(lane,offset%16,pat,seq_,offset);
const opening=row.figure?[chord.keys[row.figure[0]]]:chord.keys;\nconst expected=lane==="keys"?opening:lane==="p"?chord.pads:(row.pulse&&!row.pulse.includes(0)?"":chord.bass);
assert(JSON.stringify(got)===JSON.stringify(expected),"chord onset "+id+" "+offset+" "+lane);
}
offset+=chord.steps;
}
assert(JSON.stringify(laneNote("keys",0,pat,seq_,duration))===JSON.stringify(row.figure?[row.segments[0].keys[row.figure[0]]]:row.segments[0].keys),"cycle wraps "+id);
}
return {progressions:HARMONY_CATALOGUE.length,fullCycles:"passed"};
`);
console.log(JSON.stringify(harmonyCheck(assert),null,2));

const songTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
assert(SONG_BARS===64&&CLUB_BARS===128,"legacy and club arrangements");
const take=session();take.song=true;take.pat={d:"hate-grind",b:"dronebass",k:"darkchrom",p:"noisewash"};take.aud.bpm=150;
const count={},sections=new Set();
for(let i=0;i<songBars(take.pat)*16;i++){
const frame=songFrame(i,true,take.pat);sections.add(frame.name);
const ev=compileStep(i%16,.05+i*.1,{session:take,tick:i,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:.1});
count[frame.name]=(count[frame.name]||0)+ev.length;
if(frame.name==="Breakdown")assert(!ev.some(e=>e.voice==="kick"||e.voice==="bass"),"breakdown must breathe");
}
assert(sections.size===7&&Object.values(count).every(n=>n>0),"all sections play");
assert(compileStep(0,205,{session:take,tick:2048,stepCount:16,muteMap:{}}).length===0,"song ends");
const midi=midiBytes(take);assert(midi.length>1000,"full song MIDI");
return {bars:songBars(take.pat),sections:count,midiBytes:midi.length};
`);
console.log(JSON.stringify(songTest(assert),null,2));

const clubTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.song=false;take.pat={d:"club-hypnotic",b:"club-pedal",k:"club-acid",p:"club-air",keysVoice:"club_acid",drumMachine:"club909"};take.aud={bpm:138,pocket:30,swing:8,acidAccent:100,acidSlide:100,phraseMotion:100,mutation:100};
for(const lane of LANES)take.seq[lane]=take.seq[lane].map(step=>({...step,r:1,t:0}));
const render=tick=>compileStep(tick%16,.05+tick*.11,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true});
const events=Array.from({length:128},(_,tick)=>render(tick)).flat();
assert(events.some(e=>e.articulation?.slide),"acid slide scheduled");
assert(events.some(e=>e.articulation?.accent===1),"acid accent scheduled");
assert(new Set(events.filter(e=>e.articulation).map(e=>e.articulation.cutoff)).size>4,"phrase timbre changes");
assert(!events.some(e=>["kickSub","kickBody","kickClk","bassSub"].includes(e.voice)),"no competing sub layers");
assert(render(5).some(e=>e.articulation?.slide),"deterministic slide");
take.seq.h[15].hit=0;assert(!render(31).some(e=>e.voice==="hat"),"explicit silence defeats mutation");
return {club:"passed",events:events.length};
`);
console.log(JSON.stringify(clubTest(assert),null,2));

const technoStylesTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const results={};
for(const style of TECHNO_STYLES){
const take=session();take.song=false;take.seed=7;
take.pat={d:style.id,b:style.id,k:style.keysId||style.id,p:style.id,keysVoice:style.keysId?"club_acid":"club_stab",drumMachine:"club909"};
take.aud={...take.aud,bpm:style.bpm[0],swing:style.swing,pocket:0};
for(const lane of LANES)take.seq[lane]=take.seq[lane].map(step=>({...step,r:1,t:0}));
const sixteenth=60/style.bpm[0]/4,render=tick=>compileStep(tick%16,.05+tick*sixteenth,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true,sixteenth});
const bar=Array.from({length:64},(_,tick)=>render(tick).map(e=>({...e,tick})));
const events=bar.flat();
const kicks=events.filter(e=>e.voice==="kick");
assert(kicks.length>=16,style.id+" kicks four to the floor over four bars");
for(const beat of [0,4,8,12])assert(kicks.some(e=>e.tick%16===beat),style.id+" kick on beat "+beat);
assert(events.some(e=>e.voice==="bass"),style.id+" plays bass");
assert(events.some(e=>e.voice==="hat"),style.id+" plays hats");
if(style.grid.o.some(v=>v>.5))assert(events.some(e=>e.voice==="open"&&[2,6,10,14].includes(e.tick%16)),style.id+" open hat on the offbeat");
const bassSteps=new Set(events.filter(e=>e.voice==="bass").map(e=>e.tick%16));
if(style.bass.length>=4&&style.id!=="techno-rolling")for(const beat of [0,4,8,12])assert(!bassSteps.has(beat),style.id+" bass leaves beat "+beat+" to the kick");
const off=events.filter(e=>e.voice==="hat"&&e.tick%2===1);
if(style.swing===0)for(const e of off)assert(Math.abs(e.time-(.05+e.tick*sixteenth))<1e-6,style.id+" stays on the grid");
results[style.id]=events.length;
}
return results;
`);
console.log(JSON.stringify(technoStylesTest(assert)));

const concreteTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.song=true;take.seed=42;take.pat={d:"club-concrete",b:"concrete-bass",k:"concrete-motif",p:"concrete-air",keysVoice:"concrete_voice",drumMachine:"club909"};take.aud={bpm:138,pocket:30,swing:8,phraseMotion:38,mutation:24};take.lengths={h:15};
for(const lane of LANES)take.seq[lane]=take.seq[lane].map(step=>({...step,r:1,t:0}));
const sixteenth=60/138/4,render=tick=>compileStep(tick%16,.05+tick*sixteenth,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true,sixteenth});
const events=Array.from({length:32},(_,tick)=>render(tick)).flat();
assert(events.some(e=>e.voice==="keys"&&e.time<1),"early motif");
assert(events.some(e=>e.voice==="bass"&&e.time<1),"early bass");
assert(songBars(take.pat)===128&&songFrame(0,true,take.pat).lanes.includes("keys"),"full arrangement");
const phrases=Array.from({length:8},(_,bar)=>JSON.stringify(Array.from({length:16},(_,i)=>render(bar*16+i)).flat().filter(e=>e.voice==="keys").map(e=>e.args[0])));
assert(new Set(phrases).size>=3,"motivic development");
take.seq.keys[1].off=true;assert(!render(1).some(e=>e.voice==="keys"),"explicit silence preserved");
return {concrete:"passed",firstKeys:events.find(e=>e.voice==="keys").time,firstBass:events.find(e=>e.voice==="bass").time,phraseVariants:new Set(phrases).size};
`);
console.log(JSON.stringify(concreteTest(assert),null,2));

const wearTest=new Function("assert",extract("function wearProcessor()","function createAnalogRig(")+`
const processors={};
class AudioWorkletProcessor{}
const sampleRate=44100,registerProcessor=(name,cls)=>{processors[name]=cls;};
wearProcessor();
const Processor=processors["trym-wear"],a=new Processor(),b=new Processor(),input=Float32Array.from({length:2048},(_,i)=>.7*Math.sin(i*.1));
const output=new Float32Array(input.length),bypass=new Float32Array(input.length);
a.process([[input]],[[output]],{amount:[.7],color:[.6]});
b.process([[input]],[[bypass]],{amount:[0],color:[0]});
assert(output.every(Number.isFinite),"finite wear output");
assert(output.some((x,i)=>Math.abs(x-input[i])>.001),"wear changes signal");
assert(bypass.every((x,i)=>x===input[i]),"zero controls bypass");

const tape=new processors["trym-tape-memory"](),cleanTape=new processors["trym-tape-memory"]();
tape.process([[input]],[[output]],{wear:[1]});
cleanTape.process([[input]],[[bypass]],{wear:[0]});
assert(output.every(Number.isFinite),"finite tape output");
assert(output.some((x,i)=>Math.abs(x-input[i])>.001),"tape changes signal");
assert(bypass.every((x,i)=>x===input[i]),"tape zero bypass");
const Glue=processors["trym-programme-glue"],glue=new Glue(),cleanGlue=new Glue();
const loud=new Float32Array(44100).fill(.95),right=new Float32Array(44100).fill(.2),leftOut=new Float32Array(44100),rightOut=new Float32Array(44100);
glue.process([[loud,right]],[[leftOut,rightOut]],{amount:[1]});
assert(leftOut.every(Number.isFinite)&&rightOut.every(Number.isFinite),"finite glue output");
assert(leftOut.at(-1)<.9&&leftOut.at(-1)>0,"sustained compression");
assert(Math.abs(leftOut.at(-1)/loud.at(-1)-rightOut.at(-1)/right.at(-1))<1e-6,"stereo linked reduction");
const sustained=glue.history,quiet=new Float32Array(4410).fill(.03),quietOut=new Float32Array(4410);
const reduction=glue.reduction;
glue.process([[quiet]],[[quietOut]],{amount:[1]});
assert(glue.reduction<reduction&&glue.history<sustained,"release recovers after loud signal");
cleanGlue.process([[input]],[[bypass]],{amount:[0]});
assert(bypass.every((x,i)=>x===input[i]),"glue zero bypass");
return {samples:input.length,finite:true,zeroBypass:true,tape:"passed",programmeGlue:"passed"};
`);
console.log(JSON.stringify(wearTest(assert),null,2));

const wavTest=new Function("assert",extract("function encodeWav16(","async function exportWAV(")+`
const left=Float32Array.from([-2,-1,0,.5,1,2,NaN,Infinity]),right=Float32Array.from([1,.5,0,-.5,-1,-2,Infinity,NaN]);
for(const sampleRate of [44100,48000,96000]){
const wav=encodeWav16({numberOfChannels:2,length:left.length,sampleRate,getChannelData:c=>c?right:left});
const v=new DataView(wav);
assert(v.byteLength===76&&v.getUint32(4,true)===68&&v.getUint32(40,true)===32,"WAV lengths");
assert(v.getUint16(22,true)===2&&v.getUint32(24,true)===sampleRate&&v.getUint32(28,true)===sampleRate*4,"WAV format");
assert(v.getInt16(44,true)===-32768&&v.getInt16(46,true)===32767,"PCM clipping and interleave");
assert(v.getInt16(68,true)===0&&v.getInt16(70,true)===0&&v.getInt16(72,true)===0&&v.getInt16(74,true)===0,"nonfinite silence");
}
return {wavRates:[44100,48000,96000],headers:true,clipping:true,interleave:true,nonfinite:true};
`);
console.log(JSON.stringify(wavTest(assert),null,2));

const playbackSource=extract("async function startPlayback(","function reportAudioStartupFailure(");
const cancellationCheck=new Function("assert",playbackSource+`
let resolveBoot,claims=0,starts=0;
const st_={playing:false,started:false};
const initAudio=()=>new Promise(resolve=>{resolveBoot=resolve;});
const stopPresetPreview=()=>{},applyFX=()=>{},claimOwner=()=>{claims++},startClock=()=>{starts++};
return (async()=>{
const pending=startPlayback();
st_.playRequest++;
resolveBoot();
await pending;
assert(st_.started,"completed initialization can be reused");
assert(!st_.playing&&claims===0&&starts===0,"cancelled startup cannot claim or play");
return "cancelled startup: PASS";
})();
`);
console.log(await cancellationCheck(assert));

const refinementTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.song=true;take.pat={d:"club-hypnotic",b:"club-pedal",k:"club-stabs",p:"club-air",keysVoice:"club_stab",drumMachine:"club909"};
take.aud={bpm:138,pocket:30,swing:8,phraseMotion:38,mutation:24,performanceDensity:50};
take.seed=20261217;for(const lane of LANES)take.seq[lane]=take.seq[lane].map(step=>({...step,r:1,t:0}));
const events=(tick)=>compileStep(tick%16,.1+tick*.11,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true,applyTranspose:true});
const first=Array.from({length:16},(_,i)=>events(i)).flat();
assert(first.some(e=>e.voice==="bass")&&first.some(e=>e.voice==="keys"),"Concrete motif enters in first bar");
assert(!first.some(e=>e.voice==="pads"),"opening retains space");
assert(Array.from({length:16},(_,i)=>events(64+i)).flat().some(e=>e.voice==="pads"),"pads enter in fifth bar");
assert(songBars(take.pat)===128,"extended arrangement retained");
const phrase=Array.from({length:64},(_,i)=>events(i)).flat();
assert(phrase.some(e=>e.voice==="bass"&&Math.abs(e.args[0]-130.8128)<.1),"four-bar bass turnaround");
take.aud.performanceDensity=0;take.seq.h[1].hit=.8;
assert(events(1).some(e=>e.voice==="hat"),"explicit hit survives density");
assert(events(0).some(e=>e.voice==="kick"),"density preserves kick");
assert(!events(3).some(e=>e.voice==="hat"),"minimum density thins generated hats");
return "Concrete opening, phrase, density and explicit overrides: PASS";
`);console.log(refinementTest(assert));

const meterTest=new Function("assert",extract("function renderMetrics(","async function exportWAV(")+`
const samples=Float32Array.from([0,.5,-.5,NaN,1]);
const result=renderMetrics({numberOfChannels:1,getChannelData:()=>samples});
assert(result.peakDb===0&&result.clipped===1&&result.invalid===1,"peak and invalid accounting");
assert(result.estimatedIntersampleDb>=result.peakDb&&result.crestDb>=0,"intersample and crest bounds");
return "render metrics: PASS";
`);console.log(meterTest(assert));

const auditionTest=new Function("assert",extract("function auditionGate(","async function testAudio(")+`
const calls=[],st_={playing:false},audioTime=()=>2,outputGate={gain:{cancelScheduledValues:(...a)=>calls.push(a),setValueAtTime:(...a)=>calls.push(a),linearRampToValueAtTime:(...a)=>calls.push(a)}};
auditionGate(1.1);assert(calls.at(-1)[0]===0&&calls.at(-1)[1]===3.1,"idle audition closes");
st_.playing=true;const before=calls.length;auditionGate(1.1);assert(calls.length===before,"audition does not close running transport");
return "audition gate: PASS";
`);console.log(auditionTest(assert));

const scenesTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.pat={d:"club-hypnotic",b:"club-pedal",k:"club-stabs",p:"club-air",keysVoice:"club_stab",drumMachine:"club909"};take.aud={bpm:138,pocket:30,swing:8,phraseMotion:100};
const s={song:true,tick:5,queuedScene:3};
assert(takeQueuedScene(s,take.pat)===null&&s.queuedScene===3,"wait for bar");
s.tick=15;assert(takeQueuedScene(s,take.pat)===64*16&&s.queuedScene===null,"launch breakdown at next bar");
assert(sceneStart(take.pat,99)===null,"invalid scene");
take.seq.keys[2].cutoffLock=1.5;
const e=compileStep(2,.3,{session:take,tick:2,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true});
assert(e.some(e=>e.voice==="keys"&&e.articulation.cutoff===1.5),"explicit cutoff lock");
restoreSession(take);assert(seq_.keys[2].cutoffLock===1.5,"lock survives session restore");
return "quantized scenes and cutoff locks: PASS";
`);console.log(scenesTest(assert));

const generatorTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+extract("function varyClubTake(","function randomize(")+`
const take=session();take.pat={d:"club-hypnotic",b:"club-pedal",k:"club-stabs",p:"club-air"};
const a=JSON.parse(JSON.stringify(take.seq)),b=JSON.parse(JSON.stringify(a)),before=JSON.stringify(a);
varyClubTake(a,take.pat,123,()=>false);varyClubTake(b,take.pat,123,()=>false);
assert(JSON.stringify(a)===JSON.stringify(b)&&JSON.stringify(a)!==before,"deterministic musical variation");
const locked=JSON.parse(before);varyClubTake(locked,take.pat,123,()=>true);assert(JSON.stringify(locked)===before,"locked lanes untouched");
return "generation variation and locks: PASS";
`);console.log(generatorTest(assert));
const loudnessTest=new Function("assert",extract("function renderMetrics(","async function exportWAV(")+`
const sampleRate=48000,samples=Float32Array.from({length:sampleRate*2},(_,i)=>.1*Math.sin(2*Math.PI*1000*i/sampleRate));
const mono=estimateIntegratedLoudness({sampleRate,numberOfChannels:1,getChannelData:()=>samples});
const stereo=estimateIntegratedLoudness({sampleRate,numberOfChannels:2,getChannelData:()=>samples});
assert(Math.abs(mono+23)<.4,"1 kHz mono reference");
assert(Math.abs(stereo-mono-3.0103)<.01,"stereo energy sum");
assert(estimateIntegratedLoudness({sampleRate,numberOfChannels:1,getChannelData:()=>new Float32Array(sampleRate)})===null,"silence gated");
return {loudness:"PASS",mono,stereo};
`);console.log(JSON.stringify(loudnessTest(assert)));

const readinessSource=extract("graph.ready.then(ok=>","\nst_.randomizeFxPending=false;");
const exportCleanup=extract("}finally{\nif(context&&Tone.getContext()!==context)","\nif(resume)").slice("}finally{\n".length);
const reverbTest=new Function("assert",`
return (async()=>{
let resolve,applied=0,reverbReady=false;
const context={},live={rawContext:context},offline={rawContext:{}};
let current=offline;
const Tone={getContext:()=>current,setContext:x=>current=x};
const graph={ready:new Promise(r=>resolve=r)};let liveGraph=graph;
const st_={exporting:true,offlineRendering:true},document={body:{inert:true}},$id=()=>({disabled:true});
const applyFX=()=>{assert(!st_.offlineRendering,"no live FX updates during export");applied++;};
${readinessSource}
resolve(true);await Promise.resolve();await Promise.resolve();
assert(reverbReady,"live readiness survives offline context");
assert.equal(applied,0,"defer live updates during export");
{const context=live;${exportCleanup}}
assert.equal(current,live,"restore live context");
assert.equal(applied,1,"apply deferred readiness after export");
assert(!st_.offlineRendering,"clear export state");
return "live reverb readiness during offline export: PASS";
})();
`);
console.log(await reverbTest(assert));

const finalCouncilTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.song=true;take.pat={d:"club-hypnotic",b:"club-pedal",k:"club-stabs",p:"club-air",keysVoice:"club_stab",drumMachine:"club909"};
take.seed=20261217;take.aud={bpm:138,pocket:30,swing:8,phraseMotion:38,mutation:24,performanceDensity:50};
for(const lane of LANES)take.seq[lane]=take.seq[lane].map(step=>({...step,r:1,t:0}));
const events=i=>compileStep(i%16,.1+i*.11,{session:take,tick:i,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true,applyTranspose:true});
for(let routing=0;routing<=3;routing++)for(let bag=0;bag<=3;bag++){
take.aud.noteRouting=routing;take.aud.pitchRhythm=bag;
take.seq.keys[0].off=true;take.seq.p[0].off=true;
assert(!events(0).some(e=>["keys","pads"].includes(e.voice)),"disabled step must remain silent in all modes");
take.seq.keys[2].note=["C5"];take.seq.keys[2].cutoffLock=1.5;
const note=events(2).find(e=>e.voice==="keys");
assert(note&&note.args[0].join()==="C5"&&note.articulation.cutoff===1.5,"explicit note and cutoff survive routing");
}
delete take.seq.keys[0].off;delete take.seq.p[0].off;delete take.seq.keys[2].note;delete take.seq.keys[2].cutoffLock;
take.aud.noteRouting=take.aud.pitchRhythm=0;
const second=Array.from({length:384},(_,i)=>events(1408+i)).flat();
assert(second.some(e=>e.voice==="keys"&&e.args[0].includes("G4")),"second drop develops motif");
assert(second.some(e=>e.voice==="pads"&&e.args[0].includes("C#4")),"independent pad movement");
const count=density=>{take.aud.performanceDensity=density;const counts={};for(let i=0;i<2048;i++)for(const e of events(i))counts[e.voice]=(counts[e.voice]||0)+1;return counts;};
const low=count(0),mid=count(50),high=count(100);
for(const v of ["kick","bass"])assert(low[v]===mid[v]&&mid[v]===high[v],"core beat stable");
for(const v of ["hat","snare","clap","open","keys","pads"])assert(high[v]>mid[v],"density develops "+v+" "+JSON.stringify({mid,high}));
return {finalCouncil:"PASS",low,mid,high};
`);console.log(JSON.stringify(finalCouncilTest(assert)));
const stereoTest=new Function("assert",extract("function renderMetrics(","async function exportWAV(")+`
const sampleRate=48000,left=Float32Array.from({length:4800},(_,i)=>.2*Math.sin(2*Math.PI*80*i/sampleRate)),right=left.map(x=>-x);
const mono=stereoBandMetrics({sampleRate,numberOfChannels:2,getChannelData:()=>left});
const anti=stereoBandMetrics({sampleRate,numberOfChannels:2,getChannelData:i=>i?right:left});
assert(Math.abs(mono.stereoCorrelation-1)<1e-9&&Math.abs(mono.monoFoldDb)<1e-9,"mono reference");
assert(anti.stereoCorrelation<-.999&&anti.monoFoldDb<=-100,"opposite phase reference");
assert(Math.abs(mono.approxMonoBandShares.reduce((a,b)=>a+b,0)-1)<1e-9,"band shares");
return "stereo and spectral reference: PASS";
`);console.log(stereoTest(assert));

const capturedScenesTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.song=true;take.pat={d:"club-hypnotic",b:"club-pedal",k:"club-stabs",p:"club-air"};const s={tick:15,scenePlan:{drum:take.pat.d,jumps:[{at:0,tick:0}]}};
assert(recordSceneJump(s,take.pat,64*16),"capture jump");
take.scenePlan=s.scenePlan;
const ticks=sceneTimeline(take);assert(ticks[15]===15&&ticks[16]===1024&&ticks.at(-1)===2047&&ticks.length===1040,"arrangement mapping");
assert(!recordSceneJump(s,take.pat,0),"refuse oversized repeat");
assert(validScenePlan({drum:take.pat.d,jumps:[{at:0,tick:1}]},take.pat)===null,"reject unaligned import");
assert(validScenePlan({drum:"basic",jumps:[{at:0,tick:0}]},take.pat)===null,"reject incompatible import");
restoreSession(take);assert(JSON.stringify(session().scenePlan)===JSON.stringify(take.scenePlan),"capture survives session round trip");
const bytes=midiBytes(take);assert(bytes.length>22&&new DataView(bytes.buffer).getUint32(18)===bytes.length-22,"captured arrangement MIDI");
return "scene capture and export timeline: PASS";
`);console.log(capturedScenesTest(assert));
const lockTest=new Function("assert",extract("function styleRespectsLocks(","function loadPreset(")+`
const pat={d:"a",b:"b",k:"c",p:"d"},other={...pat,k:"new"};
assert(!styleRespectsLocks(other,pat,lane=>lane==="keys"),"locked key pattern");
assert(styleRespectsLocks(other,pat,lane=>lane==="bass"),"unlocked key pattern");
return "style lock compatibility: PASS";
`);console.log(lockTest(assert));

const nativeOfflineTest=new Function("assert",`
const original={},events=[];let active=original;
const window={OfflineAudioContext:class {constructor(channels,length,rate){this.channels=channels;this.length=length;this.rate=rate;}}};
const Tone={getContext:()=>active,setContext:x=>{active=x;},OfflineContext:class{constructor(raw){this.raw=raw;}render(){events.push("render");return Promise.resolve(this.raw);}}};
`+extract("async function renderNativeOffline(","async function exportWAV(")+`
return (async()=>{
const raw=await renderNativeOffline(async ctx=>{assert(active===ctx,"offline context owns scheduling");events.push("schedule");},.1,2,44100);
assert(raw.length===4410&&raw.channels===2&&active===original&&events.join()==="schedule,render","native offline restoration");
let rejected=false;try{await renderNativeOffline(async()=>{throw Error("injected");},.1,2,44100);}catch(e){rejected=e.message==="injected";}
assert(rejected&&active===original,"restore live context on rejected scheduling");
return "native offline context: PASS";
})();
`);console.log(await nativeOfflineTest(assert));

const factorySongTest=new Function("assert",extract("function resetFactorySong(","function prepareFactorySong(")+`
const LANES=["k","s","c","h","o","b","keys","p"],DRUM_LANES=LANES.slice(0,5);
const state={song:false,tick:1800,idx:8,scenePlan:{},queuedScene:2,songEndAt:99,stepCount:64,bank:3,laneLengths:{b:7,h:5},muteState:{b:1,h:1},visualQueue:[1]};
const seq=Object.fromEntries(LANES.map(l=>[l,[{off:true,note:"F2"}]]));
resetFactorySong(state,seq,l=>l==="bass");
assert(state.song&&state.tick===-1&&state.idx===-1&&state.scenePlan===null&&state.songEndAt===null&&state.visualQueue.length===0,"factory song starts at beginning");
assert(state.muteState.b===1&&state.laneLengths.b===7&&seq.b[0].off,"locked bass preserved");
assert(state.muteState.h===0&&state.laneLengths.h===undefined&&seq.h.length===64&&!seq.h[0].off,"unlocked lanes restored");
resetFactorySong(state,seq,()=>false);
assert(state.stepCount===16&&state.muteState.b===0&&!seq.b[0].off,"unlocked factory preset is complete");
return "factory song reset and locks: PASS";
`);console.log(factorySongTest(assert));

const factoryCatalogue=extract("const TECHNO_PRESETS=","const TECHNO_DRUMS=");
const factoryCatalogueTest=new Function("assert",prefix+sources[0]+factoryCatalogue+techno+sources[1]+state+sources.slice(2).join("\n")+`
assert.equal(LEGACY_PRESETS.length,1);
assert.equal(new Set(LEGACY_PRESETS.map(p=>p.n)).size,LEGACY_PRESETS.length,"unique archive labels");
assert.equal(new Set(LEGACY_PRESETS.map(p=>[p.d,p.b,p.k,p.p].join("|"))).size,LEGACY_PRESETS.length,"selection round trips");
for(const [name,drums,keys,bpm] of [
["Life Study","dilla_classic","legacy:dilla_life",90]
]){
const preset=LEGACY_PRESETS.find(p=>p.n===name);
assert.deepEqual([preset.d,preset.k,preset.bpm[0]],[drums,keys,bpm]);
assert(preset.voice.every(id=>Object.hasOwn(PATCH_CATALOGUE,id)),"missing playable voice "+name);
assert(Object.hasOwn(LEGACY_PRINTS,preset.print),"missing analogue print "+name);
}
let presets=0,events=0;
for(const style of PRESETS.filter(s=>!s.preset)){
const take=session();take.song=true;take.pat={d:style.d,b:style.b,k:style.k,p:style.p,keysVoice:["club-acid","acid"].includes(style.k)?"club_acid":"club_stab",drumMachine:isTechno(style.d)?"club909":"mpc60"};
take.aud={bpm:style.bpm[0],pocket:30,swing:style.sw[0],phraseMotion:58,mutation:32,performanceDensity:62};
for(const [key,table] of Object.entries(PATTERN_TABLES))assert(Object.hasOwn(table,take.pat[key]),style.n+" missing "+key);
for(const lane of LANES)take.seq[lane]=take.seq[lane].map(s=>({...s,r:1,t:0}));
const counts={},voices=new Set();
for(let tick=0;tick<songBars(take.pat)*16;tick++){
const frame=songFrame(tick,true,take.pat);
const notes=compileStep(tick%16,.05+tick*.2,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true});
counts[frame.name]=(counts[frame.name]||0)+notes.length;
for(const event of notes)voices.add(event.voice);
events+=notes.length;
}
assert(Object.keys(counts).length===7&&Object.values(counts).every(n=>n>0),style.n+" empty section");
for(const voice of ["bass","keys","pads"])assert(voices.has(voice),style.n+" missing "+voice);
presets++;
}
return {factoryCatalogue:"PASS",presets,events};
`);console.log(JSON.stringify(factoryCatalogueTest(assert)));

const authoredTracksTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const result=[];
assert(TRACK_SCORES.length===4,"four written tracks");
for(const p of TRACK_SCORES){
const base=session();base.aud={bpm:96,pocket:68,swing:35,performanceDensity:50};const take=buildClubPreset(p,base),bars=songBars(take.pat),sec=60/p.bpm/4;
assert(take.steps===64&&take.seed===p.seed&&bars===p.bars.reduce((a,b)=>a+b,0)&&bars<=128,"complete track");
assert(JSON.stringify(take)===JSON.stringify(buildClubPreset(p,base)),"deterministic load");
assert(take.sample.pattern.every(x=>x===null)&&Object.values(take.mute).every(x=>!x),"clean session");
assert(KEYS_PATS[p.id].length===64&&PAD_PATS[p.id].length===64&&BASS_PATS[p.id].split(",").length===64,"four-bar score");
const events=i=>compileStep(i%64,.05+i*sec,{session:take,tick:i,stepCount:64,muteMap:{},applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:sec});
const counts={},melody=new Set();let firstKeys=null,firstBass=null;
for(let i=0;i<bars*16;i++){
const es=events(i);assert(JSON.stringify(es)===JSON.stringify(events(i)),"reproducible score");
for(const e of es){assert(Number.isFinite(e.time)&&e.time>=0,"valid event time");counts[e.voice]=(counts[e.voice]||0)+1;if(e.voice==="keys"){melody.add(e.args[0].join(" "));firstKeys??=i;}if(e.voice==="bass")firstBass??=i;}
}
for(const voice of ["kick","hat","snare","clap","open","bass","keys","pads"])assert(counts[voice]>0,"audible lane "+p.name+" "+voice);
assert(firstKeys<16&&firstBass<16&&melody.size>=4,"immediate melodic identity");
assert(songFrame(bars*16,true,take.pat).name==="End","arrangement ends");
assert(validScenePlan({drum:p.id,jumps:[{at:0,tick:0}]},take.pat),"capture compatible");
assert(midiBytes(take).length>22,"MIDI score");
result.push({name:p.name,bpm:p.bpm,bars,events:Object.values(counts).reduce((a,b)=>a+b,0),voicings:melody.size,firstKeys,firstBass});
}
assert(new Set(TRACK_SCORES.map(p=>JSON.stringify(p.keys))).size===4,"unique compositions");
return {authoredTracks:"PASS",result};
`);console.log(JSON.stringify(authoredTracksTest(assert)));

const restraintTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+
`const result=[];for(const p of TRACK_SCORES){
assert(p.audio.rumble<=20&&p.audio.delay<=60&&p.audio.reverb<=40&&p.audio.mutation<=4&&p.audio.duck<=50,"bounded low end and effects "+p.name);
assert(p.bass.length<=12&&p.keys.length<=16&&p.keys.every(([,n])=>n.length<=(p===TRACK_SCORES[0]?3:2))&&p.pads.length<=3,"sparse score "+p.name);
assert(p.drums.h.every(([i])=>!p.drums.o.some(([j])=>j===i)),"no competing hats "+p.name);
const take=buildClubPreset(p,session());assert(take.seq.p.every(s=>s.g<1),"short pad gates");
for(const stage of ["console","phase","sampler","motion","drumSonitex","drumVcs","tape","wobble","vinyl","crackle"])assert(take.aud[stage]>0,p.name+" bypasses "+stage);
assert(take.aud.tape>=47&&take.aud.drumVcs>=59,p.name+" returns to old near-dry processing");
assert(songFrame(0,true,take.pat).lanes.includes("keys")&&!songFrame(0,true,take.pat).lanes.includes("p"),"clear introduction");
result.push({name:p.name,bass:p.bass.length,keys:p.keys.length,pads:p.pads.length});
}return {restraint:"PASS",result};`);console.log(JSON.stringify(restraintTest(assert)));

const industrialTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
for(const piece of MIRROR.techno){
const take=session();take.song=false;take.pat={...piece.browser,keysVoice:piece.voice,drumMachine:"club909"};
take.aud={bpm:piece.bpm,swing:100,pocket:100,performanceDensity:50};
for(const lane of LANES)take.seq[lane]=take.seq[lane].map(s=>({...s,r:1,t:25}));
const voices=new Set();
for(let tick=0;tick<320;tick++){
const at=.05+tick*.1;
const events=compileStep(tick%16,at,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,addSwing:true,sixteenth:.1});
for(const e of events){assert(Math.abs(e.time-at)<1e-9,"techno event off grid: "+e.voice);voices.add(e.voice);}
}
for(const name of ["ghostKick","lowTom","steelRim","relayHit","noiseBlast"])assert(voices.has(name),"missing "+name);
}
return "industrial grid: five tracks, five independent voices";
`);console.log(industrialTest(assert));

const sharedGrooveTest=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
for(const phase of [0,1,2]){
const counts={};for(let tick=0;tick<960;tick++)for(const hit of industrialHits(tick,{phase,weight:1}))counts[hit.voice]=(counts[hit.voice]||0)+1;
assert(counts.ghostKick===120&&counts.lowTom===135&&counts.steelRim===320&&counts.relayHit===48&&counts.noiseBlast===90,"periodic groove counts");
}
return "shared industrial cycles: PASS";
`);console.log(sharedGrooveTest(assert));

const previewTest=new Function("assert",prefix+sources[0]+factoryCatalogue+techno+sources[1]+state+
extract("function resetFactorySong(","function prepareFactorySong(")+
extract("function presetPreviewTake(","async function exportWAV(")+`
const FACTORY_AUDIO={...CLUB_AUDIO,...SOUL_AUDIO,bpm:128};
const before=JSON.stringify(session());
const girl={...PRESETS.find(s=>s.n==="Life Study"),n:"Glow",b:"legacy:slum_village",k:"legacy:slum_village",p:"legacy:slum_village",bpm:[98,98]},club=PRESETS.find(s=>s.n==="Pressure Print");
const soulTake=presetPreviewTake(girl),clubTake=presetPreviewTake(club);
assert.equal(soulTake.aud.bpm,98);assert.equal(soulTake.steps,16);
assert.equal(clubTake.steps,64);assert.equal(clubTake.aud.tape,66);
assert(!songFrame(0,true,soulTake.pat).lanes.includes("p"));
assert(!songFrame(0,true,soulTake.pat).lanes.includes("b"));
assert(songFrame(64,true,soulTake.pat).lanes.includes("p"));
assert(KEYS_PATS[clubTake.pat.k][1]&&BASS_PATS[clubTake.pat.b].split(",")[2]);
assert(presetPreviewGain({peakDb:-10,estimatedIntersampleDb:-4,estimatedLufs:-32,invalid:0})<1.27,"peak cap wins");
assert.throws(()=>presetPreviewGain({peakDb:-100,estimatedIntersampleDb:-100,estimatedLufs:null,invalid:0}),/no usable audio/);
const ui={},source={connect(){},disconnect(){},start(){this.started=true},stop(){this.stopped=true}};
const gain={gain:{setTargetAtTime(){},setValueAtTime(){},linearRampToValueAtTime(){}},connect(){},disconnect(){}};
const ctx={currentTime:0,sampleRate:44100,destination:{},createBufferSource:()=>source,createGain:()=>gain};
const $id=id=>ui[id]??={textContent:"",setAttribute(k,v){this[k]=v;}};
const document={body:{inert:false}},Tone={getContext:()=>({rawContext:ctx})};
const startToneFromGesture=()=>Promise.resolve();let mediaRecorder=null,frames=0;
const createAudioGraph=()=>({instruments:{},ready:Promise.resolve()});
const playStep=()=>{frames++};
const renderMetrics=()=>({peakDb:-9,estimatedIntersampleDb:-8,estimatedLufs:-19,invalid:0});
const renderNativeOffline=async schedule=>{assert(st_.offlineRendering&&document.body.inert);await schedule();return {get:()=>({duration:10})}};
return (async()=>{
await auditionPreset(girl);
assert(source.started&&frames===64&&previewSound&&$id("track-preview")["aria-pressed"]==="true");
assert(!document.body.inert&&!st_.offlineRendering);
assert.equal(JSON.stringify(session()),before,"audition must not alter arrangement, mixer, steps, or sample");
await auditionPreset(girl);
assert(source.stopped&&!previewSound&&$id("track-preview")["aria-pressed"]==="false");
st_.playing=true;
await auditionPreset(club);
assert.equal(frames,64,"transport and audition cannot start competing renders");
assert.match($id("track-preview-status").textContent,/Pause/);
return "audition: 64 steps, loudness cap, stop, transport isolation and unchanged session";
})();
`);console.log(await previewTest(assert));


const counterpointSource=extract("const WERCKMEISTER_CENTS=","function harmonyAt(");
const counterpointCheck=new Function("assert",`
const noteMidi=note=>{const m=/^([A-G])([#b]?)([0-8])$/.exec(note);return (+m[3]+1)*12+({C:0,D:2,E:4,F:5,G:7,A:9,B:11}[m[1]])+(m[2]==="#"?1:m[2]==="b"?-1:0);};
`+counterpointSource+`
const chord={keys:["C3","E3","G3","C4"],bass:"C2",steps:16};
const subject=fugueLine(chord),answer=fugueLine(chord,{shift:7}),counter=fugueLine(chord,{invert:true});
assert.deepEqual(subject.map(event=>event.step),[0,3,4,6,8,11,12,14]);
for(let i=0;i<subject.length;i++){
assert.equal(answer[i].midi-subject[i].midi,7,"answer must remain a fifth above the subject");
assert.equal(counter[i].midi,snapToLadder(2*fugueLadder(chord)[1]-subject[i].midi,fugueLadder(chord)),"inverted countersubject");
}
assert.deepEqual(FUGUE_LANES,{subject:{ms:0,swing:.5},answer:{ms:13,swing:.5},counter:{ms:-9,swing:.3},pedal:{ms:-6,swing:0}});
const entries=Array.from({length:5},(_,bar)=>fugueEvents(bar*16,chord));
const voices=plan=>[...new Set(plan.events.map(event=>event.voice))];
assert.deepEqual(voices(entries[0]),["subject"]);
assert.deepEqual(voices(entries[1]),["subject","answer"]);
assert.deepEqual(voices(entries[2]),["subject","answer","counter"]);
assert.deepEqual(voices(entries[3]),["subject","answer","counter","pedal"]);
assert.deepEqual(voices(entries[4]),["subject"],"the four-bar entry cycle repeats");
const pedal=entries[3].events.find(event=>event.voice==="pedal");
assert.equal(pedal.note,36);assert.equal(pedal.offset,0);assert.equal(pedal.length,15.2);
assert.equal(fugueEvents(1,chord),null,"entries begin on their chord boundary");
return {subject:subject.length,entries:4,answerInterval:7,pedal:true,laneTiming:true};
`);
console.log(JSON.stringify(counterpointCheck(assert)));

const spaceCheck=new Function("assert",prefix+sources[0]+techno+sources[1]+state+sources.slice(2).join("\n")+`
const take=session();take.song=true;take.aud.bpm=96;
const sections=songSections(take.pat),breakdown=sections.find(section=>section.name==="Breakdown"),drop=sections.find(section=>section.name==="Second drop");
assert.equal(breakdown.bars,8);assert.equal(drop.bars,16);
const heard={Breakdown:[],["Second drop"]:[]};
for(let tick=0;tick<songBars(take.pat)*16;tick++){
const frame=songFrame(tick,true,take.pat);
if(frame.name!=="Breakdown"&&frame.name!=="Second drop")continue;
const events=compileStep(tick%16,.05+tick*.1,{session:take,tick,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:.1});
heard[frame.name].push(...events);
if(frame.name==="Breakdown"){
assert(frame.lanes.every(lane=>!DRUM_LANES.includes(lane)&&lane!=="b"),"breakdown lane membership");
assert(!events.some(event=>DRUM_VOICES.includes(event.voice)||event.voice==="bass"),"breakdown removes drums and bass");
}else{
assert(["k","b","keys","p"].every(lane=>frame.lanes.includes(lane)),"second drop restores the full arrangement");
}
}
assert(heard.Breakdown.some(event=>event.voice==="keys"),"breakdown keeps the harmonic vamp");
for(const voice of ["kick","bass","keys"])assert(heard["Second drop"].some(event=>event.voice===voice),"second drop restores "+voice);
const breakStart=sections.slice(0,sections.indexOf(breakdown)).reduce((sum,section)=>sum+section.bars*16,0);
const silence=compileStep(0,.05+breakStart*.1,{session:take,tick:breakStart,stepCount:16,muteMap:{},applyProb:true,applyRatchet:true,applyTranspose:true,addSwing:true,sixteenth:.1});
assert(!silence.some(event=>event.voice==="keys"),"non-vamp steps retain harmonic silence");
return {breakdownBars:breakdown.bars,dropBars:drop.bars,vamp:true,harmonicSilence:true,drumsAndBassRemoved:true,secondDropRestored:true};
`);
console.log(JSON.stringify(spaceCheck(assert)));
