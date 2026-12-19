import * as T from "three";
import { canvasTexture, place } from "./batch.js";
import { clamp, PI } from "./math.js";
import { ground, SEA } from "./terrain.js";

const shape = new T.Object3D(), transform = new T.Matrix4(), offset = new T.Matrix4();
const vector = new T.Vector3(), color = new T.Color();
const rnd = () => Math.random()-.5;
const lit = new T.MeshLambertMaterial({flatShading:true});
const bright = new T.MeshBasicMaterial();
const up = new T.Vector3(0,1,0);

// Hot centers and cooler rims keep overlapping fireballs readable at a distance.
function fireMaterial() {
  const mat=new T.MeshBasicMaterial();
  mat.onBeforeCompile=shader=>{
    shader.vertexShader="varying float heat;\n"+shader.vertexShader.replace("#include <project_vertex>",`
      #include <project_vertex>
      vec3 n=normalize(mat3(modelViewMatrix)*mat3(instanceMatrix)*normal);
      heat=clamp(dot(n,normalize(-mvPosition.xyz)),0.,1.);
    `);
    shader.fragmentShader="varying float heat;\n"+shader.fragmentShader.replace("#include <color_fragment>",`
      #include <color_fragment>
      diffuseColor.rgb=mix(vec3(1.,.047,.001),diffuseColor.rgb,smoothstep(.18,.89,heat));
      diffuseColor.rgb+=vec3(.2,.24,.36)*pow(heat,4.);
    `);
  };
  return mat;
}

function pool(scene,geo,material,capacity) {
  const mesh=new T.InstancedMesh(geo,material,capacity);
  mesh.frustumCulled=false;
  mesh.count=0;
  scene.add(mesh);
  return {
    mesh,
    push(matrix,tint){
      if(mesh.count>=capacity) return;
      mesh.setMatrixAt(mesh.count,matrix);
      mesh.setColorAt(mesh.count++,color.set(tint));
    },
    sync(){
      if(mesh.count) {
        mesh.instanceMatrix.needsUpdate=true;
        mesh.instanceColor.needsUpdate=true;
      }
    }
  };
}

export class Effects {
  constructor(scene) {
    this.scene=scene;
    this.pieces=pool(scene,new T.BoxGeometry(),lit,1000);
    this.smoke=pool(scene,new T.DodecahedronGeometry(1,0),lit,560);
    this.flame=pool(scene,new T.IcosahedronGeometry(1,0),fireMaterial(),430);
    const tube=new T.CylinderGeometry(1,1,1,8);
    this.trails=pool(scene,tube,bright,440);
    this.halos=pool(scene,tube,new T.MeshBasicMaterial({
      transparent:true,opacity:.38,blending:T.AdditiveBlending,depthWrite:false
    }),120);
    this.rubble=pool(scene,new T.BoxGeometry(),lit,2500);
    const tex=canvasTexture(128,128,c=>{
      const g=c.createRadialGradient(64,64,0,64,64,64);
      g.addColorStop(0,"#fff");g.addColorStop(.28,"#ffffffa0");
      g.addColorStop(.54,"#ffffff36");g.addColorStop(1,"#ffffff00");
      c.fillStyle=g;c.fillRect(0,0,128,128);
    });
    this.glows=Array.from({length:18},()=>{
      const s=new T.Sprite(new T.SpriteMaterial({
        map:tex,blending:T.AdditiveBlending,transparent:true,depthWrite:false,fog:false
      }));
      scene.add(s);
      s.visible=false;
      return s;
    });
    this.rings=Array.from({length:10},()=>{
      const m=new T.Mesh(new T.RingGeometry(.935,1,64),new T.MeshBasicMaterial({
        transparent:true,depthWrite:false,side:T.DoubleSide,blending:T.AdditiveBlending
      }));
      scene.add(m);m.rotation.x=-PI/2;m.visible=false;return m;
    });
    this.clear();
  }
  clear() {
    this.clouds=[];this.debris=[];this.falls=[];this.fires=[];this.pulses=[];
    this.ringId=0;this.glowId=0;this.rubble.mesh.count=0;
    for(const m of [...this.rings,...this.glows]) m.visible=false;
  }

  glow(pos,size,tint,life=.42) {
    const sprite=this.glows[this.glowId++%this.glows.length];
    sprite.position.copy(pos);
    sprite.scale.setScalar(size);
    sprite.material.color.set(tint);
    sprite.material.opacity=1;
    sprite.userData={age:0,life};
    sprite.visible=true;
  }
  ring(pos,size,tint,life=.55) {
    const mesh=this.rings[this.ringId++%this.rings.length];
    mesh.position.copy(pos);
    mesh.position.y+=.36;
    mesh.material.color.set(tint);
    mesh.scale.setScalar(.1);
    mesh.material.opacity=1;
    mesh.userData={age:0,life,size};
    mesh.visible=true;
  }
  cloud(x,y,z,size,heat=true,water=false) {
    this.clouds.push({x,y,z,size,water,heat,age:heat?Math.random()*.21:0,turn:rnd()*PI,life:water?.7+Math.random()*.55:
      heat?1.3+Math.random()*1.1:.65+Math.random()*.79});
  }
  pulse(pos) {
    const at=pos.clone();
    at.y-=1.1;
    this.pulses.push({at,age:0});
    this.ring(at,54,"#55eaff",.62);
    this.ring(at,46,"#c9ffff",.76);
  }
  burst(pos,size,water=false) {
    const {x,y,z}=pos;
    this.glow(pos,size*4.4,water?"#5cdaff":"#ff7b17",.64);
    this.ring(pos,size*2,water?"#8eeeff":"#ffd24d");
    for(let i=0;i<15;i++) {
      const a=i*2.4,dist=Math.random()*.7*size;
      this.cloud(x+Math.sin(a)*dist,y+rnd()*size*.72,z+Math.cos(a)*dist,
        (.22+Math.random()*.4)*size,!water,water);
    }
    this.chips(pos,size,water?"#bffaff":"#62565a",water?14:30,true);
  }
  chips(pos,size,tint,count,spark=false) {
    for(let i=0;i<count;i++) {
      const speed=10+Math.random()*size*(spark?5.4:2.8);
      const p=pos.clone();
      p.x+=rnd()*size*.4; p.z+=rnd()*size*.4;
      const s=(.15+Math.random()*.78)*(spark?Math.min(.91,.18+size*.033):Math.min(3,size*.19));
      this.debris.push({p,v:new T.Vector3(rnd()*speed*2,Math.random()*speed,rnd()*speed*2),
        age:0,life:spark?.32+Math.random()*.6:1.25+Math.random()*1.4,
        size:s,tint:spark?(i%2?"#ffb21c":"#fff6ad"):tint,spark,spin:rnd()*10});
    }
  }

  collapse({obj,parts,base,height},point) {
    const building=obj.kind==="building";
    const pos=new T.Vector3(obj.x,building?base+height*.32:obj.y,obj.z);
    const away=pos.clone().sub(point);
    away.y=0;
    if(away.lengthSq()<.2) away.set(rnd(),0,rnd());
    away.normalize();
    this.chips(pos,Math.min(17,obj.w*.59),obj.tint,building?18:8);
    if(obj.kind==="car"||obj.kind==="boat"){
      this.burst(pos,3.8);
    }
    if(building) {
      this.fires.push({x:obj.x,y:base,z:obj.z,age:0,next:.05,life:4+Math.random()*4});
      for(let i=0;i<8;i++) {
        const x=obj.x+rnd()*obj.w*.9,z=obj.z+rnd()*obj.d*.9;
        this.cloud(x,base+1,z,3+Math.random()*4,false);
      }
      if(!obj.alive) {
        for(let i=0;i<6;i++) {
          shape.position.set(obj.x+rnd()*obj.w*.82,.34,obj.z+rnd()*obj.d*.8);
          shape.rotation.set(rnd(),rnd()*PI,rnd()*.6);
          shape.scale.set(1.4+Math.random()*4,.65+Math.random()*1.1,1+Math.random()*2.6);
          shape.updateMatrix();
          this.rubble.push(shape.matrix,i%3?"#5f6975":"#adb2b4");
        }
        this.rubble.sync();
      }
    }
    for(const part of parts) {
      const p=building?new T.Vector3(obj.x,part.base+part.h*.5,obj.z):pos;
      const fixed=!obj.axis;
      const life=building?.55+Math.sqrt(part.base-base)*.135:fixed?.65:1.38;
      this.falls.push({part,p,away,life,age:0,base,building,fullHeight:height,
        obj,speed:fixed?5+Math.random()*4:15+Math.random()*9,turn:rnd()});
    }
  }

  // One frame's moving particles and projectiles use fixed draw-call budgets.
  begin(dt,eye) {
    for(const group of [this.pieces,this.smoke,this.flame,this.trails,this.halos]) group.mesh.count=0;
    this.pulses=this.pulses.filter(p=>{
      p.age+=dt;
      const t=p.age/.64;
      if(t>=1) return false;
      const r=2+52*(1-(1-t)**2);
      const a=new T.Vector3(),b=new T.Vector3();
      for(let j=0;j<52;j++) {
        const theta=j*2*PI/52;
        const x=Math.sin(theta),z=Math.cos(theta);
        const h=(1-t)*(.6+Math.sin(j*3.27)**2*5);
        a.set(p.at.x+x*r,p.at.y,p.at.z+z*r);
        b.set(a.x+x*2,p.at.y+h,a.z+z*2);
        this.streak(a,b,(1-t)*.24,"#92faff");
        this.streak(a,b,(1-t)*.65,"#17afff",true);
      }
      return true;
    });
    this.falls=this.falls.filter(f=>{
      f.age+=dt;
      const t=f.age/f.life;
      const {obj,p,away,age,building,part}=f;
      const move=age*f.speed;
      if(t>=1) {
        place(part,false);
        if(building) {
          this.cloud(p.x+away.x*move,f.base+1,p.z+away.z*move,4+Math.random()*4,false);
        }
        return false;
      }
      const rise=obj.axis ? 18 : building ? 4 : 2;
      const fall=building ? (p.y-f.base+5)*t*t : 20*age*age;
      const turn=t*(building?.7:2.95);
      shape.position.set(p.x+away.x*move,p.y+age*rise-fall,p.z+away.z*move);
      shape.rotation.set(away.z*turn,f.turn*turn*.67,-away.x*turn);
      shape.scale.setScalar(1-clamp((t-.68)*3,0,.96));
      shape.updateMatrix();
      if(obj.axis) {
        shape.rotateY(obj.yaw);
        shape.updateMatrix();
        offset.makeTranslation(0,-(obj.h/2),0);
      } else offset.makeTranslation(-p.x,-p.y,-p.z);
      transform.multiplyMatrices(shape.matrix,offset);
      place(part,transform);
      return true;
    });
    if(this.fires.length>26) this.fires.splice(0,this.fires.length-26);
    this.fires=this.fires.filter(f=>{
      f.age+=dt;
      if(f.age>f.next) {
        f.next=f.age+.21;
        this.cloud(f.x+rnd()*7,f.y+1,f.z+rnd()*7,3.6+Math.random()*2,true);
      }
      return f.age<f.life;
    });
    if(this.clouds.length>550) this.clouds.splice(0,this.clouds.length-550);
    this.clouds=this.clouds.filter(p=>{
      p.age+=dt;
      const t=p.age/p.life;
      if(t>=1) return false;
      const burning=p.heat && t<.31;
      shape.position.set(p.x+t*t*6,p.y+p.size*(p.water?Math.sin(PI*t)*2:2.9*t),p.z+t*p.turn);
      const size=Math.min(p.size*Math.min(1,.43+t*4)*(1-t**2.1),shape.position.distanceTo(eye)*.25);
      shape.rotation.set(p.turn+t,p.turn,2*t+p.turn);
      shape.scale.set(size,size*(p.water?1.67:1.06),size);
      shape.updateMatrix();
      if(burning) this.flame.push(shape.matrix,t<.078?"#fffbd7":t<.18?"#ffdc38":t<.26?"#ff8917":"#f74b10");
      else this.smoke.push(shape.matrix,p.water?"#dbffff":!p.heat?"#b5ada2":t<.54?"#483c3e":t<.76?"#57565b":"#797477");
      return true;
    });
    if(this.debris.length>1000) this.debris.splice(0,this.debris.length-1000);
    this.debris=this.debris.filter(p=>{
      p.age+=dt;
      const t=p.age/p.life;
      if(t>=1) return false;
      p.p.addScaledVector(p.v,dt);p.v.y-=38*dt;
      const floor=ground(p.p.x,p.p.z);
      if(p.p.y<floor) {
        if(p.spark || floor===SEA) return false;
        p.p.y=floor+.12;p.v.y*=-.27;p.v.multiplyScalar(.62);
      }
      if(p.spark) {
        vector.copy(p.p).addScaledVector(p.v,-.086*(1-t));
        this.streak(p.p,vector,p.size,p.tint);
      } else {
        const s=p.size*Math.min(1,4*(1-t));
        shape.position.copy(p.p);shape.rotation.set(p.spin*p.age,3*t,p.spin);
        shape.scale.set(s,s*.62,s*1.36);shape.updateMatrix();
        this.pieces.push(shape.matrix,p.tint);
      }
      return true;
    });
    for(const pool of [this.glows,this.rings]) for(const m of pool) {
      if(!m.visible) continue;
      const d=m.userData;
      d.age+=dt;
      const t=d.age/d.life;
      if(t>=1) {m.visible=false;continue;}
      m.material.opacity=(1-t)**1.4;
      if(d.size) m.scale.setScalar(d.size*Math.sqrt(t));
    }
  }
  streak(a,b,r,tint,glow=false) {
    shape.position.lerpVectors(a,b,.5);
    shape.scale.set(r,a.distanceTo(b),r);
    shape.quaternion.setFromUnitVectors(up,vector.subVectors(b,a).normalize());
    shape.updateMatrix();(glow?this.halos:this.trails).push(shape.matrix,tint);
  }
  ball(p,size,tint) {
    shape.position.copy(p);shape.scale.setScalar(size);shape.updateMatrix();
    this.flame.push(shape.matrix,tint);
  }
  finish() {
    for(const g of [this.smoke,this.pieces,this.flame,this.trails,this.halos]) g.sync();
  }
}
