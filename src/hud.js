import { district, shore, BRIDGE } from "./terrain.js";
import { clamp } from "./math.js";
import { cooldowns } from "./game.js";

const $ = id => document.getElementById(id);
const powers = Array.from(document.querySelectorAll("[data-power]"));
const format = n => n.toLocaleString("ko-KR");
const label = (el,text) => { if(el.textContent!==text) el.textContent=text; };

function drawMap(city,p) {
  const ctx=$("map").getContext("2d");
  const scale=p.flying?.52:1.19;
  ctx.fillStyle="#125477";ctx.fillRect(0,0,340,340);
  ctx.save();
  ctx.translate(170,170);
  ctx.rotate(p.yaw);
  ctx.scale(scale,scale);
  ctx.translate(-p.pos.x,-p.pos.z);
  paintStreets(ctx,city,p.pos,scale);
  ctx.restore();
  ctx.save();
  ctx.translate(170,170);
  ctx.fillStyle="#fff3bb43";ctx.beginPath();ctx.moveTo(0,0);ctx.arc(0,0,150,-2.14,-1);ctx.fill();
  marker(ctx);
  ctx.rotate(p.yaw);
  ctx.translate(0,-141);
  ctx.rotate(-p.yaw);
  ctx.font="bold 23px Arial";ctx.fillStyle="white";ctx.textAlign="center";ctx.lineWidth=4;
  ctx.strokeText("N",0,7);ctx.fillText("N",0,7);
  ctx.restore();
}
function marker(ctx) {
  ctx.beginPath();ctx.moveTo(0,-20);ctx.lineTo(14,14);ctx.lineTo(0,7);ctx.lineTo(-14,14);ctx.closePath();
  ctx.lineWidth=4;ctx.strokeStyle="#1e2330";ctx.stroke();ctx.fillStyle="#ffdb24";ctx.fill();
}
function paintStreets(ctx,city,pos,scale) {
  ctx.fillStyle="#374459";
  ctx.fillRect(-576,-448,896,454);
  ctx.fillRect(320,-448,64,168);ctx.fillRect(384,-448,192,737);
  ctx.fillRect(-576,6,256,283);ctx.fillRect(192,6,128,112);
  ctx.fillStyle="#978974";ctx.beginPath();ctx.moveTo(-320,5);
  for(let x=-320;x<=192;x+=8) ctx.lineTo(x,shore(x));
  ctx.lineTo(192,5);ctx.fill();
  ctx.fillStyle="#768998";
  for(let x=0;x>=-224;x-=112) ctx.fillRect(320,x-6,64,12);
  for(const b of city.buildings) {
    if(pos && (Math.abs(b.x-pos.x)*scale>198 || Math.abs(b.z-pos.z)*scale>198))continue;
    ctx.fillStyle=b.alive?b.h<45?"#798c9d":"#bbcedc":"#422b32";
    ctx.fillRect(b.x-b.w/2,b.z-b.d/2,b.w,b.d);
  }
  for(const b of city.bridge) if(b.alive && (b.kind==="deck"||b.kind==="ramp")){
    ctx.fillStyle="#bbcedc";
    ctx.fillRect(b.x-b.w/2,BRIDGE-9,b.w,18);
  }
  ctx.fillStyle="#ffb65f";
  for (const c of city.traffic) if(c.alive) ctx.fillRect(c.x-2.5,c.z-2.5,5,5);
}

export class Hud {
  constructor(settings,touch) {
    this.settings=settings;
    this.touch=touch;
    this.pointer=false;
  }
  atlas({city,player:p}) {
    const c=$("atlas").getContext("2d");
    c.save();
    c.fillStyle="#115172";c.fillRect(0,0,1152,884);
    c.translate(576,448);
    paintStreets(c,city);
    c.font='800 34px "Noto Sans KR Variable",sans-serif';
    c.textAlign="center";c.textBaseline="middle";
    for(const [name,x,z] of [
      ["광안리",-125,-166],["남천동",-458,107],["민락동",199,-129],
      ["센텀시티",444,-246],["마린시티",480,92],
      ["광안리 해수욕장",-26,23],["광안대교",0,224],["수영만",40,344]
    ]){
      c.lineWidth=10;c.strokeStyle="#061623";c.lineJoin="round";
      c.strokeText(name,x,z);
      c.fillStyle="#f8ffff";c.fillText(name,x,z);
    }
    c.translate(p.pos.x,p.pos.z);c.rotate(-p.yaw);c.scale(1.7,1.7);marker(c);
    c.restore();
  }
  reset(game) {
    this.now=0;
    this.lastMap=-1;
    this.select(0);
    this.msgTime=this.flashTime=this.hitTime=-Infinity;
    this.amount=0;
    $("gain").textContent="";
    $("hit").style.opacity="0";
    $("flash").style.opacity="0";
    this.hint();
  }
  select(power) {
    powers.forEach((button,i)=>button.classList.toggle("selected",i===power));
    $("fire").querySelector("use").setAttribute("href",["#i-blast","#i-laser","#i-rock"][power]);
  }
  message(text,duration=1.2) {
    $("notice").textContent=text;
    this.msgTime=this.now+duration;
  }
  hint() {
    this.hintTime=this.now+10;
    $("hints").innerHTML=this.touch ? "왼쪽 스틱 이동　·　화면 드래그로 조준　·　노란 버튼 공격" :
      "<b>WASD</b> 이동　<b>Shift</b> 가속 돌진　<b>F</b> 비행 전환　<b>Space / C</b> 상승 · 하강　"+
      (this.pointer?"<b>클릭</b> 공격":"<b>드래그</b> 조준　<b>클릭 / Z</b> 공격");
  }
  hit(points) {
    $("gain").textContent="+"+format(points);
    this.hitTime=this.now;
  }
  flash(color,amount) {
    $("flash").style.background=color;
    $("flash").style.opacity=amount;
    this.flashTime=this.now;this.amount=amount;
  }
  update(game) {
    const p=game.player,t=this.now=game.time;
    const active=game.hit?.target;
    label($("score"),format(game.score));
    $("score").style.fontSize=game.score>=1000000?"2em":game.score>=100000?"2.42em":"3em";
    label($("combo"),game.combo>1?"×"+game.combo+" COMBO":"");
    label($("percent"),game.percent.toFixed(1)+"%");
    label($("destroyed"),"건물 "+game.buildingCount+" / "+game.city.buildings.length);
    $("progress").style.width=game.percent+"%";
    $("cross").classList.toggle("ready",!!active);
    $("notice").style.opacity=clamp((this.msgTime-t)*5,0,1);
    $("hints").style.opacity=clamp((this.hintTime-t)*2,0,1);
    const since=t-this.hitTime;
    if(since>=0 && Number.isFinite(since)){
      $("hit").style.opacity=clamp(1-since*3.8,0,1);
      $("gain").style.opacity=clamp(1-since*1.02,0,1);
      $("gain").style.transform="translateY("+(-36*Math.min(since,1))+"px)";
    }
    if(t>=this.flashTime) $("flash").style.opacity=this.amount*clamp(1-(t-this.flashTime)*4,0,1);
    powers.forEach((button,i)=>{
      const ratio=game.cds[i]/cooldowns[i];
      button.style.setProperty("--cool",(100*ratio).toFixed(1)+"%");
      const caption=i===2?"운석":i===3?"충격파":null;
      if(caption) label(button.querySelector("span"),ratio>0?game.cds[i].toFixed(1)+"초":caption);
    });
    label($("modeLabel"),p.flying?"비행":p.swimming?"수영":"보행");
    $("modeIcon").setAttribute("href",p.flying?"#i-fly":"#i-walk");
    label($("alt"),String(Math.max(0,Math.round(p.pos.y-1.86))));
    label($("district"),district(p.pos.x,p.pos.z));
    $("map").hidden=!this.settings.minimap;
    if(t-this.lastMap>.08 && this.settings.minimap){
      drawMap(game.city,p);
      this.lastMap=t;
    }
  }
}
