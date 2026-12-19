import * as T from "three";
import { place } from "./batch.js";
import { clamp, lerp, distanceToBox } from "./math.js";
import { createWorld } from "./renderer.js";
import { moveCar } from "./city.js";
import { Effects } from "./effects.js";
import { aim, breakWithin, makePlayer, restoreCity, stepPlayer } from "./physics.js";
import { SEA, ground } from "./terrain.js";

export const cooldowns=[.34,.149,3.6,4.5];
const powerNames=["파괴탄","열선","운석","충격파"];
const vec=new T.Vector3();

export class Sandbox {
  constructor(canvas,settings,sound,hud) {
    this.settings=settings;
    this.sound=sound;
    this.hud=hud;
    const world=this.world=createWorld(canvas,settings.quality);
    this.city=world.city;
    this.effects=new Effects(world.scene);
    this.dir=new T.Vector3();
    this.input={};
    this.running=false;
    this.fpsSamples=0;
    this.sampleMs=0;
    this.autoScale=1;
    this.reset();
  }
  reset() {
    this.time=0;
    this.player=makePlayer();
    this.shake=0;
    this.power=0;
    this.cds=[0,0,0,0];
    this.shots=[];
    this.laser=null;
    this.score=0;
    this.combo=0;
    this.lastHit=-5;
    this.buildingCount=0;
    this.percent=0;
    this.nextStep=0;
    this.nextRam=0;
    this.shadowTime=0;
    this.effects.clear();
    restoreCity(this.city);
    for(const b of this.city.buildings) for(const level of b.levels) place(level);
    for(const b of this.city.bridge) place(b);
    for(const b of this.city.props) place(b);
    for(const car of this.city.traffic) moveCar(car);
    this.world.renderer.shadowMap.needsUpdate=true;
    this.hud.reset(this);
  }
  fly() {
    const p=this.player;
    p.flying=!p.flying;
    p.vel.y=p.flying?12:Math.min(p.vel.y,0);
    this.sound.play("fly");
    this.hud.message(p.flying?"비행 모드":"보행 모드");
  }
  select(power) {
    if(power===3){this.wave();return;}
    this.power=power;
    this.sound.play("click");
    this.hud.message(powerNames[power],.7);
    this.hud.select(power);
  }
  wave() {
    if(this.cds[3]>0) return;
    this.cds[3]=cooldowns[3];
    const pos=this.player.pos.clone();
    this.explode(pos,45,null,3);
    this.effects.pulse(pos);
    this.sound.play("wave");
  }
  attack() {
    const k=this.power;
    if(this.cds[k]>0) return;
    const {target,point,surface,dist}=this.hit;
    const {pos}=this.player;
    const fx=this.effects;
    const cam=this.world.camera;
    const start=new T.Vector3(.49,-.38,-.82).applyQuaternion(cam.quaternion).add(pos);
    if(k===2 && (!target&&!surface || Math.abs(point.x)>600 || point.z< -465 || point.z>498)){
      this.hud.message("가까운 건물이나 지면을 조준하세요",.8);
      return;
    }
    this.cds[k]=cooldowns[k];
    if(k===1) {
      this.sound.play("laser");
      if(target || surface) this.explode(point,3.2,target,k);
      this.laser={point:point.clone(),until:this.time+.14};
    } else if(k===0) {
      this.sound.play("blast");
      this.shots.push({k,start,end:point,target,hit:!!(surface||target),
        duration:Math.max(.087,dist/760), age:0, next:0});
    } else {
      this.sound.play("rock");
      const from=point.clone().add(new T.Vector3(65,238,-42));
      this.shots.push({k,start:from,end:point.clone(),target,hit:true,duration:1.06,age:0,next:0});
      fx.ring(point,51,"#ff5d17",1.6);
    }
  }

  explode(point,radius,primary,k) {
    const fx=this.effects;
    const damage=breakWithin(this.city,point,radius,primary);
    const water=point.y<-.6 && ground(point.x,point.z)===SEA;
    const distance=this.player.pos.distanceTo(point);
    const strength=clamp(90/(distance+40),.25,1);
    const size=[13,3.1,40,23,7][k];
    if(k!==1 || damage.length) {
      if(k<3) fx.burst(point,size,water);
      if(k===4) fx.chips(point,7,"#ffaf21",14,true);
      this.sound.play("impact",strength*(k===1?.36:1));
      this.shake=Math.max(this.shake,strength*size*.037);
      this.hud.flash(k===3?"#39c8ff":"#ffab31",Math.min(.36,strength*size*.012));
    } else {
      fx.chips(point,1,"#ffb106",5,true);
    }
    if(k===2) {
      for(let i=0;i<5;i++) {
        const a=2*Math.PI*i/5;
        fx.burst(point.clone().add(new T.Vector3(25*Math.cos(a),3,25*Math.sin(a))),15,water);
      }
    }
    if(!damage.length) return;
    let earned=0;
    for(const event of damage) {
      fx.collapse(event,point);
      if(event.obj.kind!=="prop") this.combo++;
      earned+=event.points;
    }
    this.combo=Math.max(1,this.combo);
    earned=Math.round(earned*(1+Math.min(this.combo-1,20)*.1));
    this.score+=earned;
    this.lastHit=this.time;
    this.buildingCount=this.city.buildings.filter(b=>!b.alive).length;
    const structures=this.city.solids;
    const lost=structures.reduce((n,b)=>n+(b.alive?(b.full?1-b.h/b.full:0):1),0);
    this.percent=100*lost/structures.length;
    this.hud.hit(earned);
    if(!this.shadowTime) this.shadowTime=this.time+.45;
  }

  // Boosting deliberately breaks a path through the next obstacle. Normal
  // flight keeps its solid collision response, including landing on roofs.
  ram() {
    const p=this.player,i=this.input;
    if(!p.flying || !i.boost || this.time<this.nextRam) return;
    const sin=Math.sin(p.yaw),cos=Math.cos(p.yaw);
    const ahead=vec.set(i.right*cos-i.forward*sin,i.up,-i.right*sin-i.forward*cos);
    if(ahead.lengthSq()<.01) return;
    ahead.setLength(2.9).add(p.pos);
    for(const obj of this.city.aimables) {
      if(!obj.alive || distanceToBox(ahead,obj)>1.2) continue;
      this.nextRam=this.time+.095;
      this.explode(ahead,12,obj.parent||obj,4);
      return;
    }
  }

  projectiles(dt) {
    const fx=this.effects;
    if(this.laser && this.time<this.laser.until){
      const cam=this.world.camera;
      for(const side of [-1,1]){
        const a=new T.Vector3(.412*side,-.33,-.38).applyQuaternion(cam.quaternion).add(cam.position);
        fx.streak(a,this.laser.point,.012,"#fff3b4");
        fx.streak(a,this.laser.point,.021,"#ff3811",true);
        fx.streak(a,this.laser.point,.04,"#ff2513",true);
        fx.streak(a,this.laser.point,.065,"#bc2411",true);
      }
      fx.ball(this.laser.point,.78,"#ff5f1c");
    }
    this.shots=this.shots.filter(s=>{
      s.age+=dt;
      const t=clamp(s.age/s.duration,0,1);
      const rock=s.k===2;
      if(s.target?.axis && s.target.alive) s.end[s.target.axis]=s.target[s.target.axis];
      if(t>=1) {
        if(s.hit) this.explode(s.end,rock?56:16,s.target,s.k);
        return false;
      }
      const now=vec.lerpVectors(s.start,s.end,rock?t*t:t);
      const tail=s.start.clone().lerp(s.end,Math.max(0,(rock?t*t:t)-.18));
      fx.streak(tail,now,rock?3.4:.24,"#ff7119");
      fx.ball(now,rock?9:.7,"#ffb82d");
      fx.ball(now,rock?7.3:.49,"#fffad7");
      if(rock && s.age>s.next) {
        s.next=s.age+.027;
        fx.cloud(now.x+Math.random()*7-3.5,now.y,now.z+Math.random()*6-3,7+Math.random()*7,true);
        fx.glow(now,34,"#ff8123",.18);
      }
      return true;
    });
  }

  traffic(dt) {
    for(const car of this.city.traffic){
      if(!car.alive) continue;
      car[car.axis]+=car.speed*dt;
      if(car[car.axis]>car.high) car[car.axis]=car.low;
      if(car[car.axis]<car.low) car[car.axis]=car.high;
      if(car.deck) {
        const gap=this.city.bridge.some(b=>b.kind==="deck" && !b.alive && Math.abs(car.x-b.x)<8);
        if(gap){this.explode(new T.Vector3(car.x,car.y,car.z),1,car,1);continue;}
      }
      moveCar(car);
    }
  }
  update(dt) {
    const cam=this.world.camera,p=this.player,input=this.input;
    this.time+=dt;
    if(this.time-this.lastHit>3.1) this.combo=0;
    for(let i=0;i<4;i++) this.cds[i]=Math.max(this.cds[i]-dt,0);
    p.yaw-=input.turn*dt*2.2;
    p.pitch=clamp(p.pitch-input.tilt*dt*1.68,-1.54,1.54);
    const n=Math.ceil(dt/.016);
    for(let i=0;i<n;i++){
      this.ram();
      stepPlayer(p,this.city.colliders,input,dt/n);
      input.jump=false;
    }
    cam.rotation.set(p.pitch,p.yaw,0,"YXZ");
    cam.position.copy(p.pos);
    this.shake*=Math.exp(-7*dt);
    if (this.settings.shake) {
      const amount=Math.min(this.shake,.8);
      cam.position.y+=amount*(Math.random()-.5);
      cam.rotation.z+=amount*(Math.random()-.5)*.033;
      cam.rotation.x+=amount*(Math.random()-.5)*.025;
    }
    if(p.grounded && !p.flying && (input.forward||input.right)){
      cam.position.y+=Math.sin(p.phase)*.051;
      if(this.time>this.nextStep){this.sound.play("step");this.nextStep=this.time+(p.boost?.23:.39);}
    }
    const nextFov=lerp(cam.fov,p.boost?80:68,1-Math.exp(-6*dt));
    if(Math.abs(nextFov-cam.fov)>.001){cam.fov=nextFov;cam.updateProjectionMatrix();}
    this.sound.air(.065+p.vel.length()/135);
    cam.getWorldDirection(this.dir);
    this.effects.begin(dt,p.pos);
    this.traffic(dt);
    this.hit=aim(this.city,cam.position,this.dir);
    if(input.fire) this.attack();
    this.projectiles(dt);
    this.effects.finish();
    if(this.shadowTime && this.time>=this.shadowTime) {
      this.world.renderer.shadowMap.needsUpdate=true;
      this.shadowTime=this.effects.falls.length?this.time+.62:0;
    }
    this.hud.update(this);
    this.world.draw(this.time);
  }

  frame(ms) {
    // Reduce fill rate on integrated graphics once there are enough timing samples.
    if(this.settings.quality==="auto" && ms>1 && this.autoScale>.6) {
      this.sampleMs+=ms;this.fpsSamples++;
      if(this.sampleMs>2100 && this.fpsSamples>11) {
        if(this.sampleMs/this.fpsSamples>31) {
          this.autoScale=Math.max(.58,this.autoScale*.79);
          this.world.resize("auto",this.autoScale);
        }
        this.sampleMs=this.fpsSamples=0;
      }
    }
    this.update(clamp(ms*.001,.001,.1));
  }
}
