import * as T from "three";
import { PI, randomGenerator } from "./math.js";

export function canvasTexture(w,h,paint) {
  const canvas = document.createElement("canvas");
  canvas.width = w; canvas.height = h;
  paint(canvas.getContext("2d"), w, h);
  const tex = new T.CanvasTexture(canvas);
  tex.colorSpace = T.SRGBColorSpace;
  tex.wrapS = tex.wrapT = T.RepeatWrapping;
  tex.anisotropy = 4;
  return tex;
}

// Paint an eight-storey repeating facade. UV scale is measured in world units so
// the size of a window stays consistent on a two-storey shop and a tall tower.
function facade(type) {
  const rand = randomGenerator(type.charCodeAt(0));
  const apt = type === "apt", mirror = type === "glass", retail = type === "shop";
  const tex = canvasTexture(512,512,c => {
    c.fillStyle = apt ? "#faf6eb" : retail ? "#dfdfdd" : "#c3e0e7";
    c.fillRect(0,0,512,512);
    for (let j=0; j<8; j++) {
      const y = j*64;
      for (let i=0; i<8; i++) {
        const x = i*64;
        const inset = apt ? (i % 4 === 0 ? 12 : 4) : retail ? 6 : 2;
        const w = 64-inset*2, h = apt ? 43 : retail ? 46 : 61;
        const g = c.createLinearGradient(0,y,0,y+h);
        g.addColorStop(0,mirror ? "#80d9fb" : "#6998b3");
        g.addColorStop(1,mirror ? "#3182b1" : "#27415c");
        c.fillStyle = g;
        c.fillRect(x+inset,y+2,w,h);
        c.fillStyle = "rgba(5,33,63,"+(rand() * (mirror ? .25 : .55))+")";
        c.fillRect(x+inset,y+2,w,h);
        c.fillStyle = "#203452";
        c.fillRect(x+inset,y+2,w,3);
        if (rand() < (mirror ? .045 : .17)) {
          c.fillStyle = rand()<.37 ? "#ffe1ac" : "#c0d5d9";
          c.fillRect(x+inset+1,y+6,w-2,h-6);
        }
        c.fillStyle = mirror ? "#ccf4ff66" : "#fff9dfc0";
        c.fillRect(x+31,y+3,2,h-1);
        if (mirror) {
          c.fillStyle = "#0a4564";
          c.fillRect(x,y+49,64,11);
          c.fillStyle = "#baeaff";
          c.fillRect(x,y+60,64,3);
        } else if (apt && i%4 !== 0) {
          c.fillStyle = "#ecece5";
          c.fillRect(x,y+32,64,3);
          for (let k=0;k<8;k++) c.fillRect(x+k*8,y+33,1.5,14);
        }
      }
      c.fillStyle = mirror ? "#48738a" : "#7090a0";
      c.fillRect(0,y+62,512,2);
      if (!mirror) {
        c.fillStyle = "#213e5960";
        c.fillRect(0,y+48,512,6);
      }
    }
    c.fillStyle="#dce6e8"; c.fillRect(0,0,4,4);
  });
  const mat = new T.MeshLambertMaterial({map:tex});
  mat.onBeforeCompile = shader => {
    shader.vertexShader = "varying float elevation;\n" + shader.vertexShader.replace("#include <uv_vertex>", `
      #include <uv_vertex>
      float width = length(instanceMatrix[0].xyz);
      float depth = length(instanceMatrix[2].xyz);
      float side = mix(width, depth, step(.5, abs(normal.x)));
      float height = length(instanceMatrix[1].xyz);
      elevation = (instanceMatrix * vec4(position, 1.)).y;
      vMapUv = abs(normal.y)>.6 ? vec2(.002) : uv * vec2(
        max(1., floor(side/${mirror ? "2.25" : "3.0"} + .5)) / 8.,
        max(1., floor(height/3.25+.5)) / 8.);
    `);
    shader.fragmentShader = "varying float elevation;\n" + shader.fragmentShader.replace("#include <map_fragment>", `
      #include <map_fragment>
      diffuseColor.rgb *= mix(.65, 1.14, smoothstep(-6., 43., elevation));
      ${mirror ? `float flare = pow(max(0.,dot(normalize(vViewPosition),normalize(vec3(.39,.12,1.)))),34.);
      diffuseColor.rgb += (.05+flare*.27)*vec3(1.,.84,.57)*smoothstep(35.,95.,elevation);` : ""}
    `);
  };
  mat.customProgramCacheKey = () => type;
  return mat;
}

const shops = [
  ["광안리 횟집","#04518a"],["BUSAN COFFEE","#644028"],["해변약국","#028374"],
  ["부산돼지국밥","#d53b2c"],["파도 마트","#346998"],["오션 호텔","#20365a"],
  ["해운대 밀면","#d99328"],["수영 베이커리","#ba4932"],["바다 편의점","#5d58b5"],
  ["푸른 부동산","#096981"],["SURF SHOP","#ef7022"],["민락 수산","#194475"],
  ["↑  해운대   Haeundae","#02795e"],["↑  남천동   Namcheon","#02795e"],
  ["↑  광안리   Gwangalli","#02795e"],["↑  마린시티   Marine City","#02795e"],
  ["↑  센텀시티   Centum City","#02795e"],["광안리 해수욕장    GWANGALLI","#087db3"]
];
function storefronts() {
  const tex = canvasTexture(1024,128*shops.length,c => {
    c.font = '900 78px "Noto Sans KR Variable","Malgun Gothic",sans-serif';
    c.textAlign = "center"; c.textBaseline = "middle";
    shops.forEach(([name,color],i) => {
      const y = i*128;
      c.fillStyle = color; c.fillRect(0,y,1024,128);
      c.fillStyle = "#fffdee"; c.fillText(name,512,y+62,970);
      c.fillStyle = "#ffffffbb"; c.fillRect(0,y+117,1024,4);
    });
  });
  const mat = new T.MeshBasicMaterial({map:tex});
  mat.onBeforeCompile = shader => {
    shader.vertexShader = "attribute float signId;\n" + shader.vertexShader.replace("#include <uv_vertex>",
      "#include <uv_vertex>\nvMapUv.y = ("+(shops.length-1)+".-signId + .025 + .95*uv.y)/"+shops.length+".;");
  };
  return mat;
}

const temp = new T.Object3D(), composite = new T.Matrix4(), hidden = new T.Matrix4().makeScale(0,0,0);
const up = new T.Vector3(0,1,0);
export class Batches {
  constructor(scene) {
    this.scene = scene;
    this.data = new Map();
    this.lit = new T.MeshLambertMaterial({flatShading:true});
  }

  part(owner, type, x,y,z, w,h,d, color, yaw=0, roll=0, pitch=0, id=0) {
    if (!this.data.has(type)) this.data.set(type, {type, matrices:[], colors:[], ids:[]});
    const set = this.data.get(type);
    temp.position.set(x,y,z);
    temp.scale.set(w,h,d);
    if (yaw instanceof T.Quaternion) temp.quaternion.copy(yaw);
    else temp.rotation.set(pitch,yaw,roll,"YXZ");
    temp.updateMatrix();
    const matrix = temp.matrix.clone();
    if (owner) owner.parts.push({set, matrix, index:set.matrices.length});
    set.matrices.push(matrix);
    set.colors.push(color);
    if (type==="sign") set.ids.push(id);
  }
  box(owner,...args) { this.part(owner,"box",...args); }
  beam(owner, ax,ay,az,bx,by,bz, r,color, type="box") {
    const v = new T.Vector3(bx-ax,by-ay,bz-az);
    const length = v.length();
    const q = new T.Quaternion().setFromUnitVectors(up,v.normalize());
    this.part(owner,type,(ax+bx)*.5,(ay+by)*.5,(az+bz)*.5,r,length,r,color,q);
  }
  finish() {
    for (const set of this.data.values()) {
      const {type,matrices,colors} = set;
      let mat = this.lit, geo;
      if (type === "foliage") geo = new T.DodecahedronGeometry(.57,0);
      else if (type === "cone") geo = new T.CylinderGeometry(.065,.5,1,8);
      else if (type === "round") geo = new T.CylinderGeometry(.5,.5,1,12);
      else geo = new T.BoxGeometry();
      if (["shop","apt","glass"].includes(type)) mat = facade(type);
      if (type === "sign") {
        mat = storefronts();
        geo.setAttribute("signId", new T.InstancedBufferAttribute(new Float32Array(set.ids),1));
      }
      const mesh = set.mesh = new T.InstancedMesh(geo,mat,matrices.length);
      mesh.frustumCulled = false;
      mesh.receiveShadow = true;
      mesh.castShadow = !["paint","sign","far","paving"].includes(type);
      for (let i=0;i<matrices.length;i++) {
        mesh.setMatrixAt(i, matrices[i]);
        mesh.setColorAt(i, new T.Color(colors[i]));
      }
      this.scene.add(mesh);
      delete set.colors;
      delete set.matrices;
      delete set.ids;
    }
  }
}

// A building floor, a moving vehicle or a bridge span can have parts in several
// batches. Keep original matrices so a collapse and a complete reset are reversible.
export function place(owner, transform) {
  for (const {set,index,matrix} of owner.parts) {
    set.mesh.setMatrixAt(index, transform === false ? hidden :
      transform ? composite.multiplyMatrices(transform,matrix) : matrix);
    set.mesh.instanceMatrix.needsUpdate = true;
  }
}
export const piece = () => ({parts:[]});
export const signCount = 12;
export const HALF = PI/2;
