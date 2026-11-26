// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Matěj "Wolf" Holyszewski
//
// Tape recordings in the factory monitor's format, checked against its own SAVE and LOAD.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { Pmi80, PMI80_CLOCK_HZ } from '../src/board/pmi80.js';
import { parseWav, Pmi80TapeInput, pmi80TapeBlocks, pmi80TapeDecode, pmi80TapeSignal, pmi80TapeWav, wavFile } from '../src/board/pmi80-tape.js';

const ROM = fs.readFileSync(new URL('../roms/pmi80/pmi80_monitor.bin', import.meta.url));
const ms = t => Math.round(t * PMI80_CLOCK_HZ / 1000);
const DATA = [0x00, 0xff, 0x55, 0xaa, 0x01, 0x80, 0x36, 0x07, 0xc3, 0x00, 0x1c, 0x76, 0x3e, 0x8a, 0xd3, 0xfb];

function tap(pmi, key) {
  pmi.pressKey(key);
  pmi.run(ms(60));
  pmi.releaseKey(key);
  pmi.run(ms(60));
}

// From the greeting: the command (S or L), the address, =, the block number, =.
function command(pmi, cmd, addr, number) {
  pmi.run(ms(50));
  for (const k of ['=', cmd, ...addr, '=', ...number, '=']) tap(pmi, k);
}

// Steps until the monitor reaches `pc` (0386h: SAVE or LOAD has finished and shows MG STOP).
function runTo(pmi, pc, limit) {
  const end = pmi.cycles + limit;
  while (pmi.cpu.pc !== pc && pmi.cycles < end) pmi.cpu.step();
  return pmi.cpu.pc === pc;
}

// Edges of MG OUT (high unless the burst is on and PA6 is high) from pmi80TapeSignal.
function mgOutEdges(signal) {
  const edges = [];
  let mg = 1;
  signal.times.forEach((t, i) => {
    const v = signal.levels[i] === -1 ? 0 : 1;
    if (v !== mg) { edges.push(t); mg = v; }
  });
  return edges;
}

test('SAVE records from the address to the end of its page; a range is split into numbered blocks', () => {
  assert.deepEqual(pmi80TapeBlocks(0x1c00, 0x1c3f, 5), [{ addr: 0x1c00, number: 5, length: 256 }]);
  assert.deepEqual(pmi80TapeBlocks(0x1cf0, 0x1e00, 0xff), [
    { addr: 0x1cf0, number: 0xff, length: 16 },
    { addr: 0x1d00, number: 0x00, length: 256 },
    { addr: 0x1e00, number: 0x01, length: 256 },
  ]);
  assert.equal(pmi80TapeBlocks(0x1c00, 0x1fff).length, 4);
});

test('the signal has the same edges, state for state, as the factory SAVE', () => {
  const pmi = new Pmi80({ rom: ROM });
  DATA.forEach((v, i) => pmi.write(0x1cf0 + i, v));
  command(pmi, 'S', '1CF0', '07');
  pmi.takeAudio();
  tap(pmi, '='); // any key starts the recording
  assert.ok(runTo(pmi, 0x0386, ms(5000)), 'SAVE did not finish');
  const got = pmi.takeAudio().edges;
  const want = mgOutEdges(pmi80TapeSignal(0x07, DATA));
  assert.equal(got.length, want.length);
  assert.deepEqual(got.map(t => t - got[0]), want);
});

test('the factory LOAD reads the signal back', () => {
  const signal = pmi80TapeSignal(0x07, DATA);
  const pmi = new Pmi80({ rom: ROM });
  command(pmi, 'L', '1CF0', '07');
  // MG IN as the LOAD code reads it: PC7 is 1 while the burst is on, 0 in silence
  const start = pmi.cycles + ms(300);
  const burst = t => {
    let lo = 0, hi = signal.times.length;
    while (lo < hi) { const mid = (lo + hi) >> 1; if (signal.times[mid] <= t) lo = mid + 1; else hi = mid; }
    return lo > 0 && t < signal.end && signal.levels[lo - 1] !== 0;
  };
  const keyboard = pmi.portCInput.bind(pmi);
  pmi.portCInput = () => (keyboard() & 0x7f) | (burst(pmi.cycles - start) ? 0x80 : 0);
  tap(pmi, '=');
  assert.ok(runTo(pmi, 0x0386, ms(5000)), 'LOAD did not finish');
  assert.deepEqual([...pmi.ram.subarray(0xf0, 0x100)], DATA);
});

test('a byte takes about 78 ms and the leader about 21 ms, as the manual says', () => {
  const one = pmi80TapeSignal(0, [0]).end, two = pmi80TapeSignal(0, [0, 0]).end;
  const byteMs = (two - one) / PMI80_CLOCK_HZ * 1000;
  assert.ok(Math.abs(byteMs - 78.3) < 0.1, `${byteMs} ms`);
  const leaderMs = 240 * 99 / PMI80_CLOCK_HZ * 1000;
  assert.ok(Math.abs(leaderMs - 21.4) < 0.1, `${leaderMs} ms`);
});

test('the WAV file: header, length, silence between blocks, full level in the burst', () => {
  const header = wavFile(new Float32Array([0, 1, -1]), 8000);
  const v = new DataView(header.buffer);
  assert.equal(new TextDecoder().decode(header.subarray(0, 4)), 'RIFF');
  assert.equal(v.getUint32(4, true), header.length - 8);
  assert.equal(v.getUint32(24, true), 8000);
  assert.equal(v.getUint16(34, true), 16);
  assert.equal(v.getUint32(40, true), 6);
  assert.deepEqual([v.getInt16(44, true), v.getInt16(46, true), v.getInt16(48, true)], [0, 32767, -32767]);

  const blocks = [{ number: 0, bytes: [1, 2] }, { number: 1, bytes: [3] }];
  const { wav, seconds } = pmi80TapeWav(blocks, { leadIn: 1, gap: 2, tail: 1 });
  const pcm = new Int16Array(wav.buffer.slice(44));
  assert.equal(pcm.length, Math.round(seconds * 44100));
  const signalSeconds = blocks.reduce((s, b) => s + pmi80TapeSignal(b.number, b.bytes).end / PMI80_CLOCK_HZ, 0);
  assert.ok(Math.abs(seconds - (4 + signalSeconds)) < 0.001);
  assert.ok(pcm.subarray(0, 44100).every(x => x === 0), 'lead-in is silent');
  const leader = pcm.subarray(44100, 44100 + 800);
  assert.ok(Math.max(...leader) > 0.8 * 32767 && Math.min(...leader) < -0.8 * 32767);
  const firstEnd = 44100 + Math.ceil(pmi80TapeSignal(0, [1, 2]).end / (PMI80_CLOCK_HZ / 44100));
  assert.ok(pcm.subarray(firstEnd, firstEnd + 2 * 44100).every(x => x === 0), 'gap is silent');
});

// A WAV with any sample format, for the reader: frames of `channels` values from -1 to 1.
function encodeWav(frames, rate, { channels = 1, bits = 16, float = false } = {}) {
  const width = bits / 8, data = frames.length * channels * width;
  const v = new DataView(new ArrayBuffer(44 + data));
  const ascii = (at, s) => [...s].forEach((c, i) => v.setUint8(at + i, c.charCodeAt(0)));
  ascii(0, 'RIFF'); v.setUint32(4, 36 + data, true); ascii(8, 'WAVE');
  ascii(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, float ? 3 : 1, true); v.setUint16(22, channels, true);
  v.setUint32(24, rate, true); v.setUint32(28, rate * channels * width, true);
  v.setUint16(32, channels * width, true); v.setUint16(34, bits, true);
  ascii(36, 'data'); v.setUint32(40, data, true);
  let at = 44;
  for (const f of frames) for (let c = 0; c < channels; c++) {
    const x = Math.max(-1, Math.min(1, Array.isArray(f) ? f[c] : f));
    if (float) v.setFloat32(at, x, true);
    else if (bits === 8) v.setUint8(at, Math.round(x * 127) + 128);
    else if (bits === 24) { const n = Math.round(x * 8388607); v.setUint16(at, n & 0xffff, true); v.setInt8(at + 2, n >> 16); }
    else v.setInt16(at, Math.round(x * 32767), true);
    at += width;
  }
  return new Uint8Array(v.buffer);
}

test('parseWav reads 8, 16 and 24-bit PCM and float, and mixes channels', () => {
  const back = parseWav(wavFile(new Float32Array([0, 0.5, -0.5]), 8000));
  assert.equal(back.sampleRate, 8000);
  assert.deepEqual([...back.samples].map(x => Math.round(x * 100) / 100), [0, 0.5, -0.5]);
  for (const opts of [{ bits: 8 }, { bits: 24 }, { bits: 32, float: true }]) {
    const r = parseWav(encodeWav([0.5, -0.25], 22050, opts));
    assert.equal(r.sampleRate, 22050);
    assert.ok(Math.abs(r.samples[0] - 0.5) < 0.01 && Math.abs(r.samples[1] + 0.25) < 0.01, JSON.stringify(opts));
  }
  const stereo = parseWav(encodeWav([[1, 0], [-0.5, -0.5]], 44100, { channels: 2 }));
  assert.ok(Math.abs(stereo.samples[0] - 0.5) < 0.01 && Math.abs(stereo.samples[1] + 0.5) < 0.01);
  assert.throws(() => parseWav(new Uint8Array(40)), /not a WAV/);
});

// Loads `blocks` [{ addr, number, bytes }] one after another with the factory LOAD: for each,
// L address = number = and any key, then wait for MG STOP. The recording starts playing after
// the first key, as a user would load the WAV once the left digit shows t.
function loadFromTape(pmi, blocks, tape) {
  for (const b of blocks) {
    command(pmi, 'L', b.addr.toString(16).toUpperCase(), b.number.toString(16).padStart(2, '0'));
    tap(pmi, '=');
    if (!pmi.tape) pmi.playTape(tape);
    assert.ok(runTo(pmi, 0x0386, ms(40000)), `LOAD of block ${b.number} did not finish`);
  }
}

const twoBlocks = () => {
  const bytes = Uint8Array.from({ length: 256 }, (_, i) => (i * 37 + 11) & 0xff);
  return [{ addr: 0x1cf0, number: 0x07, bytes: DATA }, { addr: 0x1d00, number: 0x08, bytes }];
};

test('the factory LOAD reads an exported WAV played into MG IN, block after block', () => {
  const blocks = twoBlocks();
  const { wav } = pmi80TapeWav(blocks, { leadIn: 1, gap: 4, tail: 0.5 });
  const { samples, sampleRate } = parseWav(wav);
  const pmi = new Pmi80({ rom: ROM });
  assert.equal(pmi.portCInput() & 0x80, 0x80, 'no recording: PC7 idle high');
  loadFromTape(pmi, blocks, new Pmi80TapeInput(samples, sampleRate));
  assert.deepEqual([...pmi.ram.subarray(0xf0, 0x100)], DATA);
  assert.deepEqual([...pmi.ram.subarray(0x100, 0x200)], [...blocks[1].bytes]);
});

test('a poor recording loads too: quiet, inverted, with DC, hum, noise, dull treble, 8 bits at 22 kHz', () => {
  const blocks = twoBlocks().slice(0, 1);
  const rate = 22050;
  const { wav } = pmi80TapeWav(blocks, { sampleRate: rate, leadIn: 1, tail: 0.5 });
  const clean = parseWav(wav).samples;
  let seed = 1, lp = 0;
  const noise = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff - 0.5; };
  const frames = [...clean].map((x, i) => {
    lp += 0.45 * (x - lp);                       // a tape recorder's limited treble
    return -0.08 * lp + 0.1 + 0.01 * Math.sin(2 * Math.PI * 50 * i / rate) + 0.008 * noise();
  });
  const { samples, sampleRate } = parseWav(encodeWav(frames, rate, { bits: 8 }));
  const pmi = new Pmi80({ rom: ROM });
  loadFromTape(pmi, blocks, new Pmi80TapeInput(samples, sampleRate));
  assert.deepEqual([...pmi.ram.subarray(0xf0, 0x100)], DATA);
});

test('the tape input: silence reads 0, the burst 1, nothing before the start or after the end', () => {
  const rate = 44100, n = rate / 10;
  const s = new Float32Array(n);
  for (let i = n / 4 | 0; i < n / 2; i++) s[i] = Math.floor(i * 5600 * 2 / rate) & 1 ? 0.5 : -0.5;
  const tape = new Pmi80TapeInput(s, rate);
  const at = sec => tape.level(sec * PMI80_CLOCK_HZ);
  assert.equal(at(0.01), 0);
  assert.equal(at(0.035), 1);
  assert.equal(at(0.045), 1);
  assert.equal(at(0.07), 0);
  assert.equal(at(-1), 0);
  assert.equal(at(1), 0);
  assert.equal(new Pmi80TapeInput(new Float32Array(1000), rate).edges.length, 0, 'silence has no edges');
});

test('pmi80TapeDecode reads the blocks of an exported WAV without a monitor', () => {
  const blocks = twoBlocks();
  const { samples, sampleRate } = parseWav(pmi80TapeWav(blocks, { leadIn: 1, gap: 3 }).wav);
  const got = pmi80TapeDecode(new Pmi80TapeInput(samples, sampleRate));
  assert.equal(got.length, 2);
  got.forEach((b, i) => {
    assert.equal(b.number, blocks[i].number);
    assert.deepEqual([...b.bytes], [...blocks[i].bytes]);
    assert.equal(b.errors, 0);
  });
  assert.ok(Math.abs(got[0].at - 1) < 0.01);
});

test('pmi80TapeDecode reads a recording of the factory SAVE, also 4 % slower, as from a worn tape', () => {
  const pmi = new Pmi80({ rom: ROM });
  DATA.forEach((v, i) => pmi.write(0x1cf0 + i, v));
  command(pmi, 'S', '1CF0', '3C');
  pmi.takeAudio();
  tap(pmi, '=');
  assert.ok(runTo(pmi, 0x0386, ms(5000)), 'SAVE did not finish');
  const { edges } = pmi.takeAudio();
  const t0 = edges[0] - ms(500), end = edges[edges.length - 1] + ms(500);
  for (const speed of [1, 0.96]) {
    const rate = 44100, n = Math.ceil((end - t0) / PMI80_CLOCK_HZ / speed * rate);
    const pcm = new Float32Array(n);
    let k = 0, mg = 1; // MG OUT is high when idle, low while PA6 and PA7 are both high
    for (let i = 0; i < n; i++) {
      const at = t0 + i / rate * speed * PMI80_CLOCK_HZ;
      while (k < edges.length && edges[k] <= at) { mg ^= 1; k++; }
      pcm[i] = mg ? 0.3 : -0.3;
    }
    const got = pmi80TapeDecode(new Pmi80TapeInput(pcm, rate));
    assert.equal(got.length, 1, `speed ${speed}`);
    assert.equal(got[0].number, 0x3c);
    assert.deepEqual([...got[0].bytes], DATA);
    assert.equal(got[0].errors, 0);
  }
});

test('pmi80TapeDecode: a poor copy decodes, silence gives nothing', () => {
  const blocks = twoBlocks().slice(0, 1);
  const { samples, sampleRate } = parseWav(pmi80TapeWav(blocks, { sampleRate: 22050, leadIn: 0.5, tail: 0.5 }).wav);
  let lp = 0;
  const poor = samples.map((x, i) => { lp += 0.45 * (x - lp); return -0.05 * lp + 0.2 + 0.01 * Math.sin(i / 70); });
  const got = pmi80TapeDecode(new Pmi80TapeInput(poor, sampleRate));
  assert.deepEqual([...got[0].bytes], DATA);
  assert.deepEqual(pmi80TapeDecode(new Pmi80TapeInput(new Float32Array(44100), 44100)), []);
});
