/**
 * Chains of bars for the unfolded diagrams: an ordered path of beams with the cumulative
 * length along it. A chain comes from a set of bars (a group, or bars picked one after the
 * other) that form a line, or from nodes joined by the shortest path along the bars.
 */
import type { Beam, Scene } from './model';

export interface ChainLink {
  beam: Beam;
  /** the bar is meshed against the direction of the chain */
  reversed: boolean;
  /** abscissa of the bar's start along the chain */
  start: number;
}

export interface Chain {
  links: ChainLink[];
  /** nodes met along the chain, links.length + 1 of them */
  nodes: number[];
  length: number;
}

function assemble(start: number, steps: { beam: Beam; reversed: boolean }[]): Chain {
  const links: ChainLink[] = [];
  const nodes = [start];
  let x = 0;
  for (const { beam, reversed } of steps) {
    links.push({ beam, reversed, start: x });
    nodes.push(reversed ? beam.n1 : beam.n2);
    x += beam.axes.length;
  }
  return { links, nodes, length: x };
}

function neighbours(beams: Beam[]): Map<number, Beam[]> {
  const out = new Map<number, Beam[]>();
  for (const b of beams) {
    for (const n of [b.n1, b.n2]) {
      out.set(n, [...(out.get(n) ?? []), b]);
    }
  }
  return out;
}

/**
 * Chain made of all the given bars, whatever their order. They must form one line: the
 * error says where they branch or how many pieces they make. The chain starts at the end
 * that lets most of its length run in the direction of the mesh, then at the end with the
 * smallest x, y, z.
 */
export function chainFromBeams(scene: Scene, beams: Beam[]): Chain {
  if (!beams.length) {
    throw new Error('no bar in the selection');
  }
  const at = neighbours(beams);
  for (const [node, list] of at) {
    if (list.length > 2) {
      throw new Error(`the bars branch at node #${node + 1}: choose the nodes of a path instead`);
    }
  }
  const walk = (start: number, first: Beam) => {
    const steps: { beam: Beam; reversed: boolean }[] = [];
    const seen = new Set<Beam>();
    let node = start;
    let beam: Beam | undefined = first;
    while (beam) {
      seen.add(beam);
      const reversed: boolean = beam.n1 !== node;
      steps.push({ beam, reversed });
      node = reversed ? beam.n1 : beam.n2;
      beam = at.get(node)!.find((b) => !seen.has(b));
    }
    return steps;
  };
  const ends = [...at].filter(([, list]) => list.length === 1).map(([node]) => node);
  // a closed line has no end: it starts at the first bar, in its direction
  const start = ends.length ? ends[0] : beams[0].n1;
  const steps = walk(start, ends.length ? at.get(start)![0] : beams[0]);
  if (steps.length < beams.length) {
    throw new Error('the bars form several separate lines: choose the nodes of a path instead');
  }
  const chain = assemble(start, steps);
  const against = chain.links.reduce((l, k) => l + (k.reversed ? k.beam.axes.length : 0), 0);
  const tie = Math.abs(2 * against - chain.length) <= 1e-9 * chain.length;
  const far = chain.nodes[chain.nodes.length - 1];
  const turn = tie
    ? compare(scene.coords[far], scene.coords[start], 1e-9 * scene.size) < 0
    : 2 * against > chain.length;
  return turn ? reverseChain(chain) : chain;
}

function compare(a: number[], b: number[], eps: number): number {
  const k = a.findIndex((v, i) => Math.abs(v - b[i]) > eps);
  return k < 0 ? 0 : a[k] - b[k];
}

export function reverseChain(chain: Chain): Chain {
  return assemble(
    chain.nodes[chain.nodes.length - 1],
    [...chain.links].reverse().map((k) => ({ beam: k.beam, reversed: !k.reversed }))
  );
}

/** Chain through the given nodes in order, by the shortest path along the bars between two. */
export function chainThroughNodes(scene: Scene, nodes: number[]): Chain {
  if (nodes.length < 2) {
    throw new Error('choose a start node and an end node');
  }
  const at = neighbours(scene.beams);
  const steps: { beam: Beam; reversed: boolean }[] = [];
  for (let i = 0; i + 1 < nodes.length; i++) {
    steps.push(...shortestPath(at, nodes[i], nodes[i + 1]));
  }
  if (!steps.length) {
    throw new Error('the start and end nodes are the same');
  }
  return assemble(nodes[0], steps);
}

function shortestPath(at: Map<number, Beam[]>, from: number, to: number) {
  const dist = new Map<number, number>([[from, 0]]);
  const via = new Map<number, Beam>();
  const done = new Set<number>();
  const heap: [number, number][] = [[0, from]];
  while (heap.length) {
    const [d, node] = pop(heap);
    if (node === to) {
      break;
    }
    if (done.has(node)) {
      continue;
    }
    done.add(node);
    for (const beam of at.get(node) ?? []) {
      const next = beam.n1 === node ? beam.n2 : beam.n1;
      const total = d + beam.axes.length;
      if (total < (dist.get(next) ?? Infinity)) {
        dist.set(next, total);
        via.set(next, beam);
        push(heap, [total, next]);
      }
    }
  }
  if (!dist.has(to)) {
    throw new Error(`no path of bars from node #${from + 1} to node #${to + 1}`);
  }
  const steps: { beam: Beam; reversed: boolean }[] = [];
  for (let node = to; node !== from;) {
    const beam = via.get(node)!;
    const reversed = beam.n1 === node;
    steps.push({ beam, reversed });
    node = reversed ? beam.n2 : beam.n1;
  }
  return steps.reverse();
}

// binary heap on the first item
function push(heap: [number, number][], item: [number, number]): void {
  heap.push(item);
  let i = heap.length - 1;
  while (i > 0) {
    const up = (i - 1) >> 1;
    if (heap[up][0] <= heap[i][0]) {
      break;
    }
    [heap[up], heap[i]] = [heap[i], heap[up]];
    i = up;
  }
}

function pop(heap: [number, number][]): [number, number] {
  const top = heap[0];
  const last = heap.pop()!;
  if (heap.length) {
    heap[0] = last;
    let i = 0;
    for (;;) {
      let low = i;
      for (const c of [2 * i + 1, 2 * i + 2]) {
        if (c < heap.length && heap[c][0] < heap[low][0]) {
          low = c;
        }
      }
      if (low === i) {
        break;
      }
      [heap[low], heap[i]] = [heap[i], heap[low]];
      i = low;
    }
  }
  return top;
}
