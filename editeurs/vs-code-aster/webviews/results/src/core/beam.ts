/**
 * Beam kinematics and diagrams for the results viewer, under code_aster's conventions.
 *
 * Local axes (AFFE_CARA_ELEM, U4.42.01): x runs from the first node to the second; with
 * no ORIENTATION, the section is not rotated (ANGL_VRIL = 0), so y is horizontal,
 * y = Z ^ x normalised, and for a vertical element y = global Y; z = x ^ y. When the
 * study writes the actual axes (IMPR_CONCEPT, REPERE_LOCAL = 'ELNO'), those are used.
 *
 * Generalised forces of POU_D_* elements: sigma = N/A + MFY z/Iy - MFZ y/Iz, so the
 * fibre z > 0 is in tension where MFY > 0 and the fibre y > 0 where MFZ < 0. A moment
 * diagram is drawn on the tension side (the French practice): MFY along +z, MFZ along -y.
 */
import { cross, dot, norm, scale, sub, unit } from './vec';
import type { Vec3 } from './vec';

export interface Axes {
  x: Vec3;
  y: Vec3;
  z: Vec3;
  length: number;
}

/** Default local axes of a beam from its end nodes (no ORIENTATION). */
export function defaultAxes(p1: Vec3, p2: Vec3): Axes {
  const d = sub(p2, p1);
  const length = norm(d);
  const x = unit(d);
  const horizontal = Math.hypot(x[0], x[1]);
  const y: Vec3 = horizontal > 1e-9 ? unit([-x[1], x[0], 0]) : [0, 1, 0];
  return { x, y, z: cross(x, y), length };
}

/** Axes from the y vector written by code_aster, x from the nodes. */
export function axesFromY(p1: Vec3, p2: Vec3, y: Vec3): Axes {
  const d = sub(p2, p1);
  const x = unit(d);
  // remove any component along x left by rounding, then complete the triad
  const yy = unit(sub(y, scale(x, dot(y, x))));
  return { x, y: yy, z: cross(x, yy), length: norm(d) };
}

/** Cubic Hermite shape functions on s in [0, 1] (value, slope times length). */
function hermite(s: number): [number, number, number, number] {
  const s2 = s * s;
  const s3 = s2 * s;
  return [1 - 3 * s2 + 2 * s3, s - 2 * s2 + s3, 3 * s2 - 2 * s3, -s2 + s3];
}

/**
 * Displacement of the point at s (0..1) of a beam, in global axes, from the end
 * translations u1, u2 and rotations r1, r2 (global). Axial displacement and twist are
 * linear; the transverse ones are cubic, the exact shape of a beam loaded at its ends.
 * Without rotations (bars, cables) the interpolation is linear.
 */
export function beamDisplacement(
  axes: Axes,
  u1: Vec3,
  u2: Vec3,
  r1: Vec3 | null,
  r2: Vec3 | null,
  s: number
): Vec3 {
  const { x, y, z, length: L } = axes;
  const lin = (a: number, b: number) => a + (b - a) * s;
  const ux = lin(dot(u1, x), dot(u2, x));
  let uy = lin(dot(u1, y), dot(u2, y));
  let uz = lin(dot(u1, z), dot(u2, z));
  if (r1 && r2) {
    const [h1, h2, h3, h4] = hermite(s);
    // dv/dx = theta_z, dw/dx = -theta_y (right-handed local axes)
    uy = h1 * dot(u1, y) + h2 * L * dot(r1, z) + h3 * dot(u2, y) + h4 * L * dot(r2, z);
    uz = h1 * dot(u1, z) - h2 * L * dot(r1, y) + h3 * dot(u2, z) - h4 * L * dot(r2, y);
  }
  return [
    ux * x[0] + uy * y[0] + uz * z[0],
    ux * x[1] + uy * y[1] + uz * z[1],
    ux * x[2] + uy * y[2] + uz * z[2],
  ];
}

/**
 * Direction in which a positive value of a beam component is drawn. Moments on the
 * tension side, shear forces along their axis; any other component (N, MT, stresses)
 * across the beam, on the local axis that shows best in the current view.
 */
export function diagramDirection(component: string, axes: Axes, viewDepth: Vec3): Vec3 {
  switch (component) {
    case 'MFY':
    case 'VZ':
      return axes.z;
    case 'MFZ':
      return scale(axes.y, -1);
    case 'VY':
      return axes.y;
    default: {
      // the axis least aligned with the line of sight
      const ay = Math.abs(dot(axes.y, viewDepth));
      const az = Math.abs(dot(axes.z, viewDepth));
      return az <= ay ? axes.z : axes.y;
    }
  }
}

/**
 * Abscissa (0..1) along a beam of the points of an element value. ELNO: the nodes, the
 * ends then the middle node of an SE3. ELGA: code_aster's beams (te0144: POU_D_E,
 * POU_D_T) store the generalised forces at the ends (2 points) or at the ends and the
 * middle (3 points), although the MED file names the Gauss family of the element. The
 * multifibre beams store theirs at the Gauss points: give then the coordinates (-1..1) of
 * the points in `gauss`.
 */
export function pointAbscissae(
  perCell: number,
  support: 'ELNO' | 'ELGA',
  gauss?: number[]
): number[] {
  if (gauss) {
    return gauss.map((g) => (1 + g) / 2);
  }
  if (perCell === 1) {
    return [0.5];
  }
  if (perCell === 3) {
    return support === 'ELNO' ? [0, 1, 0.5] : [0, 0.5, 1];
  }
  return Array.from({ length: perCell }, (_, k) => k / (perCell - 1));
}
