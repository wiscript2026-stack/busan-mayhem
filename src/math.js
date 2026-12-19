export const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
export const lerp = (a,b,t) => a+(b-a)*t;
export const PI = Math.PI;
export function randomGenerator(seed) {
  return () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed / 4294967296;
  };
}

// Ray against an axis-aligned box. Handle rays parallel to a face without dividing by zero.
export function rayBox(o, v, b, max) {
  let near = 0, far = max;
  for (const axis of ["x","y","z"]) {
    const diff = b[axis] - o[axis];
    const half = axis === "x" ? b.w/2 : axis === "z" ? b.d/2 : b.h/2;
    if (Math.abs(v[axis]) < 1e-8) {
      if (Math.abs(diff) > half) return Infinity;
    } else {
      const a = (diff - half) / v[axis], c = (diff + half) / v[axis];
      near = Math.max(near, Math.min(a,c));
      far = Math.min(far, Math.max(a,c));
      if (near > far) return Infinity;
    }
  }
  return near;
}

export function distanceToBox(p, b) {
  const x = Math.max(0, Math.abs(b.x - p.x) - b.w/2);
  const y = Math.max(0, Math.abs(b.y - p.y) - b.h/2);
  const z = Math.max(0, Math.abs(b.z - p.z) - b.d/2);
  return Math.sqrt(x*x + y*y + z*z);
}
