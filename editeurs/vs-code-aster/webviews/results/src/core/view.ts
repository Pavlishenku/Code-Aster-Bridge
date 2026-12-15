/**
 * Orthographic camera of the results viewer. Global Z is up. yaw turns about Z, pitch
 * raises the eye; yaw = pitch = 0 looks along +Y (the XZ plane, X to the right).
 */
import { dot } from './vec';
import type { Vec3 } from './vec';

export interface Camera {
  yaw: number;
  pitch: number;
  /** pixels per model unit */
  zoom: number;
  /** model point at the centre of the canvas */
  target: Vec3;
}

export interface Basis {
  right: Vec3;
  up: Vec3;
  /** line of sight, into the screen */
  depth: Vec3;
}

export function basis(cam: Pick<Camera, 'yaw' | 'pitch'>): Basis {
  const cy = Math.cos(cam.yaw);
  const sy = Math.sin(cam.yaw);
  const cp = Math.cos(cam.pitch);
  const sp = Math.sin(cam.pitch);
  const h: Vec3 = [-sy, cy, 0];
  return {
    right: [cy, sy, 0],
    up: [sp * h[0], sp * h[1], cp],
    depth: [cp * h[0], cp * h[1], -sp],
  };
}

export type ViewName = 'X' | 'Y' | 'Z' | 'ISO';

/** Standard views: X looks along -X (YZ plane), Y along +Y (XZ), Z from above (XY). */
export function standardView(name: ViewName): Pick<Camera, 'yaw' | 'pitch'> {
  switch (name) {
    case 'X':
      return { yaw: Math.PI / 2, pitch: 0 };
    case 'Y':
      return { yaw: 0, pitch: 0 };
    case 'Z':
      return { yaw: 0, pitch: Math.PI / 2 };
    default:
      return { yaw: Math.PI / 6, pitch: Math.PI / 7 };
  }
}

/** The view that shows a plane structure flat, the isometric one otherwise. */
export function preferredView(coords: ArrayLike<number>): ViewName {
  const span = [0, 1, 2].map((k) => {
    let lo = Infinity;
    let hi = -Infinity;
    for (let i = k; i < coords.length; i += 3) {
      lo = Math.min(lo, coords[i]);
      hi = Math.max(hi, coords[i]);
    }
    return hi - lo;
  });
  const size = Math.max(...span, 1e-30);
  if (span[1] <= 1e-9 * size) {
    return 'Y';
  }
  if (span[2] <= 1e-9 * size) {
    return 'Z';
  }
  if (span[0] <= 1e-9 * size) {
    return 'X';
  }
  return 'ISO';
}

export interface Projector {
  basis: Basis;
  /** screen x, y (pixels, y down) and depth of a model point */
  project(p: Vec3): [number, number, number];
}

export function projector(cam: Camera, width: number, height: number): Projector {
  const b = basis(cam);
  return {
    basis: b,
    project(p: Vec3): [number, number, number] {
      const d: Vec3 = [p[0] - cam.target[0], p[1] - cam.target[1], p[2] - cam.target[2]];
      return [
        width / 2 + cam.zoom * dot(d, b.right),
        height / 2 - cam.zoom * dot(d, b.up),
        dot(d, b.depth),
      ];
    },
  };
}

/** Camera centred on the points, zoomed so that they fill `fill` of the canvas. */
export function fitCamera(
  points: Vec3[],
  orientation: Pick<Camera, 'yaw' | 'pitch'>,
  width: number,
  height: number,
  fill = 0.85
): Camera {
  const b = basis(orientation);
  let r0 = Infinity;
  let r1 = -Infinity;
  let u0 = Infinity;
  let u1 = -Infinity;
  let d0 = Infinity;
  let d1 = -Infinity;
  for (const p of points) {
    const r = dot(p, b.right);
    const u = dot(p, b.up);
    const d = dot(p, b.depth);
    r0 = Math.min(r0, r);
    r1 = Math.max(r1, r);
    u0 = Math.min(u0, u);
    u1 = Math.max(u1, u);
    d0 = Math.min(d0, d);
    d1 = Math.max(d1, d);
  }
  if (!points.length) {
    return { ...orientation, zoom: 1, target: [0, 0, 0] };
  }
  const w = Math.max(r1 - r0, 1e-12);
  const h = Math.max(u1 - u0, 1e-12);
  const zoom = fill * Math.min(width / w, height / h);
  const rc = (r0 + r1) / 2;
  const uc = (u0 + u1) / 2;
  const dc = (d0 + d1) / 2;
  const target: Vec3 = [0, 1, 2].map(
    (k) => rc * b.right[k] + uc * b.up[k] + dc * b.depth[k]
  ) as Vec3;
  return { ...orientation, zoom, target };
}
