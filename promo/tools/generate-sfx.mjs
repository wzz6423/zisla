import {mkdirSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

export const SAMPLE_RATE = 44100;
const CHANNELS = 2;

// Deterministic xorshift32 PRNG so synthesized noise bursts reproduce byte for byte.
const createRng = (seed) => {
  let state = seed >>> 0;
  return () => {
    state ^= state << 13;
    state ^= state >>> 17;
    state ^= state << 5;
    return ((state >>> 0) / 0xffffffff) * 2 - 1;
  };
};

const clampSample = (value) => Math.max(-1, Math.min(1, value));

export const encodeStereoWav = (left, right, sampleRate = SAMPLE_RATE) => {
  if (left.length !== right.length) {
    throw new Error('Stereo channels must share the same sample length');
  }
  const frameCount = left.length;
  const dataSize = frameCount * CHANNELS * 2;
  const buffer = Buffer.alloc(44 + dataSize);
  buffer.write('RIFF', 0, 'ascii');
  buffer.writeUInt32LE(36 + dataSize, 4);
  buffer.write('WAVE', 8, 'ascii');
  buffer.write('fmt ', 12, 'ascii');
  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20);
  buffer.writeUInt16LE(CHANNELS, 22);
  buffer.writeUInt32LE(sampleRate, 24);
  buffer.writeUInt32LE(sampleRate * CHANNELS * 2, 28);
  buffer.writeUInt16LE(CHANNELS * 2, 32);
  buffer.writeUInt16LE(16, 34);
  buffer.write('data', 36, 'ascii');
  buffer.writeUInt32LE(dataSize, 40);

  for (let i = 0; i < frameCount; i++) {
    const offset = 44 + i * 4;
    buffer.writeInt16LE(Math.round(clampSample(left[i]) * 32767), offset);
    buffer.writeInt16LE(Math.round(clampSample(right[i]) * 32767), offset + 2);
  }
  return buffer;
};

const renderStereo = (durationSeconds, sample) => {
  const total = Math.round(durationSeconds * SAMPLE_RATE);
  const left = new Float32Array(total);
  const right = new Float32Array(total);
  for (let i = 0; i < total; i++) {
    const [l, r] = sample(i / SAMPLE_RATE, i, total);
    left[i] = l;
    right[i] = r;
  }
  return encodeStereoWav(left, right);
};

// Filtered air sweep with subtle stereo drift for scene and chapter transitions.
const makeWhooshSoft = () => {
  const rngL = createRng(0x5a151a01);
  const rngR = createRng(0x5a151a02);
  let lpL = 0;
  let lpR = 0;
  let hpL = 0;
  let hpR = 0;
  return renderStereo(0.28, (t, i, total) => {
    const p = i / (total - 1);
    const env = Math.sin(p * Math.PI) ** 1.65;
    const cutoff = 0.03 + 0.16 * Math.sin(p * Math.PI);
    lpL += cutoff * (rngL() - lpL);
    lpR += cutoff * (rngR() - lpR);
    hpL += 0.008 * (lpL - hpL);
    hpR += 0.008 * (lpR - hpR);
    const sub = Math.sin(2 * Math.PI * (78 + 56 * p) * t) * env * 0.12;
    const panL = 0.92 + 0.08 * Math.cos(p * Math.PI);
    const panR = 0.92 - 0.08 * Math.cos(p * Math.PI);
    return [((lpL - hpL) * 0.58 * env + sub) * panL, ((lpR - hpR) * 0.58 * env + sub) * panR];
  });
};

// Warm glass-marimba upward fifth for Dynamic Island expansion.
const makeIslandOpen = () =>
  renderStereo(0.24, (t) => {
    const attack = Math.min(1, t / 0.008);
    const env1 = attack * Math.exp(-t * 16);
    const env2 = t > 0.032 ? Math.min(1, (t - 0.032) / 0.008) * Math.exp(-(t - 0.032) * 14) : 0;
    const f1 = 392 * (1 + 0.04 * Math.exp(-t * 28));
    const f2 = 587.33;
    const body = Math.sin(2 * Math.PI * f1 * t) * 0.34 * env1 + Math.sin(2 * Math.PI * f1 * 2 * t) * 0.08 * env1;
    const top = Math.sin(2 * Math.PI * f2 * t) * 0.28 * env2 + Math.sin(2 * Math.PI * f2 * 2 * t) * 0.06 * env2;
    return [body + top * 0.94, body * 0.94 + top];
  });

// Short damped tactile tap reminiscent of a macOS Force Touch click.
const makeClickCrisp = () => {
  const rng = createRng(0x5a151a03);
  return renderStereo(0.045, (t) => {
    const env = Math.exp(-t * 155);
    const body = Math.sin(2 * Math.PI * (1450 - 700 * Math.min(1, t / 0.012)) * t) * 0.44 * env;
    const tick = rng() * Math.exp(-t * 260) * 0.16;
    const signal = body + tick;
    return [signal, signal * 0.97];
  });
};

// Crisp soft shutter pair for screenshot capture.
const makeShutterSoft = () => {
  const rng = createRng(0x5a151a04);
  let filtered = 0;
  return renderStereo(0.11, (t) => {
    const burst1 = Math.exp(-t * 110);
    const burst2 = t >= 0.034 ? Math.exp(-(t - 0.034) * 125) * 0.72 : 0;
    filtered += 0.35 * (rng() - filtered);
    const noise = filtered * (burst1 + burst2) * 0.46;
    const latch = Math.sin(2 * Math.PI * 1920 * t) * burst1 * 0.12 + Math.sin(2 * Math.PI * 1280 * t) * burst2 * 0.12;
    return [noise + latch, (noise + latch) * 0.96];
  });
};

// Pure resolving fifth + ninth glass shimmer for completed actions and outro settle.
const makeChimeResolve = () =>
  renderStereo(0.48, (t) => {
    const note = (freq, onset, decay, gain) => {
      if (t < onset) return 0;
      const dt = t - onset;
      const attack = Math.min(1, dt / 0.01);
      return (Math.sin(2 * Math.PI * freq * dt) + 0.18 * Math.sin(2 * Math.PI * freq * 2 * dt)) * attack * Math.exp(-dt * decay) * gain;
    };
    const root = note(523.25, 0, 7.5, 0.24);
    const fifth = note(783.99, 0.038, 8.2, 0.2);
    const ninth = note(1174.66, 0.082, 9.5, 0.12);
    return [root + fifth * 0.92 + ninth * 1.04, root * 0.95 + fifth * 1.04 + ninth * 0.9];
  });

export const SFX_GENERATORS = {
  'whoosh-soft.wav': makeWhooshSoft,
  'island-open.wav': makeIslandOpen,
  'click-crisp.wav': makeClickCrisp,
  'shutter-soft.wav': makeShutterSoft,
  'chime-resolve.wav': makeChimeResolve,
};

export const generateAllSfx = (outputDir) => {
  mkdirSync(outputDir, {recursive: true});
  const written = [];
  for (const [filename, build] of Object.entries(SFX_GENERATORS)) {
    const target = join(outputDir, filename);
    mkdirSync(dirname(target), {recursive: true});
    writeFileSync(target, build());
    written.push(target);
  }
  return written;
};

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const targetDir = process.argv[2] ?? fileURLToPath(new URL('../public/audio/sfx', import.meta.url));
  const files = generateAllSfx(targetDir);
  console.log(`Generated ${files.length} SFX files in ${targetDir}`);
}
