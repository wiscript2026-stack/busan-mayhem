import { clamp } from "./math.js";

// Horizontal map coordinates are shared by scenery, player collisions and the map.
export const SEA = -1.65, BRIDGE = 224, DECK = 27, EDGE = 576, NORTH = -448;
export const shore = x => 35 + .00107 * (x+64) ** 2;
export const beach = x => x >= -320 && x < 192;
export function ground(x,z) {
  if (x >= 320 && x < 384 && z > -280) {
    if (z <= 0 && Math.abs(z - Math.round(z/112)*112) < 7.2) return 0;
    return SEA;
  }
  if (beach(x) && z > 8) return clamp((shore(x)-z) * .19, SEA, 0);
  if (x >= 192 && x < 320) return z <= 118 ? 0 : SEA;
  return z <= 289 ? 0 : SEA;
}
export function district(x,z) {
  if (Math.abs(z-BRIDGE)<21 && Math.abs(x)<493) return "광안대교";
  if (x>320 && z<5) return "센텀시티";
  if (x>383 && z<290) return "마린시티";
  if (x>=192 && x<320 && z<=118) return z>54 ? "민락수변공원" : "민락동";
  if (x<-320 && z<=289) return "남천동";
  if (z>0 && z<shore(x)+8 && beach(x)) return "광안리 해수욕장";
  if (z<=0 && x<192) return "광안리";
  return "수영만";
}
