"use strict";

// Original track for Neon Shift. The score uses a 16-bar arrangement.
const TRACK_NAME = "Последний рейс";
const BASS_ROOTS = [33, 33, 36, 31, 33, 38, 29, 31];
const BASS_STEPS = [0, null, 0, 12, 0, null, 7, 0, null, 3, 0, null, 0, 12, 7, null];
const HOOK_STEPS = { 1: 19, 5: 15, 8: 17, 11: 12, 14: 22 };
const midiFrequency = (note) => 440 * 2 ** ((note - 69) / 12);

class NeonScore {
  constructor(audio, out) {
    this.audio = audio;
    this.bus = audio.createGain();
    this.bus.gain.value = 0;
    this.filter = audio.createBiquadFilter();
    this.filter.type = "lowpass";
    this.filter.frequency.value = 700;
    this.filter.Q.value = .8;
    this.bus.connect(this.filter);
    this.filter.connect(out);
    this.synth = audio.createGain();
    this.synth.connect(this.bus);
    this.next = 0;
    this.step = 0;
    this.stage = -1;
    this.running = false;
    this.phase = "";
    this.intensity = -1;
    this.noise = audio.createBuffer(1, Math.ceil(audio.sampleRate * .24), audio.sampleRate);
    const samples = this.noise.getChannelData(0);
    let seed = 8543;
    for (let i = 0; i < samples.length; i++) {
      seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
      samples[i] = seed / 2147483648 - 1;
    }
  }

  update(phase, stage, intensity) {
    const now = this.audio.currentTime;
    const running = ["play", "pause", "dead", "done"].includes(phase);
    if (!running) {
      if (this.running) this.bus.gain.setTargetAtTime(.0001, now, .025);
      this.running = false;
      this.phase = "";
      return;
    }
    const active = phase === "play";
    const energy = active ? Math.round(Math.max(0, Math.min(1, intensity)) * 10) / 10 : 0;
    if (this.phase !== phase || this.intensity !== energy) {
      this.phase = phase;
      this.intensity = energy;
      this.filter.frequency.setTargetAtTime(active ? 3350 + energy * 9600 : phase === "pause" ? 640 : 410, now, .11);
      this.bus.gain.setTargetAtTime(active ? .78 + energy * .17 : .26, now, .09);
    }
    if (!this.running || this.stage !== stage || this.next < now - .13) {
      if (this.stage !== stage) this.step = 0;
      this.next = now + .024;
      this.stage = stage;
      this.running = true;
    }
    const duration = 60 / [128, 132, 134, 130, 136][stage % 5] / 4;
    while (this.next < now + .105) {
      this.playStep(this.step++, this.next, duration, energy);
      this.next += duration;
    }
  }

  playStep(step, at, duration, intensity) {
    const beat = step % 16;
    const bar = Math.floor(step / 16) % 16;
    const root = BASS_ROOTS[bar % BASS_ROOTS.length];
    const peak = bar >= 8 || intensity >= .4;
    if (beat % 4 === 0 || (bar === 15 && beat === 15)) {
      this.osc("sine", 153, 43, .22, .58, at, this.bus, 0, .003);
      this.osc("triangle", 116, 49, .08, .10, at, this.bus);
      this.synth.gain.setValueAtTime(.38, at);
      this.synth.gain.exponentialRampToValueAtTime(1, at + duration * 1.65);
    }
    if (beat === 4 || beat === 12 || (bar % 4 === 3 && beat === 15)) {
      this.hiss(at + .009, .155, 1750, beat === 15 ? .065 : .20, "bandpass");
      this.osc("triangle", 172, 103, .096, .13, at, this.bus);
    }
    if (beat % 4 === 2 || (peak && beat % 2 === 1)) {
      const open = beat % 4 === 2;
      this.hiss(at + (open ? .004 : .013), open ? .12 : .031, 6200, open ? .105 : .044, "highpass");
    }

    const offset = BASS_STEPS[beat];
    if (offset !== null && (beat !== 15 || peak)) {
      const note = midiFrequency(root + offset);
      const length = duration * (beat === 0 ? 1.43 : .92);
      this.osc("sawtooth", note, note * .997, length, .22, at + .005, this.synth, peak ? 760 : 420);
      this.osc("sine", note * .5, note * .5, length, .11, at + .005, this.synth);
    }
    if (beat === 3 || beat === 10) {
      const major = [31, 36, 29].includes(root);
      for (const interval of [0, major ? 4 : 3, 7]) {
        const note = midiFrequency(root + 24 + interval);
        this.osc("triangle", note, note * .999, duration * 3.2, .040, at, this.synth, 1500, .032);
      }
    }
    if ((bar >= 4 || intensity >= .2) && Object.hasOwn(HOOK_STEPS, beat)) {
      const note = midiFrequency(root + HOOK_STEPS[beat] + (bar % 4 === 3 && beat === 14 ? 2 : 0));
      this.osc("square", note, note * 1.003, duration * 1.65, peak ? .065 : .05, at, this.synth, 1700);
      this.osc("triangle", note * 2.003, note * 2, duration * 2.4, .024, at + duration * .9, this.synth, 2800);
    }
    if (intensity >= .6 && beat % 2 === 1) {
      const interval = [12, 19, 24, 15, 19, 12, 22, 24][Math.floor(beat / 2)];
      const note = midiFrequency(root + interval + 12);
      this.osc("square", note, note * .997, duration * .82, .033 + intensity * .027, at, this.synth, 2950);
    }
    if (intensity >= .82 && beat === 14) this.hiss(at, .05, 4900, .08, "highpass");
  }

  envelope(at, duration, level, attack, out, cutoff = 0) {
    const gain = this.audio.createGain();
    gain.gain.setValueAtTime(.0001, at);
    gain.gain.exponentialRampToValueAtTime(level, at + attack);
    gain.gain.exponentialRampToValueAtTime(.0001, at + duration);
    if (!cutoff) {
      gain.connect(out);
      return [gain];
    }
    const filter = this.audio.createBiquadFilter();
    filter.type = "lowpass";
    filter.frequency.value = cutoff;
    filter.Q.value = 1.1;
    gain.connect(filter);
    filter.connect(out);
    return [gain, filter];
  }

  osc(type, hz, end, duration, level, at, out, cutoff = 0, attack = .007) {
    const oscillator = this.audio.createOscillator();
    oscillator.type = type;
    oscillator.frequency.setValueAtTime(hz, at);
    oscillator.frequency.exponentialRampToValueAtTime(end, at + duration * .63);
    const nodes = this.envelope(at, duration, level, attack, out, cutoff);
    oscillator.connect(nodes[0]);
    oscillator.start(at);
    oscillator.stop(at + duration);
    oscillator.onended = () => {
      oscillator.disconnect();
      for (const node of nodes) node.disconnect();
    };
  }

  hiss(at, duration, frequency, level, type) {
    const source = this.audio.createBufferSource();
    source.buffer = this.noise;
    const filter = this.audio.createBiquadFilter();
    filter.type = type;
    filter.frequency.value = frequency;
    filter.Q.value = .8;
    const [gain] = this.envelope(at, duration, level, .003, this.bus);
    source.connect(filter);
    filter.connect(gain);
    source.start(at);
    source.stop(at + duration);
    source.onended = () => {
      source.disconnect();
      filter.disconnect();
      gain.disconnect();
    };
  }
}
