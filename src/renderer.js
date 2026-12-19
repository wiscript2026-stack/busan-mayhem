import * as T from "three";
import { Batches } from "./batch.js";
import { createCity, moveCar } from "./city.js";
import { environment } from "./scenery.js";

export function createWorld(canvas, quality) {
  const renderer = new T.WebGLRenderer({canvas,antialias:true,alpha:false,powerPreference:"high-performance"});
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=T.PCFShadowMap;
  renderer.shadowMap.autoUpdate=false;
  const camera=new T.PerspectiveCamera(68,1,.17,3150);
  camera.rotation.order="YXZ";
  const scene=new T.Scene();
  const b=new Batches(scene);
  const updateSky=environment(scene,b);
  const city=createCity(b);
  b.finish();
  for(const car of city.traffic) moveCar(car);
  let autoRatio=1;
  function resize(mode=quality, scale=autoRatio) {
    quality=mode;autoRatio=scale;
    const ratio = mode==="low" ? .67 : mode==="high" ? Math.min(1.65,devicePixelRatio) :
      Math.min(1.3,devicePixelRatio,Math.sqrt(2100000/(innerWidth*innerHeight)))*scale;
    renderer.setPixelRatio(ratio);
    renderer.setSize(innerWidth,innerHeight,false);
    camera.aspect=innerWidth/innerHeight;
    camera.updateProjectionMatrix();
    renderer.shadowMap.enabled=mode!=="low";
    renderer.shadowMap.needsUpdate=true;
  }
  resize();
  function draw(elapsed) {
    updateSky(camera,elapsed);
    renderer.render(scene,camera);
  }
  return {scene,camera,renderer,city,draw,resize};
}
