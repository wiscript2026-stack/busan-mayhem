import { setupTitle } from "./title.js";
import { Sandbox } from "./game.js";
import { GameAudio } from "./audio.js";
import { Hud } from "./hud.js";
import { travelTo } from "./physics.js";
import { clamp } from "./math.js";

const $=id=>document.getElementById(id);
const touch=matchMedia("(pointer:coarse)").matches;
document.body.classList.toggle("touch",touch);
setupTitle();

const storage="busanMayhem.v1";
const settings={muted:false,volume:55,sensitivity:100,quality:"auto",shake:true,minimap:true,best:0};
try { Object.assign(settings,JSON.parse(localStorage.getItem(storage)||"{}")); } catch {}
function save() {
  try { localStorage.setItem(storage,JSON.stringify(settings)); } catch {}
}
const sound=new GameAudio(settings);
const hud=new Hud(settings,touch);
const canvas=$("world");
let game=null, lastFrame=0, frameId=0, panel=null, wasLocked=false, busy=false;
const pressed=new Set(),mobile=new Set();
let mouseHeld=false,tap=false,jump=false,drag=null,stick=null;
const panels={controls:"조작법",settings:"설정",paused:"일시정지",reset:"도시 복구",error:"실행 오류",travel:"지도 · 빠른 이동"};

function icon(id,name,text) {
  $(id+"Icon").setAttribute("href","#i-"+name);
  $(id).title=text;
  $(id).setAttribute("aria-label",text);
}
function volumeUI() {
  const on=!settings.muted && settings.volume>0;
  icon("sound",on?"audio":"mute",on?"소리 끄기":"소리 켜기");
  $("volume").value=on?settings.volume:0;
  $("volume").nextElementSibling.textContent=$("volume").value+"%";
  sound.volume();
}
for(const id of ["volume","sensitivity","quality","shake","minimap"]) {
  const el=$(id);
  if(el.type==="checkbox") el.checked=settings[id];
  else el.value=settings[id];
  el.addEventListener("input",()=>{
    settings[id]=el.type==="checkbox"?el.checked:id==="quality"?el.value:Number(el.value);
    if(id==="sensitivity") el.nextElementSibling.textContent=el.value+"%";
    if(id==="volume"){settings.muted=false;volumeUI();}
    if(id==="quality" && game) game.world.resize(settings.quality);
    save();
  });
}
$("sensitivity").nextElementSibling.textContent=settings.sensitivity+"%";
volumeUI();
$("sound").onclick=()=>{
  settings.muted=!settings.muted && settings.volume>0;
  if(!settings.volume) settings.volume=55;
  sound.open();volumeUI();save();sound.play("click");
};
if(!document.fullscreenEnabled) $("full").hidden=true;
$("full").onclick=async()=>{
  try {
    if(document.fullscreenElement) await document.exitFullscreen();
    else await document.documentElement.requestFullscreen();
  } catch { $("full").hidden=true; }
};
document.addEventListener("fullscreenchange",()=>{
  const on=!!document.fullscreenElement;
  icon("full",on?"exit":"full",on?"전체 화면 종료":"전체 화면");
});

function record() {
  if(game && game.score>settings.best){settings.best=game.score;save();}
  $("record").textContent=settings.best.toLocaleString("ko-KR");
  $("best").hidden=!settings.best;
}
record();
function display(id) {
  panel=id;
  $("veil").hidden=!id;
  $("title").inert=!!id;
  $("game").inert=!!id;
  for(const key in panels) $(key).hidden=key!==id;
  $("modal").classList.toggle("wide",id==="travel");
  if(id==="travel") hud.atlas(game);
  if(!id) return;
  $("heading").textContent=panels[id];
  $("modal").scrollTop=0;
  if(id==="paused") {
    $("finalScore").textContent=game.score.toLocaleString("ko-KR");
    $("finalPercent").textContent=game.percent.toFixed(1)+"%";
    $("resume").focus({preventScroll:true});
  } else document.querySelector(".close").focus({preventScroll:true});
}
function releaseControls() {
  pressed.clear(); mobile.clear();
  tap=mouseHeld=jump=wasLocked=false;
  drag=stick=null;
  $("stick").firstElementChild.style.transform="";
}
function pause() {
  if(!game?.running) return;
  game.running=false;
  cancelAnimationFrame(frameId);
  if(document.pointerLockElement===canvas) document.exitPointerLock();
  releaseControls();
  sound.air(0);
  record();
  display("paused");
}
function back() {
  if(panel==="paused") play();
  else if(!$("game").hidden) display("paused");
  else display(null);
}
function lookLock() {
  hud.pointer=false;
  if(touch || !canvas.requestPointerLock) {hud.hint();return;}
  try { canvas.requestPointerLock()?.catch(()=>hud.hint()); } catch { hud.hint(); }
}
function play(reset=false) {
  if(busy || game?.running) return;
  busy=true;
  sound.open();
  try {
    if(!game) game=new Sandbox(canvas,settings,sound,hud);
    else if(reset) game.reset();
    $("title").hidden=true;
    $("game").hidden=false;
    display(null);
    releaseControls();
    canvas.focus({preventScroll:true});
    game.running=true;
    lookLock();
    sound.play("start");
    lastFrame=performance.now();
    frameId=requestAnimationFrame(loop);
  } catch(e) {
    console.error(e);
    $("title").hidden=false;$("game").hidden=true;
    $("errorText").textContent="3D 화면을 열 수 없습니다. 하드웨어 가속과 WebGL 2를 지원하는 Chrome 또는 Edge에서 다시 열어 주세요.";
    display("error");
  } finally { busy=false; }
}
$("start").onclick=()=>play();
$("pause").onclick=pause;
$("resume").onclick=()=>play();
$("rebuild").onclick=()=>play(true);
$("home").onclick=()=>{
  display(null);$("game").hidden=true;$("title").hidden=false;
  $("start").querySelector("span").textContent="계속하기";
};
for(const el of document.querySelectorAll("[data-panel]")) el.onclick=()=>{
  sound.open();sound.play("click");display(el.dataset.panel);
};
document.querySelector(".close").onclick=back;
$("veil").addEventListener("click",e=>{if(e.target===$("veil")) back();});
for(const el of document.querySelectorAll("[data-power]")) el.onclick=()=>{
  if(game?.running)game.select(Number(el.dataset.power));
};
$("mode").onclick=()=>{if(game?.running) game.fly();};
$("openMap").onclick=()=>{if(game?.running){pause();display("travel");}};
$("atlas").onclick=e=>{
  const r=$("atlas").getBoundingClientRect();
  const x=(e.clientX-r.left)*1152/r.width-576;
  const z=(e.clientY-r.top)*884/r.height-448;
  travelTo(game.player,game.city.colliders,x,z);
  hud.lastMap=-1;
  play();
};

const key=(...codes)=>Number(codes.some(k=>pressed.has(k)||mobile.has(k)));
function readInput() {
  const i=game.input;
  i.forward=key("KeyW")-key("KeyS")-(stick?.y||0);
  i.right=key("KeyD")-key("KeyA")+(stick?.x||0);
  i.turn=key("ArrowRight")-key("ArrowLeft");
  i.tilt=key("ArrowDown")-key("ArrowUp");
  i.up=key("Space")-key("KeyC","ControlLeft","ControlRight");
  i.boost=key("ShiftLeft","ShiftRight")||!!stick?.boost;
  i.jump=jump;
  i.fire=mouseHeld||tap||key("KeyZ");
  jump=tap=false;
}
function loop(now) {
  if(!game.running) return;
  readInput();
  game.frame(now-lastFrame);
  lastFrame=now;
  if(game.running) frameId=requestAnimationFrame(loop);
}

document.addEventListener("pointerlockchange",()=>{
  const locked=document.pointerLockElement===canvas;
  hud.pointer=locked;
  if(locked){
    if(!game?.running){document.exitPointerLock();return;}
    hud.hint();wasLocked=true;
  } else if(wasLocked) pause();
});
document.addEventListener("keydown",e=>{
  const k=e.code;
  if(!game?.running) {
    if(k==="KeyM" && panel==="travel" && !e.repeat) {e.preventDefault();play();return;}
    if(k==="KeyP" && panel==="paused" && !e.repeat) {e.preventDefault();play();return;}
    if(k==="Escape" && panel && !e.repeat) {e.preventDefault();back();}
    return;
  }
  if(k==="Tab"||e.metaKey||e.altKey)return;
  if(k==="Escape"||k==="KeyP"){
    if(!e.repeat){e.preventDefault();pause();}
    return;
  }
  if(["Space","ArrowLeft","ArrowRight","ArrowUp","ArrowDown","ControlLeft","ControlRight"].includes(k))
    e.preventDefault();
  if(e.repeat) return;
  pressed.add(k);
  if(k==="Space") jump=true;
  if(k==="KeyF") game.fly();
  if(k==="KeyM") $("openMap").click();
  if(k==="KeyE") game.wave();
  if(k==="KeyZ") tap=true;
  if(k==="KeyH") hud.hint();
  if(/^Digit[1-3]$/.test(k))game.select(Number(k.slice(-1))-1);
});
document.addEventListener("keyup",e=>pressed.delete(e.code));
window.addEventListener("blur",pause);
document.addEventListener("visibilitychange",()=>{if(document.hidden) pause();});
window.addEventListener("pagehide",record);
window.addEventListener("resize",()=>{if(game)game.world.resize(settings.quality);});
canvas.addEventListener("webglcontextlost",e=>{
  e.preventDefault();
  pause();
});
canvas.addEventListener("webglcontextrestored",()=>{if(game)game.world.resize(settings.quality);});

function look(dx,dy,sensitivity=1) {
  const s=.00218*settings.sensitivity*.01*sensitivity;
  game.player.yaw-=dx*s;
  game.player.pitch=clamp(game.player.pitch-dy*s,-1.54,1.54);
}
document.addEventListener("mousemove",e=>{
  if(!game?.running || !hud.pointer) return;
  look(e.movementX,e.movementY);
});
canvas.addEventListener("contextmenu",e=>e.preventDefault());
canvas.addEventListener("wheel",e=>{
  if(game?.running) {e.preventDefault();game.select((game.power+(e.deltaY>0?1:2))%3);}
},{passive:false});
canvas.addEventListener("pointerdown",e=>{
  if(!game?.running) return;
  e.preventDefault();
  if(e.button===2){game.wave();return;}
  if(e.button!==0)return;
  if(hud.pointer) {mouseHeld=tap=true;return;}
  if(drag) return;
  canvas.setPointerCapture(e.pointerId);
  drag={id:e.pointerId,x:e.clientX,y:e.clientY,travel:0};
});
canvas.addEventListener("pointermove",e=>{
  if(!game?.running || drag?.id!==e.pointerId || hud.pointer)return;
  const dx=e.clientX-drag.x,dy=e.clientY-drag.y;
  drag.travel+=Math.abs(dx)+Math.abs(dy);
  drag.x=e.clientX;drag.y=e.clientY;
  look(dx,dy,touch?2.05:1.4);
});
function release(e) {
  if(e.button===0 || e.type==="pointercancel") mouseHeld=false;
  if(drag?.id===e.pointerId) {
    if(drag.travel<7 && e.type==="pointerup") tap=true;
    drag=null;
  }
}
document.addEventListener("pointerup",release);
document.addEventListener("pointercancel",release);
function joystick(e) {
  if(stick?.id!==e.pointerId) return;
  const rect=$("stick").getBoundingClientRect();
  const x=e.clientX-rect.x-rect.width/2,y=e.clientY-rect.y-rect.height/2;
  const len=Math.hypot(x,y);
  const range=Math.max(len,rect.width*.34);
  stick.x=x/range;stick.y=y/range;stick.boost=len>rect.width*.48;
  $("stick").firstElementChild.style.transform="translate("+stick.x*rect.width*.31+"px,"+stick.y*rect.height*.31+"px)";
}
$("stick").onpointerdown=e=>{
  stick={id:e.pointerId};$("stick").setPointerCapture(e.pointerId);joystick(e);
};
$("stick").onpointermove=joystick;
$("stick").onlostpointercapture=()=>{stick=null;$("stick").firstElementChild.style.transform="";};
for(const [id,code] of [["fire","KeyZ"],["ascend","Space"],["descend","KeyC"]]) {
  const el=$(id);
  el.onpointerdown=e=>{
    e.preventDefault();el.setPointerCapture(e.pointerId);mobile.add(code);
    if(code==="Space") jump=true;
    if(code==="KeyZ") tap=true;
  };
  el.onlostpointercapture=()=>mobile.delete(code);
}
