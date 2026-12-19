import { Vector3 } from "three";
import { rayBox, clamp, distanceToBox } from "./math.js";
import { SEA, EDGE, NORTH, ground } from "./terrain.js";

export const EYE = 1.86;
export const MAX_RANGE = 1500;
const radius = .72;
export function makePlayer() {
  return {pos:new Vector3(-188,47,44), vel:new Vector3(), yaw:-Math.PI/2-.035,
    pitch:-.051, flying:true, grounded:false,boost:false,phase:0};
}

function topAt(b,x) {
  return b.y+b.h/2+(b.slope||0)*(x-b.x);
}
function over(b,x,z) {
  return b.alive && Math.abs(x-b.x)<b.w/2+radius && Math.abs(z-b.z)<b.d/2+radius;
}
export function travelTo(p,solids,x,z) {
  x=clamp(x,-EDGE+5,EDGE-5);
  z=clamp(z,NORTH+5,435);
  let floor=ground(x,z);
  for(const b of solids) if(over(b,x,z)) floor=Math.max(floor,topAt(b,x));
  p.pos.set(x,p.flying?Math.max(48,floor+22):floor+EYE,z);
  p.vel.set(0,0,0);
  p.grounded=!p.flying;
  p.pitch=p.flying?-.27:-.05;
  p.yaw=Math.atan2(x,z-85);
}
function obstructed(x,y,z,solids) {
  for (const b of solids) if (over(b,x,z) && topAt(b,x)>y-EYE+.65 && b.y-b.h/2<y+.14) return true;
  return false;
}
export function stepPlayer(player,solids,input,dt) {
  const {pos:p,vel:v,yaw,flying}=player;
  const f=input.forward, right=input.right;
  const speed = flying ? (input.boost ? 88 : 36) : (input.boost ? 20 : 9);
  const k=speed/Math.max(1,Math.hypot(f,right));
  const ease=1-Math.exp(-(flying?9:16)*dt);
  const sin=Math.sin(yaw),cos=Math.cos(yaw);
  v.x+=((cos*right-sin*f)*k-v.x)*ease;
  v.z+=((-sin*right-cos*f)*k-v.z)*ease;
  player.boost=input.boost && !!(f || right || input.up);
  if(flying) v.y+=(input.up*speed*.82-v.y)*ease;
  else {
    if(player.grounded && input.jump) v.y=10;
    v.y=Math.max(-60,v.y-32*dt);
  }
  const x=clamp(p.x+v.x*dt,-EDGE+5,EDGE-5),z=clamp(p.z+v.z*dt,NORTH+5,435);
  if(!obstructed(x,p.y,p.z,solids)) p.x=x;
  else v.x=0;
  if(!obstructed(p.x,p.y,z,solids)) p.z=z;
  else v.z=0;
  let floor=ground(p.x,p.z), ceiling=362;
  for(const b of solids) {
    if(!over(b,p.x,p.z)) continue;
    const top=topAt(b,p.x);
    if(top<=p.y-EYE+.67) floor=Math.max(floor,top);
    else if(b.y-b.h/2>=p.y) ceiling=Math.min(ceiling,b.y-b.h/2-.16);
  }
  p.y+=v.y*dt;
  player.grounded=p.y<=floor+EYE+.001;
  if(player.grounded){p.y=floor+EYE; v.y=Math.max(0,v.y);}
  if(p.y>=ceiling){p.y=ceiling; v.y=Math.min(0,v.y);}
  player.swimming=!flying && player.grounded && floor===SEA;
  if(player.grounded && !flying) player.phase+=dt*Math.hypot(v.x,v.z)*1.36;
}

// Static and moving targets use exactly the same bounds for aiming and damage.
export function aim(city,origin,dir) {
  let dist=MAX_RANGE, target=null;
  for(const b of city.aimables || city.targets) {
    if(!b.alive) continue;
    const t=rayBox(origin,dir,b,dist);
    if(t<dist && t>.01){dist=t; target=b.parent || b;}
  }
  let surface=false;
  if(dir.y<-.0001) {
    const land=-origin.y/dir.y;
    if(land<=dist) {
      const sea=(SEA-origin.y)/dir.y;
      // Only the short band between ground level and sea level needs refinement.
      let lo=Math.max(0,land),hi=Math.min(sea,dist);
      for(let i=0;i<12;i++) {
        const m=(lo+hi)*.5;
        if(origin.y+m*dir.y>ground(origin.x+m*dir.x,origin.z+m*dir.z)) lo=m;
        else hi=m;
      }
      if(hi<dist){dist=hi;target=null;surface=true;}
    }
  }
  const point=origin.clone().addScaledVector(dir,dist);
  return {point,dist,target,surface};
}

export function restoreCity(city) {
  for(const obj of city.targets) {
    obj.alive=true;
    if(obj.levels){obj.h=obj.full;obj.y=obj.h/2;}
    if(obj.axis) obj[obj.axis]=obj.start;
  }
}

export function breakWithin(city,point,range,primary) {
  const damage=[];
  const fell = obj => {
    if(!obj.alive) return;
    if(obj.levels) {
      const base=Math.min(point.y-range*.56,obj.h-.02);
      const destroyed=obj.levels.filter(s=>s.base<obj.h-.01 && s.base+s.h>base);
      if(!destroyed.length) return;
      const old=obj.h;
      obj.h=destroyed[0].base;
      obj.y=obj.h/2;
      obj.alive=obj.h>.01;
      damage.push({obj,parts:destroyed,base:obj.h,height:old-obj.h,
        points:Math.round(obj.points*(old-obj.h)/obj.full)*10});
    } else {
      obj.alive=false;
      const value={car:150,boat:250,prop:20,tower:1200,deck:400,ramp:350};
      damage.push({obj,parts:[obj],points:value[obj.kind]??450});
    }
  };
  for(const obj of city.targets) {
    if(!obj.alive || (obj!==primary && distanceToBox(point,obj)>range)) continue;
    fell(obj);
    if(obj.kind==="tower" || (obj.kind==="pier" && obj.w>15)) {
      for(const other of city.bridge) {
        if(other.x===obj.x && (other.kind==="crossbar" || (obj.kind==="pier" && other.kind==="tower"))) fell(other);
      }
    }
  }
  return damage;
}
