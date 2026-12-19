import * as T from "three";
import { piece, place, HALF, signCount } from "./batch.js";
import { PI, randomGenerator } from "./math.js";
import { ground, SEA, BRIDGE, DECK, shore } from "./terrain.js";
import { makeBridge } from "./bridge.js";

const walls = ["#f9efe3","#fcfcf6","#dfedf3","#ffe7ce","#e4ebf8","#ebe7de","#c8d7e4"];
const panes = ["#c3edff","#92c9ef","#eefcff","#89bdeb","#8eb7bd","#ded7e2"];
const paint = ["#ff6432","#faf7e8","#0082b4","#eeeeff","#34475d","#faac26","#db3249","#fffdf6"];
const asphalt="#455366", stone="#c1c9cc", curb="#e4e3d8";
const lane="#e6e8df", amber="#ffb832", steel="#424f61";

function makeBuilding(city,x,z,w,d,count,type,sail=false) {
  const {b,r,choose}=city;
  const high=type==="glass", color=choose(high?panes:walls);
  const h=count*3.2;
  const obj={kind:"building",x,y:h/2,z,w,d,h,full:h,levels:[],alive:true,
    tint:high?"#518da9":"#b6b7b8",points:Math.round(h*1.2+w+d)};
  // Rooftop equipment and the stepped crowns share the top floor's lifetime.
  function rooftop(x,y,z,w,h,d) {
    city.roofs.push({x,y,z,w,h,d,parent:obj,get alive(){return obj.h===obj.full;}});
  }
  const steps=Math.ceil(count/4);
  const trim=choose(["#faf4e9","#c9d9e5","#d7e1e5","#fffefa"]);
  const style=r(),roof=choose(["#63817f","#c1c9cb","#969d9d","#7a929a"]);
  let y=0;
  for(let i=0;i<steps;i++) {
    const pieceH = Math.min(4,count-4*i)*3.2;
    const part = {...piece(),base:y,h:pieceH};
    obj.levels.push(part);
    const shrink=sail?Math.max(0,(i/steps-.65))*1.18:0;
    const a=w*(1-shrink),u=x+w*shrink*.5;
    b.part(part,type,u,y+pieceH/2,z,a,pieceH,d,color);
    if(high) {
      const midway=y+pieceH/2;
      for(const side of [-1,1]) {
        for(const end of [-1,1]) b.box(part,u+side*(a*.5-.27),midway,z+end*(d*.5-.25),.96,pieceH,1,trim);
        if (sail || style>.55) b.box(part,u+a*.24,midway,z+side*d*.5,.51,pieceH,.48,trim);
      }
      if(sail) {
        b.part(part,type,u,midway,z,a*.68,pieceH,d+3,color);
        b.part(part,type,u,midway,z,a+3,pieceH,d*.62,color);
        for(const side of [-1,1]) {
          b.box(part,u+a*.16*side,midway,z,.63,pieceH,d+3.5,trim);
          b.box(part,u,midway,z+d*.15*side,a+3.5,pieceH,.63,trim);
        }
      }
    }
    if(!high || i%3===0 || i===steps-1)
      b.box(part,u,y+pieceH-.16,z,a+.36,.32,d+.36,trim);
    if(i===0) {
      const front=(z+600)%56<28?-1:1;
      if(type==="shop" || (type==="apt" && h<32 && style>.5)) {
        for(const side of [-1,1]) {
          b.box(part,x,1.6,z+side*(d/2+.05),w-.48,3.2,.29,"#34506a");
          b.part(part,"sign",x,3.68,z+side*(d/2+.28),w-.12,1.85,.42,"white",0,0,0,Math.floor(r()*signCount));
          b.box(part,x,2.64,z+side*(d/2+.55),w,.18,1.22,trim);
          for(let k=-w/2+1;k<w/2;k+=2.3)
            b.box(part,x+k,1.4,z+side*(d/2+.2),.14,2.8,.18,trim);
        }
      } else {
        b.box(part,x,2,z+front*d*.5,Math.min(8,w*.7),4,.65,"#274460");
        b.box(part,x,3.9,z+front*(d/2+.92),Math.min(10,w*.8),.38,2.4,trim);
      }
    }
    y+=pieceH;
    if(i===steps-1) {
      b.box(part,u,y+.06,z,a*.98,.2,d*.97,roof);
      b.box(part,u+a*.15,y+1,z-d*.12,a*.32,2,d*.36,trim);
      b.box(part,u+a*.15,y+2.1,z-d*.12,a*.33,.2,d*.375,roof);
      rooftop(u+a*.15,y+1.1,z-d*.12,a*.33,2.2,d*.375);
      if (sail) {
        const top = h*.075;
        b.part(part,type,u,y+top/2,z,a*.54,top,d*.75,color);
        rooftop(u,y+top*.5,z,a*.54,top,d*.75);
        b.box(part,u,y+top,z,a*.85,.6,d*.78,"#f6f6eb",0,.46);
        b.box(part,u+a*.27,y+top*.5,z,.54,top+.5,d*.78,trim);
        b.box(part,u+a*.27,y+top+3,z,.28,7,.28,"white");
        b.box(part,u+a*.27,y+top+6.5,z,.6,.6,.6,"#fa5532");
      } else if(r()<.65) {
        b.box(part,u-a*.26,y+.53,z+.22*d,2.3,1.02,2.4,"#c4cdd2");
        rooftop(u-a*.26,y+.55,z+.22*d,2.3,1.1,2.4);
        b.part(part,"round",u-a*.26,y+1.06,z+.22*d,1.72,.08,1.72,steel);
      }
      if(r()<.2) b.box(part,u+a*.15,y+4,z-d*.12,.14,6,.14,steel);
    }
  }
  city.buildings.push(obj);
}

function landscaping(city) {
  const {b,choose,r}=city;
  function tree(x,z,k=1) {
    const group=piece();
    b.box(group,x,1.51*k,z,.52*k,3.1*k,.52*k,"#816455");
    const color=choose(["#4b9257","#75ab52","#469568","#78b76e","#47966d"]);
    b.part(group,"foliage",x,3.9*k,z,4.1*k,3.9*k,4*k,color,r()*3);
    b.part(group,"foliage",x+.86*k,4.8*k,z-.38*k,2.7*k,2.5*k,2.9*k,"#98bd59");
    city.props.push({...group,x,y:2.7*k,z,w:2.2*k,d:2.2*k,h:5.4*k,tint:color,kind:"prop",alive:true});
  }
  function lamp(x,z,side) {
    const group=prop(x,z,1.1,7,steel);
    b.box(group,x,3.2,z,.16,6.4,.16,steel);
    b.beam(group,x,6.4,z,x,7,z+side*1.75,.17,steel);
    b.box(group,x,6.95,z+side*2,.5,.24,1.14,steel);
    b.part(group,"paint",x,6.8,z+side*2,.45,.1,.94,"#fff1ac");
  }
  function prop(x,z,w,h,tint,d=w) {
    const group={...piece(),x,y:h/2,z,w,h,d,tint,kind:"prop",alive:true};
    city.props.push(group);
    return group;
  }
  function roadSign(x,z,yaw,id,idBack) {
    const wide=yaw===0;
    const g=prop(x,z,wide?11:.5,2,"#196f63",wide?.5:11);
    g.y=6.85;
    for(const side of [-1,1]) {
      b.box(g,x+(wide?side*6:0),3.54,z+(wide?0:side*6),.22,7.08,.22,steel);
      b.part(g,"sign",x+(wide?0:side*.14),6.88,z+(wide?side*.14:0),
        10.6,1.79,.22,"white",yaw,0,0,side<0?id:idBack);
    }
    b.box(g,x,7.73,z,12,.3,.37,steel,yaw);
    b.box(g,x,6.08,z,12,.2,.37,steel,yaw);
  }

  // Tiled sidewalks, crosswalks and markings share the 64 x 56 street grid.
  const pave = (x,y,z,w,h,d,c) => b.part(null,"paving",x,y,z,w,h,d,c);
  const line = (x,y,z,w,d,c) => b.part(null,"paint",x,y,z,w,.025,d,c);
  pave(-128,-1.6,-230,896,3.08,472,asphalt);
  pave(352,-1.6,-373,64,3.08,186,asphalt);
  pave(480,-1.6,-88,192,3.08,754,asphalt);
  pave(-448,-1.6,147.5,256,3.08,283,asphalt);
  pave(256,-1.6,62,128,3.08,112,asphalt);
  for (let j=-8;j<=5;j++) for (let i=-9;i<=9;i++) {
    const x=i*64,z=j*56;
    if(i<9 && ground(x+32,z)>=0 && !(i===5 && j>-5 && j%2)) {
      if(i===5 && j>-5) {
        pave(x+32,-.53,z,64,.94,14.4,asphalt);
        for(const side of [-1,1]) {
          b.box(null,x+32,.38,z+side*6.85,64,.8,.45,curb);
          b.box(null,x+32,-1.2,z+side*3,3,1,3,stone);
        }
      }
      line(x+32,-.012,z,51,.21,amber);
      for(let k=0;k<5;k++) {
        if(j===0 || j%3===0) for(const s of [-1,1]) line(x+12+k*10,-.014,z+s*3.1,4,.14,lane);
      }
      for(let k=-4;k<=4;k++) for(const t of [8,56]) line(x+t,-.007,z+k*1.27,2.5,.67,lane);
      if(j===0 || (i%2===0 && j%2===0)) {
        lamp(x+19,z-6.9,1);lamp(x+48,z-6.9,1);
      }
    }
    if(j<5 && ground(x,z+52)>=0 && (z<0 || x<-320 || x>=384 || (x>=192 && x<320))) {
      line(x,-.009,z+28,.18,43,amber);
      for(let k=-4;k<=4;k++) for(const t of [8,48]) line(x+k*1.27,-.005,z+t,.65,2.4,lane);
    }
    if(j===5 || i===9 || ground(x+32,z+48)<0 || (j>=0 && i>=-5 && i<3)) continue;
    const cx=x+32, cz=z+28;
    pave(cx,.005,cz,52,.13,44,stone);
    const park = (i>=3 && i<=4 && j===1) || (r()<.09 && j!==-1 && j<3);
    const underBridge=(j===4 || j===3) && (i<-5 || i>=6);
    if(park) {
      pave(cx,.09,cz,49,.08,41,"#84bf66");
      pave(cx,.14,cz,5,.04,41,curb);pave(cx,.13,cz,49,.04,4,curb);
      for(let k=0;k<18;k++) tree(cx+r()*44-22,cz+r()*35-17,.7+r()*.9);
    } else if(underBridge) {
      const bz=cz+(j===3?-7:7);
      makeBuilding(city,cx,bz,38,20,4+Math.floor(r()*5),"apt");
    } else if(i>=6 && j>=0 && j<=2 && (i===6||i===7)) {
      const count=[[39,23,34],[32,49,40]][i-6][j];
      makeBuilding(city,cx,cz,28,26,count,"glass",true);
    } else if(j===-1 || r()<.42) {
      for(const side of [-1,1]) {
        const bx=cx+side*11.9;
        if(r()<.61) {
          for(const dir of [-1,1]) makeBuilding(city,bx,cz+dir*9.55,18+r()*3,14+r()*3,
            2+Math.floor(r()*6),"shop");
        } else {
          const tall=r()>.53;
          makeBuilding(city,bx,cz,18+r()*3,31,5+Math.floor(r()*(tall?14:7)),tall?"glass":"apt");
        }
      }
    } else {
      const high=r()<.32;
      const n=8+Math.floor(r()*(high?20:15));
      if(r()<.5) {
        for(const dir of [-1,1]) makeBuilding(city,cx,cz+dir*11,31+r()*11,13.4,n,"apt");
      } else makeBuilding(city,cx,cz,22+r()*16,19+r()*12,n,high?"glass":"apt");
    }
    if(!park) for(let k=0;k<3;k++) tree(x+11+20*k,z+48,.67+.44*r());
  }

  for(const x of [-268,-77,115]) roadSign(x,0,HALF,12,13);
  for(const x of [-192,0,128]) roadSign(x,-76,0,14,16);
  for(const x of [448,512]) roadSign(x,-70,0,15,16);
  // Seafront promenade, sun shades and lifeguard stands.
  pave(-64,.018,8.1,512,.16,4.2,"#e7c99e");
  for(let x=-315;x<190;x+=12) {
    tree(x,7.9,.87);
    if(x%24===-3 || x%24===21) lamp(x+5,7.5,-1);
    const z=shore(x)-8-r()*9;
    const color=choose(["#ff6649","#ffbd32","#008dbe","#f9fbff","#ff7a6c"]);
    for(let i=0;i<2;i++) {
      const a=x+i*4;
      const shade=prop(a,z,2.7,2.9,color);
      b.part(shade,"round",a,1.25,z,.12,2.5,.12,curb);
      b.part(shade,"cone",a,2.45,z,3.9,.94,3.9,i?color:"#fff4db");
      b.box(shade,a,.055,z+1.4,1.32,.08,2.37,color);
    }
  }
  for(let x=-260;x<=164;x+=80) {
    const stand=prop(x,18,3.5,4.6,"#f94c33");
    for(const s of [-1,1]) b.box(stand,x+s*1.1,1.33,18,.25,2.67,2.6,"#fff5e6");
    b.box(stand,x,2.75,18,3.65,.33,3.6,"#f94c33");
    b.box(stand,x,4.4,18,3.95,.33,3.9,"#ff623c");
    b.box(stand,x,3.5,18,3,1.51,2.9,"#366b89");
    b.part(stand,"sign",x,2.52,19.93,4.5,.73,.3,"white",0,0,0,17);
  }
}

function transport(city) {
  const {b,r,choose}=city;
  const spawn=(x,z,axis,low,high,deck=false,boat=false)=>{
    const sign=r()<.5?1:-1;
    const bus=!boat && r()<.14, color=boat?"#f9faf1":bus?"#2490de":choose(paint);
    const len=boat?10:bus?8.3:4.1;
    const y=boat?SEA:deck?DECK:0;
    if(!boat) {
      if(axis==="x") z+=sign* (deck?(r()<.5?5.7:2):2.8);
      else x-=sign*2.7;
    }
    const car={...piece(),kind:boat?"boat":"car",x,y:y+(boat?1.3:bus?1.45:.82),z,
      w:axis==="x"?len:2,h:boat?2.8:bus?3:1.7,d:axis==="x"?2:len,
      axis,low,high,speed:sign*(boat?5+r()*4:11+r()*9),deck,alive:true,tint:color,
      yaw:(axis==="z"?-HALF:0)+(sign<0?PI:0)};
    car.start=car[axis];
    const part=(x,y,z,w,h,d,col)=>b.part(car,"vehicle",x,y,z,w,h,d,col);
    if(boat) {
      car.d=3.5;
      part(0,.32,0,len,1.16,3.6,color);
      part(-1,1.41,0,5.1,1.15,2.8,"#1a4e6a");
      part(-1,2.1,0,6,.35,3,color);
      part(-1,3.2,0,.18,2.5,.18,color);
      part(-7,.045,0,5,.055,2.8,"#9ce4e7");
    } else {
      part(0,.65,0,len,1.01,1.93,color);
      part(-.25,bus?1.94:1.34,0,len*.71,bus?1.39:.67,1.8,"#1f3850");
      part(-.25,bus?2.7:1.69,0,len*.68,.15,1.81,color);
      for(const s of [-1,1]) {
        part(s*(len*.31),.37,0,.76,.68,2.1,"#172333");
        part(len/2,.68,s*.58,.07,.24,.54,"#fff5c9");
      }
      part(-len/2,.66,0,.08,.28,1.68,"#dc432a");
    }
    city.traffic.push(car);
  };
  for(let j=-7;j<=0;j++) {
    for(let k=0;k<8;k++) spawn(-545+r()*840,j*56,"x",-555,300);
  }
  for(let i=-8;i<=8;i+=2) {
    for(let k=0;k<4;k++) spawn(i*64,-421+r()*414,"z",-430,i<-5||i>=6?261:-9);
  }
  for(let i=0;i<32;i++) spawn(r()*720-360,BRIDGE,"x",-370,370,true);
  for(let i=0;i<10;i++) spawn(r()*470-250,129+i*8,"x",-294,270,false,true);
}
const matrix = new T.Matrix4();
export function moveCar(car) {
  matrix.makeRotationY(car.yaw);
  matrix.setPosition(car.x,car.kind==="boat"?SEA:car.deck?DECK:0,car.z);
  place(car,matrix);
}
export function createCity(b) {
  const r=randomGenerator(72614);
  const city={b,r,choose:arr=>arr[Math.floor(r()*arr.length)],buildings:[],props:[],traffic:[],bridge:[],roofs:[]};
  landscaping(city);
  makeBridge(city);
  transport(city);
  city.targets=[...city.buildings,...city.bridge,...city.traffic,...city.props];
  city.solids=[...city.buildings,...city.bridge];
  city.colliders=[...city.solids,...city.roofs];
  city.aimables=[...city.targets,...city.roofs];
  return city;
}
