// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Matěj "Wolf" Holyszewski
//
// Tape recordings in the format of the PMI-80 factory monitor: the signal its SAVE command
// (034Ch) sends to MG OUT on K3, as a WAV file that can be played into MG IN of a real PMI-80 and
// loaded there with the factory LOAD command (038Ch). The signal is computed here, state by
// state, from the monitor's code; it does not need the monitor in the emulator (tests check it
// against the factory SAVE and LOAD). See docs/pmi80.md (Tape) for the format.
//
// The other way round, a recording (WAV) played into MG IN of the emulated board: parseWav and
// Pmi80TapeInput, which Pmi80.playTape() reads on PC7.

import { PMI80_CLOCK_HZ } from './pmi80.js';

// The tone loop at 02F0h: OUT F8h, a delay, XRI 40h (PA6, the burst), 99 states per pass.
const TAPE_HALF = 99;
const TAPE_CELL_HALVES = 32;    // MVI D,20h at 02EEh: one start, data or stop cell
const TAPE_LEADER_HALVES = 240; // MVI D,0F0h at 0368h

// States from the last port write of one tone call to the first write of the next: the rest of
// the loop and RET (99), the code in between, then CALL 02EEh, MVI D and OUT (34).
const TAPE_GAP = {
  leaderToByte: 99 + 49 + 34,  // LDA 1FFAh, MOV C,A, CALL TOUT, MVI B,9, MVI A,0C7h
  startToData: 99 + 25 + 34,   // MOV A,C, RAR, MOV C,A, MVI A,8Fh, RAR
  dataToStop: 99 + 7 + 34,     // MVI A,47h
  stopToStart: 99 + 22 + 34,   // DCR B, JNZ, MVI A,0C7h
  // after the block number: DCR B, JNZ, RET, MVI A,10h, CALL CLEAR (457 states with its RET),
  // LHLD 1FF8h, MOV C,M, CALL TOUT, MVI B,9, MVI A,0C7h
  numberToData: 99 + 543 + 34,
  byteToByte: 99 + 78 + 34,    // DCR B, JNZ, RET, INR L, JNZ, MOV C,M, CALL TOUT, MVI B,9, MVI A,0C7h
};

export const PMI80_TAPE_RATE = 44100;
export const PMI80_TAPE_MAX_BLOCKS = 16;

// The blocks the factory SAVE would record for the range from-to: SAVE always goes on to the end
// of the 256-byte page (it stops when L wraps to 00h), so a range is split at page boundaries and
// its last page is recorded whole. Block numbers go up from `number`.
export function pmi80TapeBlocks(from, to, number = 0) {
  const blocks = [];
  for (let addr = from; addr <= to; addr = (addr | 0xff) + 1) {
    blocks.push({ addr, number: (number + blocks.length) & 0xff, length: 0x100 - (addr & 0xff) });
  }
  return blocks;
}

// The signal of one SAVE as level changes { times, levels, end } in CPU states from the first
// edge of the leader. Level -1 or +1: the burst is on (PA7 = 1, MG OUT = NAND of PA6 and PA7
// follows PA6); 0: no burst (PA7 = 0, MG OUT stays high), which a tape recorder plays back as
// silence. TOUT (02D4h) sends a byte as nine cells, bits 0-7 and a ninth 0 that the reader uses to
// find the next byte; a cell is a start part with the burst, a data part with the burst for 1 and
// without it for 0, and a stop part without it.
export function pmi80TapeSignal(number, bytes) {
  const times = [], levels = [];
  let t = 0, last = 0;
  const put = (time, level) => {
    if (levels.length && levels[levels.length - 1] === level) return;
    times.push(time); levels.push(level);
  };
  // one call of the tone loop; the first write has PA6 = 1, so MG OUT starts low
  const tone = (burst, halves) => {
    for (let k = 0; k < halves; k++) put(t + k * TAPE_HALF, burst ? (k & 1 ? 1 : -1) : 0);
    last = t + (halves - 1) * TAPE_HALF;
  };
  const sendByte = value => {
    for (let cell = 0; cell < 9; cell++) {
      if (cell) t = last + TAPE_GAP.stopToStart;
      tone(true, TAPE_CELL_HALVES);
      t = last + TAPE_GAP.startToData;
      tone(cell < 8 && (value >> cell) & 1, TAPE_CELL_HALVES);
      t = last + TAPE_GAP.dataToStop;
      tone(false, TAPE_CELL_HALVES);
    }
  };
  tone(true, TAPE_LEADER_HALVES);
  t = last + TAPE_GAP.leaderToByte;
  sendByte(number & 0xff);
  bytes.forEach((v, i) => {
    t = last + (i ? TAPE_GAP.byteToByte : TAPE_GAP.numberToData);
    sendByte(v);
  });
  return { times, levels, end: last + TAPE_HALF };
}

// A signal from pmi80TapeSignal as samples: the mean level over each sample (box filter).
function tapeSamples(signal, out, at, clockHz, sampleRate, amplitude) {
  const len = clockHz / sampleRate;
  const { times, levels, end } = signal;
  const n = Math.ceil(end / len);
  let i = 0;
  for (let s = 0; s < n; s++) {
    const a = s * len, b = a + len;
    let level = i ? levels[i - 1] : 0, from = a, acc = 0;
    while (i < times.length && times[i] < b) {
      if (times[i] > from) acc += level * (times[i] - from);
      from = Math.max(from, times[i]);
      level = levels[i++];
    }
    acc += level * (b - from);
    out[at + s] = amplitude * acc / len;
  }
  return n;
}

// A whole recording: `leadIn` seconds of silence, the blocks [{ number, bytes }] with `gap`
// seconds of silence between them (time to type the next LOAD on the real machine), and `tail`
// seconds of silence. Returns { wav: Uint8Array (16-bit mono PCM), seconds }.
export function pmi80TapeWav(blocks, { clockHz = PMI80_CLOCK_HZ, sampleRate = PMI80_TAPE_RATE,
  leadIn = 2, gap = 20, tail = 1, amplitude = 0.9 } = {}) {
  const signals = blocks.map(b => pmi80TapeSignal(b.number, b.bytes));
  const sec = s => Math.round(s * sampleRate);
  const total = sec(leadIn) + sec(tail) + sec(gap) * (blocks.length - 1)
    + signals.reduce((n, s) => n + Math.ceil(s.end / (clockHz / sampleRate)), 0);
  const pcm = new Float32Array(total);
  let at = sec(leadIn);
  signals.forEach((s, i) => {
    if (i) at += sec(gap);
    at += tapeSamples(s, pcm, at, clockHz, sampleRate, amplitude);
  });
  return { wav: wavFile(pcm, sampleRate), seconds: total / sampleRate };
}

// A WAV file as mono samples from -1 to 1: { samples: Float32Array, sampleRate }. Reads PCM with
// 8, 16, 24 or 32 bits, 32 or 64-bit float, also as WAVE_FORMAT_EXTENSIBLE; channels are mixed.
export function parseWav(bytes) {
  const v = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const tag = at => String.fromCharCode(...bytes.subarray(at, at + 4));
  if (bytes.length < 12 || tag(0) !== 'RIFF' || tag(8) !== 'WAVE') throw new Error('not a WAV file');
  let fmt = null, data = null;
  for (let at = 12; at + 8 <= bytes.length;) {
    const id = tag(at), size = v.getUint32(at + 4, true), body = at + 8;
    if (id === 'fmt ' && size >= 16) {
      let format = v.getUint16(body, true);
      if (format === 0xfffe && size >= 26) format = v.getUint16(body + 24, true); // the sub-format GUID
      fmt = { format, channels: v.getUint16(body + 2, true), rate: v.getUint32(body + 4, true),
        align: v.getUint16(body + 12, true), bits: v.getUint16(body + 14, true) };
    } else if (id === 'data') {
      data = { at: body, size: Math.min(size, bytes.length - body) }; // a streamed file may give no size
      break;
    }
    at = body + size + (size & 1);
  }
  if (!fmt || !data) throw new Error('the WAV file has no audio data');
  const { format, channels, rate, bits } = fmt;
  const width = bits / 8;
  const read = format === 1 && bits === 8 ? at => (v.getUint8(at) - 128) / 128
    : format === 1 && bits === 16 ? at => v.getInt16(at, true) / 32768
    : format === 1 && bits === 24 ? at => ((v.getUint8(at + 2) << 24 | v.getUint16(at, true) << 8) >> 8) / 8388608
    : format === 1 && bits === 32 ? at => v.getInt32(at, true) / 2147483648
    : format === 3 && bits === 32 ? at => v.getFloat32(at, true)
    : format === 3 && bits === 64 ? at => v.getFloat64(at, true)
    : null;
  if (!read || !channels || !rate) throw new Error(`unsupported WAV format (${format}, ${bits} bits)`);
  const frame = Math.max(fmt.align, channels * width);
  const n = Math.floor(data.size / frame);
  const samples = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    let sum = 0;
    for (let c = 0; c < channels; c++) sum += read(data.at + i * frame + c * width);
    samples[i] = sum / channels;
  }
  return { samples, sampleRate: rate };
}

// MG IN: transistors T2 and T3 with RC networks and a diode turn the tone bursts from a tape
// recorder into a logic level on PC7 (DOC: J. Vlach, chapter 2.3; the schematic). Their values
// are not modelled; this is a detector with the same purpose (ASSUMED): it blocks DC (the input is
// AC coupled), rectifies, keeps the peak with a 0.3 ms decay, so the level holds between half
// periods of the burst, and compares it with thresholds relative to the recording's own level
// (40 % to switch on, 25 % to switch off), so any volume works. PC7 reads 1 while the burst is on,
// as the factory LOAD expects (docs/pmi80.md). The result is kept as the samples where the level
// changes; level(states) answers for a time in CPU states from the start of the playback.
export class Pmi80TapeInput {
  constructor(samples, sampleRate, clockHz = PMI80_CLOCK_HZ) {
    this.sampleRate = sampleRate;
    this.statesPerSample = clockHz / sampleRate;
    this.length = samples.length;
    this.seconds = samples.length / sampleRate;
    const hp = Math.exp(-2 * Math.PI * 1000 / sampleRate); // high-pass at 1 kHz: DC, hum and steps
    const decay = Math.exp(-1 / (0.3e-3 * sampleRate));   // peak hold, 0.3 ms
    const env = new Float32Array(samples.length);
    let prev = 0, y = 0, e = 0;
    for (let i = 0; i < samples.length; i++) {
      y = samples[i] - prev + hp * y;
      prev = samples[i];
      e = Math.max(Math.abs(y), e * decay);
      env[i] = e;
    }
    const ref = loudLevel(env);
    const on = 0.4 * ref, off = 0.25 * ref;
    const edges = [];
    let level = 0;
    if (ref > 1e-4) {
      for (let i = 0; i < env.length; i++) {
        if (level ? env[i] < off : env[i] > on) { level ^= 1; edges.push(i); }
      }
    }
    this.edges = Uint32Array.from(edges);
    this.cursor = 0;
  }

  // PC7 (1 while the burst is on) at `states` CPU states from the start; 0 before and after.
  level(states) {
    const s = Math.floor(states / this.statesPerSample);
    const edges = this.edges;
    let i = this.cursor; // playback goes forward, so the last position is almost always right
    if (i > 0 && edges[i - 1] > s) i = 0;
    while (i < edges.length && edges[i] <= s) i++;
    this.cursor = i;
    return s >= 0 && s < this.length ? i & 1 : 0;
  }

  ended(states) {
    return states >= this.length * this.statesPerSample;
  }
}

// The blocks in a recording, read without a monitor: [{ number, bytes, errors, at }] in the order
// they come (`at`: seconds from the start of the recording). A block starts with the leader, a
// burst longer than 12 ms (21.4 ms recorded), and ends with a silence longer than 10 ms (inside a
// block the longest is 5.7 ms). Every cell starts with a burst; the silence after it tells the
// bit, as in the factory LOAD (a 1 is a long burst and a short silence): shorter than half the
// block's typical cell length is a 1, so the tape's speed does not matter. Nine cells make a byte,
// bits 0-7 and a 0; the first byte is the block number. `errors` counts bytes whose ninth bit was
// not 0 and an incomplete last byte.
export function pmi80TapeDecode(tape) {
  const ms = 1000 / tape.sampleRate;
  const bursts = [];
  for (let i = 0; i < tape.edges.length; i += 2) {
    bursts.push([tape.edges[i] * ms, (i + 1 < tape.edges.length ? tape.edges[i + 1] : tape.length) * ms]);
  }
  const blocks = [];
  for (let i = 0; i < bursts.length;) {
    if (bursts[i][1] - bursts[i][0] < 12) { i++; continue; }
    let j = i + 1;
    while (j < bursts.length && bursts[j][0] - bursts[j - 1][1] < 10) j++;
    const cells = bursts.slice(i, j);
    const periods = cells.slice(1, -1).map((b, k) => cells[k + 2][0] - b[0]).sort((a, b) => a - b);
    const half = (periods.length ? periods[periods.length >> 1] : 8.95) / 2;
    const bits = cells.map((b, k) => (k + 1 < cells.length && cells[k + 1][0] - b[1] < half ? 1 : 0));
    const values = [];
    let errors = bits.length % 9 ? 1 : 0;
    for (let k = 0; k + 9 <= bits.length; k += 9) {
      let v = 0;
      for (let b = 0; b < 8; b++) v |= bits[k + b] << b;
      if (bits[k + 8]) errors++;
      values.push(v);
    }
    if (values.length) blocks.push({ number: values[0], bytes: Uint8Array.from(values.slice(1)), errors, at: cells[0][0] / 1000 });
    i = j;
  }
  return blocks;
}

// The level of the bursts: the envelope's 99.5th percentile, so that a click does not set it,
// from at most about 200 000 values.
function loudLevel(env) {
  const step = Math.max(1, Math.floor(env.length / 200000));
  const pick = new Float32Array(Math.ceil(env.length / step));
  for (let i = 0, j = 0; i < env.length; i += step) pick[j++] = env[i];
  pick.sort();
  return pick.length ? pick[Math.min(pick.length - 1, Math.floor(pick.length * 0.995))] : 0;
}

// RIFF WAVE, PCM, 16 bits, one channel.
export function wavFile(samples, sampleRate) {
  const data = samples.length * 2;
  const buf = new ArrayBuffer(44 + data);
  const v = new DataView(buf);
  const ascii = (at, s) => [...s].forEach((c, i) => v.setUint8(at + i, c.charCodeAt(0)));
  ascii(0, 'RIFF'); v.setUint32(4, 36 + data, true); ascii(8, 'WAVE');
  ascii(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
  v.setUint32(24, sampleRate, true); v.setUint32(28, sampleRate * 2, true);
  v.setUint16(32, 2, true); v.setUint16(34, 16, true);
  ascii(36, 'data'); v.setUint32(40, data, true);
  for (let i = 0; i < samples.length; i++) {
    v.setInt16(44 + i * 2, Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), true);
  }
  return new Uint8Array(buf);
}
