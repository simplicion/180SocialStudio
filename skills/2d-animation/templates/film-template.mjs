// Film template: hand-drawn-looking 2D animation written as code.
// Node canvas + ffmpeg. No browser, no GPU, no API key.
//
// A film is a pure function frame(ctx, t).
// The same time t must give the same pixels every time.
// No counters, no state carried between frames, no unseeded random.
//
// Install:
//   npm install canvas
//   ffmpeg and ffprobe must be on PATH.
//
// Commands:
//   node film.mjs sheet 0,1,2,3,4   render a sheet of still frames
//   node film.mjs strip 2.0         render 12 frames around 2.0 seconds
//   node film.mjs verify 1.5        check one frame renders identically twice
//   node film.mjs render            render the full MP4 to out/final.mp4
//
// Replace the demo scene inside frame() with your own film.
// Keep frame(ctx, t) pure: only t, the config, and seeded random may change it.

import { createCanvas } from 'canvas';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

// ---- Config: change these for your film ----
export const WIDTH = 1920;
export const HEIGHT = 1080;
export const FPS = 30;
export const DURATION = 5; // seconds
export const OUT_DIR = 'out';
export const FINAL_MP4 = path.join(OUT_DIR, 'final.mp4');

// ---- Helpers: easing ----
export const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const lerp = (a, b, k) => a + (b - a) * k;
export const eOut = (k) => 1 - Math.pow(1 - clamp(k), 3);
export const eIn = (k) => Math.pow(clamp(k), 3);
export const eIO = (k) => {
  const x = clamp(k);
  return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
};
// ss(t, start, end): progress 0 to 1 inside a time window, clamped outside it.
export const ss = (t, start, end) => clamp((t - start) / (end - start));

// ---- Helpers: seeded random ----
// hash a string to a 32-bit integer.
export function hash(str) {
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}
// mulberry32: a small seeded random generator.
export function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
// rngFor(name): one seeded generator per element, so still parts do not jitter.
export function rngFor(name) {
  return mulberry32(hash(name));
}
// noise1(x): smooth pseudo-noise from a sine hash, for gentle wobble.
export function noise1(x) {
  return Math.sin(x * 12.9898) * 43758.5453 % 1;
}

// ---- Helpers: drawing ----
function paperGrain(ctx, rng) {
  // Light grain over the whole frame. Seeded, so it is identical every render.
  ctx.save();
  ctx.globalAlpha = 0.05;
  for (let i = 0; i < 800; i++) {
    const x = rng() * WIDTH;
    const y = rng() * HEIGHT;
    ctx.fillStyle = rng() > 0.5 ? '#000000' : '#ffffff';
    ctx.fillRect(x, y, 2, 2);
  }
  ctx.restore();
}

function hatch(ctx, x, y, w, h, step = 8) {
  ctx.save();
  ctx.beginPath();
  ctx.rect(x, y, w, h);
  ctx.clip();
  ctx.strokeStyle = 'rgba(0,0,0,0.25)';
  ctx.lineWidth = 1;
  for (let i = -h; i < w; i += step) {
    ctx.beginPath();
    ctx.moveTo(x + i, y + h);
    ctx.lineTo(x + i + h, y);
    ctx.stroke();
  }
  ctx.restore();
}

// ---- The film: REPLACE THIS SCENE with your own film ----
// Demo only: a generic character walks in, waves, and the sun moves.
// Keep the same structure: one function, only t and seeded random change it.
export function frame(ctx, t) {
  // Sky: base, then texture, then edge.
  const sky = ctx.createLinearGradient(0, 0, 0, HEIGHT);
  sky.addColorStop(0, '#7ec8f7');
  sky.addColorStop(0.7, '#ffe9a8');
  sky.addColorStop(1, '#ffb26b');
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, WIDTH, HEIGHT);

  // Sun: moves slowly across the sky.
  const sunX = lerp(WIDTH * 0.2, WIDTH * 0.8, eIO(ss(t, 0, DURATION)));
  const sunY = HEIGHT * 0.25 + Math.sin(ss(t, 0, DURATION) * Math.PI) * -40;
  ctx.fillStyle = '#ffdf6b';
  ctx.beginPath();
  ctx.arc(sunX, sunY, 70, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.7)';
  ctx.lineWidth = 4;
  ctx.stroke();

  // Ground: base, then hatch, then edge.
  ctx.fillStyle = '#7fb069';
  ctx.fillRect(0, HEIGHT * 0.75, WIDTH, HEIGHT * 0.25);
  hatch(ctx, 0, HEIGHT * 0.75, WIDTH, HEIGHT * 0.25, 14);
  ctx.fillStyle = '#5a8a4a';
  ctx.fillRect(0, HEIGHT * 0.75, WIDTH, 6);

  // Character: a generic placeholder. Replace with your rig.
  // Walks in from the left, stops in the middle, waves.
  const walk = eIO(ss(t, 0, 2));
  const cx = lerp(WIDTH * 0.15, WIDTH * 0.5, walk);
  const bob = Math.abs(Math.sin(t * 6)) * 8 * (1 - ss(t, 2, 2.5));
  const cy = HEIGHT * 0.75 - bob;
  const wave = ss(t, 2.5, DURATION) > 0 ? Math.sin(t * 8) * 0.4 : 0;

  ctx.save();
  ctx.translate(cx, cy);
  // Body
  ctx.fillStyle = '#e4572e';
  ctx.beginPath();
  ctx.ellipse(0, -70, 55, 75, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = '#7a2a12';
  ctx.lineWidth = 4;
  ctx.stroke();
  // Head
  ctx.fillStyle = '#ffd9b3';
  ctx.beginPath();
  ctx.arc(0, -190, 60, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();
  // Eyes
  ctx.fillStyle = '#222222';
  ctx.beginPath();
  ctx.arc(-20, -195, 7, 0, Math.PI * 2);
  ctx.arc(20, -195, 7, 0, Math.PI * 2);
  ctx.fill();
  // Smile
  ctx.strokeStyle = '#222222';
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.arc(0, -175, 22, 0.15 * Math.PI, 0.85 * Math.PI);
  ctx.stroke();
  // Waving arm
  ctx.save();
  ctx.translate(55, -110);
  ctx.rotate(-0.6 + wave);
  ctx.strokeStyle = '#e4572e';
  ctx.lineWidth = 16;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.lineTo(45, -55);
  ctx.stroke();
  ctx.restore();
  ctx.restore();

  // Paper grain last, so the whole frame looks drawn.
  paperGrain(ctx, rngFor('grain'));
}

// ---- Render helpers ----
function makeCanvas() {
  return createCanvas(WIDTH, HEIGHT);
}

function renderFrameAt(t) {
  const canvas = makeCanvas();
  const ctx = canvas.getContext('2d');
  frame(ctx, t);
  return canvas;
}

function ensureOut() {
  fs.mkdirSync(OUT_DIR, { recursive: true });
}

async function renderMp4() {
  ensureOut();
  const total = Math.round(DURATION * FPS);
  const ffmpeg = spawn('ffmpeg', [
    '-y',
    '-f', 'rawvideo',
    '-pix_fmt', 'rgba',
    '-s', `${WIDTH}x${HEIGHT}`,
    '-r', String(FPS),
    '-i', '-',
    '-an',
    '-c:v', 'libx264',
    '-pix_fmt', 'yuv420p',
    '-r', String(FPS),
    FINAL_MP4,
  ], { stdio: ['pipe', 'inherit', 'inherit'] });

  for (let i = 0; i < total; i++) {
    const t = i / FPS;
    const canvas = renderFrameAt(t);
    const buf = canvas.toBuffer('raw');
    if (!ffmpeg.stdin.write(buf)) {
      await new Promise((resolve) => ffmpeg.stdin.once('drain', resolve));
    }
    if (i % 30 === 0) process.stdout.write(`frame ${i}/${total}\n`);
  }
  ffmpeg.stdin.end();
  await new Promise((resolve, reject) => {
    ffmpeg.on('close', (code) => (code === 0 ? resolve() : reject(new Error(`ffmpeg exited ${code}`))));
  });
  console.log(`wrote ${FINAL_MP4}`);
}

function sheet(times) {
  ensureOut();
  const cols = Math.ceil(Math.sqrt(times.length));
  const rows = Math.ceil(times.length / cols);
  const tw = 480;
  const th = Math.round((480 * HEIGHT) / WIDTH);
  const canvas = createCanvas(cols * tw, rows * th);
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  times.forEach((t, i) => {
    const small = renderFrameAt(t);
    const x = (i % cols) * tw;
    const y = Math.floor(i / cols) * th;
    ctx.drawImage(small, x, y, tw, th);
    ctx.fillStyle = '#000000';
    ctx.font = '24px sans-serif';
    ctx.fillText(`${t.toFixed(2)}s`, x + 8, y + 30);
  });
  const out = path.join(OUT_DIR, 'sheet.png');
  fs.writeFileSync(out, canvas.toBuffer('image/png'));
  console.log(`wrote ${out}`);
}

function strip(center) {
  ensureOut();
  const n = 12;
  const tw = 320;
  const th = Math.round((320 * HEIGHT) / WIDTH);
  const canvas = createCanvas(n * tw, th);
  const ctx = canvas.getContext('2d');
  for (let i = 0; i < n; i++) {
    const t = center + (i - n / 2) / FPS;
    const small = renderFrameAt(Math.max(0, Math.min(DURATION, t)));
    ctx.drawImage(small, i * tw, 0, tw, th);
  }
  const out = path.join(OUT_DIR, 'strip.png');
  fs.writeFileSync(out, canvas.toBuffer('image/png'));
  console.log(`wrote ${out}`);
}

function verify(t) {
  const a = renderFrameAt(t).toBuffer('raw');
  const b = renderFrameAt(t).toBuffer('raw');
  // Render a different time in between, then the same time again.
  renderFrameAt(Math.min(DURATION, t + 1));
  const c = renderFrameAt(t).toBuffer('raw');
  const ok = a.equals(b) && a.equals(c);
  console.log(ok ? `verify PASS at ${t}s` : `verify FAIL at ${t}s`);
  if (!ok) process.exitCode = 1;
}

// ---- CLI ----
const [cmd, arg] = process.argv.slice(2);
if (cmd === 'render') {
  await renderMp4();
} else if (cmd === 'sheet') {
  const times = (arg || '0,1,2,3,4').split(',').map(Number);
  sheet(times);
} else if (cmd === 'strip') {
  strip(Number(arg || '2'));
} else if (cmd === 'verify') {
  verify(Number(arg || '1.5'));
} else {
  console.log('Usage: node film.mjs render | sheet 0,1,2,3,4 | strip 2.0 | verify 1.5');
}
