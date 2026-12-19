import * as T from "three";
import { canvasTexture } from "./batch.js";
import { clamp, randomGenerator, PI } from "./math.js";
import { SEA, shore } from "./terrain.js";

function noiseTexture() {
  const r = randomGenerator(465);
  const n = new T.DataTexture(Uint8Array.from({length:256*256}, () => r()*256),256,256,T.RedFormat);
  n.wrapS = n.wrapT = T.RepeatWrapping;
  n.magFilter = T.LinearFilter;
  n.minFilter = T.LinearMipMapLinearFilter;
  n.generateMipmaps = true;
  n.needsUpdate = true;
  return n;
}

function makeSky(scene, noise, time) {
  const sky = new T.Mesh(new T.SphereGeometry(2700,36,20),new T.ShaderMaterial({
    side:T.BackSide, depthWrite:false, fog:false,
    uniforms:{noise:{value:noise}, time},
    vertexShader:`
      varying vec3 dir;
      void main(){
        dir=position;
        gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);
      }`,
    fragmentShader:`
      varying vec3 dir;
      uniform sampler2D noise;
      uniform float time;
      float cloud(vec2 p){
        return .53*texture2D(noise,p).r+.27*texture2D(noise,p*2.35).r+
          .13*texture2D(noise,p*5.44).r+.07*texture2D(noise,p*14.1).r;
      }
      void main(){
        vec3 v=normalize(dir);
        float h=clamp(v.y,0.,1.);
        vec3 sun=normalize(vec3(.75,.56,.4));
        float s=max(dot(v,sun),0.);
        vec3 col=mix(vec3(.96,.904,.816),vec3(.161,.612,.946),smoothstep(-.027,.31,h));
        col=mix(col,vec3(.018,.24,.73),smoothstep(.12,.84,h));
        if(h>0.){
          vec2 p=(v.xz/(v.y+.055))*.006+vec2(time*.00012,.32);
          float n=cloud(p);
          float mask=smoothstep(.511,.554,n)*smoothstep(0.,.13,h);
          vec3 clouds=mix(vec3(.57,.68,.87),vec3(1.,.975,.918),smoothstep(.5,.68,n+.05*h));
          clouds+=vec3(.2,.12,.035)*(1.-smoothstep(.53,.575,n));
          col=mix(col,clouds,mask*.94);
        }
        col+=vec3(1.,.7,.27)*(.19*pow(s,7.)+.57*pow(s,67.)+1.4*pow(s,700.));
        gl_FragColor=vec4(col,1.);
      }`
  }));
  sky.renderOrder=-10;
  scene.add(sky);
  return sky;
}

function makeOcean(scene, noise, time) {
  const water = new T.MeshLambertMaterial({color:0xffffff});
  water.onBeforeCompile = shader => {
    shader.uniforms.noiseTex = {value:noise};
    shader.uniforms.clockTime = time;
    shader.vertexShader = "varying vec3 sea;\n" + shader.vertexShader.replace("#include <begin_vertex>", `
      #include <begin_vertex>
      sea = (modelMatrix * vec4(position,1.)).xyz;
    `);
    shader.fragmentShader = "varying vec3 sea;\nuniform sampler2D noiseTex;\nuniform float clockTime;\n" + shader.fragmentShader
      .replace("#include <color_fragment>", `
      #include <color_fragment>
      vec2 p = sea.xz;
      float t = clockTime;
      float dist = length(cameraPosition.xyz - sea);
      float fade = 1.-smoothstep(280.,1250.,dist);
      float beachLine = 35.+.00107*(p.x+64.)*(p.x+64.);
      float d = abs(p.x+64.) < 256. ? max(p.y-beachLine,0.) : 95.;
      vec2 uv = (p+vec2(t*1.3,t*.6)) * vec2(.0024,.0062);
      float wave = texture2D(noiseTex,uv).r*.65 + texture2D(noiseTex,uv*2.15-t*.005).r*.35;
      float tide = texture2D(noiseTex,p*.00016).r;
      vec3 base = mix(vec3(.003,.135,.285),vec3(.002,.48,.57),tide);
      base = mix(base,vec3(.032,.69,.59),.89*(1.-smoothstep(5.,65.,d)));
      vec3 viewRay = normalize(cameraPosition-sea);
      float grazing = pow(1.-max(viewRay.y,0.),5.);
      base = mix(base,vec3(.36,.71,.89),grazing*.84);
      base *= .7+.55*wave;
      float shine = max(dot(normalize(vec3(-.75,.39,-.4)),viewRay),0.);
      float tips = smoothstep(.82-.18*pow(shine,18.),.9-.14*pow(shine,18.),wave);
      float foam = (1.-smoothstep(9.,22.,d)) * smoothstep(.6,1.,.44*sin(d*1.3+t*2.+tide*7.) + wave);
      diffuseColor.rgb = base + vec3(.94,.99,1.) * (tips+foam) * fade;
      diffuseColor.rgb += vec3(1.,.8,.37)*pow(shine,35.)*(.13+2.*tips);
    `);
  };
  const ocean = new T.Mesh(new T.PlaneGeometry(3500,3500),water);
  ocean.rotation.x=-PI/2; ocean.position.y=SEA; ocean.receiveShadow=true;
  scene.add(ocean);
}

function hills(scene, batch, r) {
  const vertices=[], colors=[];
  const col = new T.Color();
  // A ring of successive ridges and valleys, lower toward the open sea.
  for (let ring=0;ring<2;ring++) {
    const slices=156, levels=15;
    const points=[];
    for (let i=0;i<slices;i++) {
      const a=i*2*PI/slices;
      const coast = clamp(1.9-2.45*Math.cos(a),0,1);
      const start = (Math.abs(Math.sin(a))>.72 ? 665 : 582)+ring*285+60*Math.sin(a*8);
      const peak = (148+44*Math.cos(7*a+ring)+29*Math.sin(17*a)+ring*118+r()*22)*coast;
      const line = [];
      for(let j=0;j<=levels;j++) {
        const rad = start + j*37 + r()*22;
        const y = peak*Math.sin(Math.pow(j/levels,.92)*PI) + r()*20-22;
        line.push([Math.sin(a)*rad,y,Math.cos(a)*rad]);
      }
      points.push(line);
    }
    for(let i=0;i<slices;i++) for(let j=0;j<levels;j++) {
      const a=points[i],b=points[(i+1)%slices];
      for(const tri of [[a[j],b[j],a[j+1]],[b[j],b[j+1],a[j+1]]]) {
        col.setHSL(.402+r()*.056,.29+r()*.18,.14+r()*.08+ring*.08);
        for(const p of tri) {vertices.push(...p);colors.push(col.r,col.g,col.b);}
      }
    }
  }
  const geo=new T.BufferGeometry();
  geo.setAttribute("position",new T.Float32BufferAttribute(vertices,3));
  geo.setAttribute("color",new T.Float32BufferAttribute(colors,3));
  geo.computeVertexNormals();
  const mountains=new T.Mesh(geo,new T.MeshLambertMaterial({flatShading:true,vertexColors:true,side:T.DoubleSide}));
  scene.add(mountains);
  for(let i=0;i<1200;i++) {
    const sign=r()>.5?1:-1;
    const x=i<600 ? r()*1420-710 : sign*(594+r()*114);
    const z=i<600 ? -465-r()*143 : r()*785-510;
    const h=9+Math.pow(r(),2)*57;
    batch.part(null,"far",x,h/2-1,z,8+r()*15,h,9+r()*12,["#abc5ce","#ececeb","#98abbd","#e8e2da"][i%4]);
  }
}

function beach(scene) {
  const vertices=[],uv=[],idx=[];
  const rand=randomGenerator(662);
  const sand=canvasTexture(256,256,c=>{
    c.fillStyle="#ffe5aa";c.fillRect(0,0,256,256);
    for(let i=0;i<4200;i++) {
      c.fillStyle=rand()>.5?"#f9bb743c":"#fff4c466";
      c.fillRect(rand()*256,rand()*256,rand()*4,1);
    }
  });
  for(let i=0;i<=128;i++) {
    const x=-320+i*4;
    for(const [j,z] of [6,shore(x),shore(x)+10].entries()) {
      vertices.push(x,j===2?-1.9:0,z);uv.push(x/9,z/9);
      const a=i*3+j;
      if(i>0 && j>0) idx.push(a-4,a-3,a-1,a-1,a-3,a);
    }
  }
  const geo=new T.BufferGeometry();
  geo.setAttribute("position",new T.Float32BufferAttribute(vertices,3));
  geo.setAttribute("uv",new T.Float32BufferAttribute(uv,2));geo.setIndex(idx);geo.computeVertexNormals();
  const sandMesh=new T.Mesh(geo,new T.MeshLambertMaterial({map:sand,side:T.DoubleSide}));
  sandMesh.receiveShadow=true;
  scene.add(sandMesh);
}

export function environment(scene, batch) {
  const rand=randomGenerator(982);
  const time={value:0}, noise=noiseTexture();
  const sky=makeSky(scene,noise,time);
  makeOcean(scene,noise,time);
  beach(scene);
  hills(scene,batch,rand);
  scene.fog=new T.FogExp2(0x98c7ef,.00104);
  scene.add(new T.HemisphereLight(0xf8faff,0x84b7f9,1.55));
  const sun=new T.DirectionalLight(0xffebc8,2.63);
  sun.position.set(520,790,600);
  sun.castShadow=true;
  Object.assign(sun.shadow.camera,{left:-740,right:740,top:730,bottom:-660,near:40,far:2100});
  sun.shadow.mapSize.set(2048,2048);
  sun.shadow.bias=-.00026;
  sun.shadow.normalBias=.31;
  sun.shadow.camera.updateProjectionMatrix();
  scene.add(sun);
  return (camera,elapsed) => {
    sky.position.copy(camera.position);
    time.value=elapsed;
  };
}

