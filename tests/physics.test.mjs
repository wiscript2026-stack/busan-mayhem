import { test } from "node:test";
import assert from "node:assert/strict";
import { Vector3 } from "three";
import { Batches } from "../src/batch.js";
import { createCity } from "../src/city.js";
import { EYE, aim, breakWithin, makePlayer, restoreCity, stepPlayer, travelTo } from "../src/physics.js";
import { BRIDGE, DECK, EDGE, SEA, ground } from "../src/terrain.js";
import { rayBox } from "../src/math.js";

// Build the actual seeded city. The tests stop before the WebGL upload.
const city=createCity(new Batches(null));
const near=(a,b)=>assert.ok(Math.abs(a-b)<.005, a+" != "+b);
const idle={forward:0,right:0,up:0,jump:false,boost:false};
function advance(p,solids,frames,keys={}) {
  for(let i=0;i<frames;i++)stepPlayer(p,solids,{...idle,...keys},1/90);
}
test("land and water match the playable districts",()=>{
  assert.equal(ground(348,260),SEA);
  assert.equal(ground(348,-112),0);
  assert.equal(ground(20,BRIDGE),SEA);
  for(const b of city.buildings) {
    assert.equal(ground(b.x,b.z),0);
    near(b.levels.reduce((height,s)=>height+s.h,0),b.h);
  }
  assert.ok(city.buildings.length>300);
});
test("a parallel ray on a box face is valid and a miss stays a miss",()=>{
  const box={x:0,y:1,z:4,w:4,h:2,d:2};
  const dir=new Vector3(0,0,1);
  near(rayBox(new Vector3(2,1,0),dir,box,50),3);
  assert.equal(rayBox(new Vector3(2.01,1,0),dir,box,50),Infinity);
  assert.equal(rayBox(new Vector3(0,1,0),dir,box,2),Infinity);
});
test("the opening view targets a destructible object and hits the nearest one",()=>{
  const p=makePlayer();
  const dir=new Vector3(-Math.sin(p.yaw)*Math.cos(p.pitch),Math.sin(p.pitch),-Math.cos(p.yaw)*Math.cos(p.pitch));
  const hit=aim(city,p.pos,dir);
  assert.ok(hit.target);
  const far={x:0,y:4,z:12,w:4,h:8,d:4,alive:true};
  const front={...far,z:6};
  const start=new Vector3(0,4,0),forward=new Vector3(0,0,1);
  assert.equal(aim({targets:[far,front]},start,forward).target,front);
  front.alive=false;
  assert.equal(aim({targets:[far,front]},start,forward).target,far);
});
test("a high hit cuts off upper floors, a lower hit finishes the tower, reset restores it",()=>{
  const tower=city.buildings.find(b=>b.full>140);
  const first=new Vector3(tower.x,tower.h-1,tower.z);
  const before=tower.h;
  const damage=breakWithin(city,first,3,tower);
  assert.ok(tower.h>0 && tower.h<before);
  assert.ok(damage[0].points>0);
  const low=new Vector3(tower.x,1,tower.z);
  const more=breakWithin(city,low,3,tower);
  assert.equal(tower.alive,false);
  assert.equal(more[0].parts.length+damage[0].parts.length,tower.levels.length);
  assert.equal(breakWithin(city,low,3,tower).length,0);
  restoreCity(city);
  near(tower.h,before);
  assert.ok(tower.alive);
});
test("a walking player lands, jumps, and banks against a wall until it collapses",()=>{
  const p=makePlayer();
  p.flying=false;
  p.pos.set(0,18,-20);p.yaw=0;
  const wall={x:0,y:10,z:-30,w:12,d:6,h:20,alive:true};
  advance(p,[wall],150,{forward:1});
  near(p.pos.y,EYE);
  assert.ok(p.pos.z>-27&&p.grounded);
  advance(p,[wall],1,{jump:true});
  assert.ok(p.pos.y>EYE && !p.grounded);
  wall.alive=false;
  advance(p,[wall],100,{forward:1});
  assert.ok(p.pos.z< -33 && p.grounded);
});
test("walking on the deck, losing support, swimming and flying back up",()=>{
  const p=makePlayer();p.flying=false;
  travelTo(p,city.solids,34,BRIDGE);
  near(p.pos.y,DECK+EYE);
  breakWithin(city,p.pos,40);
  advance(p,city.solids,190);
  assert.ok(p.swimming);
  near(p.pos.y,SEA+EYE);
  p.flying=true;
  advance(p,city.solids,120,{up:1,boost:true});
  assert.ok(p.pos.y>DECK);
  restoreCity(city);
});
test("travel respects roofs and bounds, and traffic resets to its route",()=>{
  const p=makePlayer();
  const b=city.buildings[0];
  travelTo(p,city.solids,b.x,b.z);
  assert.ok(p.pos.y>b.h+EYE);
  travelTo(p,city.solids,2100,370);
  assert.ok(p.pos.x<EDGE);
  const car=city.traffic[0];
  car[car.axis]+=20;car.alive=false;
  restoreCity(city);
  assert.equal(car[car.axis],car.start);
  assert.ok(car.alive);
});
test("sea surface aiming stops at the water plane",()=>{
  const ray=aim(city,new Vector3(120,15,370),new Vector3(0,-1,0));
  near(ray.point.y,SEA);
  assert.ok(ray.surface && !ray.target);
});
test("a roof can be landed on, targeted and removed with its parent floor",()=>{
  const roof=city.roofs.find(b=>b.h>9);
  const p=makePlayer();p.flying=false;
  travelTo(p,city.colliders,roof.x,roof.z);
  near(p.pos.y,roof.y+roof.h/2+EYE);
  const hit=aim(city,p.pos,new Vector3(0,-1,0));
  assert.equal(hit.target,roof.parent);
  breakWithin(city,hit.point,3,hit.target);
  assert.equal(roof.alive,false);
  restoreCity(city);
  assert.ok(roof.alive);
});
