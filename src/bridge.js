import { piece } from "./batch.js";
import { BRIDGE as z, DECK as top } from "./terrain.js";

const white="#fffdf5", metal="#cedce8", concrete="#b0bdc7", rail="#7294a9";
const cable = x => Math.abs(x)<=128 ? 37+65*(x/128)**2 : 31+71*((256-Math.abs(x))/128)**2;

export function makeBridge({b,bridge}) {
  const section=(kind,x,y,z,w,h,d) => {
    const obj = {...piece(),kind,x,y,z,w,h,d,tint:concrete,alive:true};
    bridge.push(obj);
    return obj;
  };
  // The deck and suspension are segmented so individual spans can fall.
  for(let i=-24;i<24;i++) {
    const a=i*16,x=a+8;
    const deck=section("deck",x,top-4,z,16,8,20);
    b.box(deck,x,top-.55,z,16,1.1,20,"#566276");
    b.box(deck,x,top-7.56,z,16,1.2,20,metal);
    b.box(deck,x,top-7,z,16,.2,18,"#536478");
    b.box(deck,x,top+.3,z,16,.6,.35,concrete);
    for(const side of [-1,1]) {
      const u=z+side*9.5;
      b.box(deck,x,top-1.06,u,16,1.18,.98,white);
      b.box(deck,x,top-7.65,u,16,.8,.96,white);
      b.box(deck,x,top+.5,u,16,.98,.53,metal);
      b.box(deck,x,top+1.08,u,16,.16,.27,white);
      b.box(deck,x,top+.025,z+side*8.38,16,.05,.22,"#ffbe47");
      for(let k=0;k<2;k++) {
        b.box(deck,x-4+k*8,top+.025,z+side*4,4,.06,.2,white);
        const from=a+k*8;
        b.beam(deck,from,top-1,u,from+4,top-7,u,.55,white);
        b.beam(deck,from+4,top-7,u,from+8,top-1,u,.55,white);
        if(Math.abs(x)<256) {
          b.beam(deck,from,cable(from),u,from+8,cable(from+8),u,.84,white);
          b.box(deck,from,(cable(from)+top)*.5,u,.22,cable(from)-top,.22,white);
        }
      }
      if(i%2===0) {
        b.box(deck,x,top+3.7,u,.21,7.4,.21,rail);
        b.beam(deck,x,top+7.35,u,x,top+7.85,u-2*side,.22,metal);
        b.box(deck,x,top+7.8,u-2.3*side,.38,.18,1.25,white);
      }
    }
    if (Math.abs(a)>=256 && a%48===0 && a!==-384) {
      const pier=section("pier",a,9,z,4.6,20,15);
      b.box(pier,a,.68,z,10,4,24,concrete);
      b.box(pier,a,10,z,4,17,14,concrete);
      b.box(pier,a,17.9,z,5.6,2,21,metal);
    }
  }

  for(const x of [-128,128]) {
    const base=section("pier",x,2,z,19,6,38);
    b.box(base,x,.2,z,21,4,40,concrete);
    b.box(base,x,3.1,z,17,2.4,36,white);
    for(const side of [-1,1]) {
      const leg=section("tower",x,54,z+side*11.5,6.6,100,5.6);
      b.box(leg,x,54,z+side*11.5,5.8,100,4.4,white,0,0,-side*.026);
      b.box(leg,x,54,z+side*13.65,4.05,99,1.05,metal,0,0,-side*.026);
      b.box(leg,x,104.3,z+side*10.2,6.4,.75,5,white);
      b.box(leg,x,105,z+side*10.2,1,.9,1,"#ff5b35");
      b.box(leg,x,10.7,z+side*12.6,7.1,13,6.25,white);
    }
    const cap=section("crossbar",x,95,z,5.9,8,20);
    b.box(cap,x,95,z,5.8,7,20,white);
    b.box(cap,x,98.36,z,5.91,.48,20,metal);
    for(const side of [-1,1]) {
      b.beam(cap,x,87,z+side*9,x,93,z+side*3,3.3,white);
      b.beam(base,x,12,z+side*10,x,18,z+side*4,3.5,white);
    }
    b.box(base,x,17.5,z,6,3.5,24,white);
  }
  for(const s of [-1,1]) {
    const slope = Math.atan(top/128);
    for(let i=0;i<16;i++) {
      const x=s*(388+8*i), y=top*(1-(i+.5)/16);
      const ramp=section("ramp",x,y-1,z,8,2,20);
      ramp.slope=-s*top/128;
      b.box(ramp,x,y-1,z,8.26,2,20,"#596678",0,-s*slope);
      for(const k of [-1,1]) b.box(ramp,x,y,z+k*9.5,8.26,2.4,.64,white,0,-s*slope);
      b.box(ramp,x,y+.08,z,8.26,.08,.35,"#ffbd47",0,-s*slope);
      if(i%4===1 && y>2) b.box(ramp,x,y*.5-1,z,3,y,15,metal);
    }
  }
}
