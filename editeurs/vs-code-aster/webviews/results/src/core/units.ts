/**
 * Units of the displayed values. A MED file written by code_aster names none: the units
 * are those of the study, which the user states here.
 */

export type UnitSystem = 'none' | 'N-m' | 'kN' | 'MN-m' | 'N-mm';

export interface Unit {
  /** '' when unknown */
  label: string;
  /** displayed value = stored value x factor */
  factor: number;
}

type Dimension =
  | 'force'
  | 'moment'
  | 'forcePerLength'
  | 'momentPerLength'
  | 'stress'
  | 'length'
  | 'angle'
  | 'speed'
  | 'acceleration';

const u = (label: string, factor = 1): Unit => ({ label, factor });

const UNITS: Record<Exclude<UnitSystem, 'none'>, Record<Dimension, Unit>> = {
  'N-m': {
    force: u('N'),
    moment: u('N.m'),
    forcePerLength: u('N/m'),
    momentPerLength: u('N.m/m'),
    stress: u('Pa'),
    length: u('m'),
    angle: u('rad'),
    speed: u('m/s'),
    acceleration: u('m/s²'),
  },
  // a study in N and m, read in the units of bridge design
  kN: {
    force: u('kN', 1e-3),
    moment: u('kN.m', 1e-3),
    forcePerLength: u('kN/m', 1e-3),
    momentPerLength: u('kN.m/m', 1e-3),
    stress: u('MPa', 1e-6),
    length: u('mm', 1e3),
    angle: u('mrad', 1e3),
    speed: u('m/s'),
    acceleration: u('m/s²'),
  },
  'MN-m': {
    force: u('MN'),
    moment: u('MN.m'),
    forcePerLength: u('MN/m'),
    momentPerLength: u('MN.m/m'),
    stress: u('MPa'),
    length: u('m'),
    angle: u('rad'),
    speed: u('m/s'),
    acceleration: u('m/s²'),
  },
  'N-mm': {
    force: u('N'),
    moment: u('N.mm'),
    forcePerLength: u('N/mm'),
    momentPerLength: u('N.mm/mm'),
    stress: u('MPa'),
    length: u('mm'),
    angle: u('rad'),
    speed: u('mm/s'),
    acceleration: u('mm/s²'),
  },
};

function dimensionOf(quantity: string, component: string): Dimension | undefined {
  const translation = /^D[XYZ]$/.test(component);
  const rotation = /^DR[XYZ]$/.test(component);
  if (quantity === 'DEPL') {
    return translation ? 'length' : rotation ? 'angle' : undefined;
  }
  if (quantity === 'VITE' || quantity === 'ACCE') {
    return translation ? (quantity === 'VITE' ? 'speed' : 'acceleration') : undefined;
  }
  if (quantity === 'REAC_NODA' || quantity === 'FORC_NODA') {
    return translation ? 'force' : rotation ? 'moment' : undefined;
  }
  if (/^(EFGE|SIEF|SIGM|SIPO|STRX|SIEQ)_/.test(quantity)) {
    if (/^(N|VY|VZ)$/.test(component)) {
      // SIPO: the contribution of each force to the stress
      return quantity.startsWith('SIPO') ? 'stress' : 'force';
    }
    if (/^(MT|MFY|MFZ)$/.test(component)) {
      return quantity.startsWith('SIPO') ? 'stress' : 'moment';
    }
    if (/^(NXX|NYY|NXY|QX|QY)$/.test(component)) {
      return 'forcePerLength';
    }
    if (/^(MXX|MYY|MXY)$/.test(component)) {
      return 'momentPerLength';
    }
    if (/^(SI[XYZ]{2}|SN|SV[YZ]|SMF[YZ]|SMT|VMIS(_SG)?|TRESCA|PRIN_[123]|TRSIG)$/.test(component)) {
      return 'stress';
    }
  }
  return undefined;
}

/** Unit of a component of a code_aster field, in the system the user chose. */
export function unitOf(system: UnitSystem, quantity: string, component: string): Unit {
  const d = system === 'none' ? undefined : dimensionOf(quantity, component);
  return d && system !== 'none' ? UNITS[system][d] : { label: '', factor: 1 };
}

/** Unit of the lengths of the mesh, never converted. */
export function lengthUnit(system: UnitSystem): string {
  return system === 'none' ? '' : system === 'N-mm' ? 'mm' : 'm';
}

export function withUnit(name: string, unit: Unit): string {
  return unit.label ? `${name} (${unit.label})` : name;
}
