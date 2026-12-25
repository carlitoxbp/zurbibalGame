// Small ground mining/dig hit: chips and dust puff when the player hits the ground.
import { Bits, Lights, B, Rng, fit, clamp, ease, TAU, WHITE, mix, hex, rgb } from "../../core/index.js";
import { stone, rock, rockShape } from "./_lib.js";

export const meta = {
  name: "Dig hit",
  desc: "A pick hits the ground: a small burst of dirt and stone chips flies up, a dust puff blooms and fades, and a few pebbles bounce on the floor.",
  tags: ["impact", "hit", "dig", "mine", "ground", "dirt", "dust", "stone", "one-shot"],
  size: [96, 72],
  origin: [48, 58],
  duration: 0.7,
  loop: false,
  fps: 30,
  bg: "ground",
  options: { palette: ["#3a2a1e", "#6b4a32", "#9a6f4a", "#c89a6a", "#e6c89a"], dirt: "#8a6545", dust: "#b89a7a", stone: "#8a847e", seed: 4 },
};

export function create(o) {
  const C = fit(o.palette, 5), R = new Rng(o.seed), X = 0, Y = 0;
  const DIRT = hex(o.dirt), DUST = hex(o.dust), st = stone(o.stone);
  const lights = new Lights(), bits = new Bits({ ground: () => 0 });
  // small warm flash at impact point
  lights.add(X, Y - 2, 18, hex("#ffd8a0"), 0.45, 0.12);

  // dust puffs that pop up and drift
  const puffs = Array.from({ length: 14 }, () => {
    const a = -Math.PI / 2 + R.range(-0.9, 0.9);
    const v = R.range(18, 55);
    return {
      x: X + R.range(-4, 4), y: Y - R.range(0, 3),
      vx: Math.cos(a) * v * R.range(0.4, 1.0) + R.range(-10, 10),
      vy: Math.sin(a) * v,
      r: R.range(2.0, 4.5), life: R.range(0.25, 0.55), max: 0, t0: R.range(0.0, 0.04),
      lift: R.range(6, 14),
    };
  });
  for (const q of puffs) q.max = q.life;

  // stone/dirt chips flying up then falling
  for (let i = 0; i < 7; i++) {
    const s = R.sign();
    const a = -Math.PI / 2 + s * R.range(0.2, 1.1);
    const v = R.range(45, 95);
    bits.add({ kind: B.CHUNK, x: X + s * R.range(1, 4), y: Y - R.range(1, 4), vx: Math.cos(a) * v, vy: Math.sin(a) * v, g: 1, drag: 0.5, bounce: 0.3, life: R.range(0.45, 0.7), a: R.range(0, TAU), va: s * R.range(6, 14), s: R.chance(0.35) ? 2 : 1, pts: rockShape(R), pvy: 0 });
  }
  // tiny dirt specks
  for (let i = 0; i < 6; i++) {
    const a = -Math.PI / 2 + R.range(-1.0, 1.0);
    const v = R.range(25, 70);
    bits.add({ kind: B.DUST, x: X + R.range(-3, 3), y: Y - R.range(0, 2), vx: Math.cos(a) * v * 0.6, vy: Math.sin(a) * v, g: 0.8, drag: 1.2, bounce: 0, life: R.range(0.25, 0.45), a: 0, va: 0, s: 1, pts: [], pvy: 0, c: R.chance(0.5) ? DIRT : DUST });
  }

  let t = 0;
  return {
    update(dt) {
      t += dt;
      for (const q of puffs) {
        if (t < q.t0) continue;
        q.life -= dt;
        q.vx -= q.vx * 4.0 * dt;
        q.vy -= q.vy * 4.0 * dt + q.lift * dt;
        q.x += q.vx * dt;
        q.y += q.vy * dt;
      }
      bits.update(dt);
      lights.update(dt);
    },
    draw(p) {
      // dust puffs
      for (const q of puffs) {
        const k = q.life / q.max;
        if (t < q.t0 || k <= 0) continue;
        const r = q.r * (0.7 + (1 - k) * 0.9);
        const a = Math.pow(k, 1.1) * Math.min(1, (t - q.t0) / 0.03);
        const c = mix(DUST, DIRT, 0.25);
        p.disc(q.x, q.y, r, c, (d) => 0.45 * a * (1 - d * d * 0.8));
        p.disc(q.x - r * 0.2, q.y - r * 0.3, r * 0.55, mix(c, WHITE, 0.35), (d) => 0.35 * a * (1 - d * d));
      }
      // chips and specks
      for (const b of bits.list) {
        if (b.kind === B.CHUNK) rock(p, b, st);
        else {
          const k = clamp(b.life / 0.4);
          p.dot(b.x, b.y, b.c || DIRT, 0.8 * k);
        }
      }
      // impact flash (very brief)
      if (t < 0.05) {
        const k = 1 - t / 0.05;
        p.glow(X, Y - 2, 10, hex("#ffe0a8"), 0.35 * k);
        p.disc(X, Y - 1, 2.5, mix(WHITE, C[4], 0.4), () => 0.7 * k);
      }
      lights.draw(p);
    },
  };
}
