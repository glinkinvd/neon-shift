"use strict";

function wakeAudio() {
  if (!soundOn || !window.AudioContext) return;
  if (!audio) {
    audio = new AudioContext();
    volume = audio.createGain();
    volume.gain.value = masterLevel * .72;
    const limiter = audio.createDynamicsCompressor();
    limiter.threshold.value = -12;
    limiter.ratio.value = 6;
    volume.connect(limiter);
    limiter.connect(audio.destination);
    soundtrack = new NeonScore(audio, volume);
    for (const [name, data] of Object.entries(SHOT_RECORDINGS)) {
      const bytes = Uint8Array.from(atob(data), (character) => character.charCodeAt(0));
      audio.decodeAudioData(bytes.buffer).then((sample) => soundSamples.set(name, sample)).catch(() => {});
    }
  }
  if (audio.state === "suspended") audio.resume().catch(() => {});
}

function playRecording(name, origin, delay = 0) {
  if (!soundOn || audio?.state !== "running") return;
  const buffer = soundSamples.get(name);
  const local = origin.id === player.id;
  const listener = player;
  if (!buffer) {
    if (!delay) sound(local ? "fire" : "enemy");
    return;
  }
  const source = audio.createBufferSource();
  source.buffer = buffer;
  source.playbackRate.value = .97 + Math.random() * .06;
  const voice = audio.createGain();
  const level = { glock: .66, mossberg: .81, p90: .43, pump: .26 }[name];
  voice.gain.value = level * (local ? 1 : .64 * (1 - Math.min(.82, dist(origin, listener) / 670)));
  const panner = audio.createStereoPanner();
  panner.pan.value = clamp((origin.x - listener.x) / 420, -.85, .85);
  source.connect(voice);
  voice.connect(panner);
  panner.connect(volume);
  source.onended = () => {
    source.disconnect();
    voice.disconnect();
    panner.disconnect();
  };
  source.start(audio.currentTime + delay);
}

function tone(frequency, end, duration, type, loudness, when = audio.currentTime) {
  const wave = audio.createOscillator();
  const shape = audio.createGain();
  wave.type = type;
  wave.frequency.setValueAtTime(frequency, when);
  wave.frequency.exponentialRampToValueAtTime(end, when + duration);
  shape.gain.setValueAtTime(.001, when);
  shape.gain.exponentialRampToValueAtTime(loudness, when + .006);
  shape.gain.exponentialRampToValueAtTime(.001, when + duration);
  wave.connect(shape);
  shape.connect(volume);
  wave.start(when);
  wave.stop(when + duration + .01);
  wave.onended = () => {
    wave.disconnect();
    shape.disconnect();
  };
}

function sound(name) {
  if (!soundOn || audio?.state !== "running") return;
  const effects = {
    fire: [315, 58, .12, "square", .17],
    enemy: [179, 87, .1, "triangle", .09],
    dash: [154, 497, .16, "sawtooth", .075],
    hit: [136, 35, .22, "square", .17],
    pickup: [457, 771, .14, "triangle", .19],
    fail: [117, 31, .48, "sawtooth", .24],
    clear: [278, 693, .43, "triangle", .2],
    start: [187, 515, .24, "triangle", .16],
    empty: [149, 91, .07, "square", .09],
    equip: [241, 97, .045, "triangle", .12],
    reload: [411, 140, .065, "triangle", .18],
    glass: [1790, 360, .14, "triangle", .19],
    breach: [118, 38, .16, "square", .2],
  };
  tone(...effects[name]);
}

function playMusic() {
  if (!soundtrack) return;
  const active = soundOn && audio.state === "running";
  const alerts = guards.filter((guard) => guard.alert && !guard.off).length;
  const intensity = Math.min(1, (matchKind === "ffa" ? .48 : .12) + alerts * .13 + shots.length * .035 + combo * .06);
  soundtrack.update(active ? mode : "muted", stage, intensity);
}

function updateSoundButton() {
  const button = byId("sound");
  button.setAttribute("aria-pressed", soundOn);
  button.setAttribute("aria-label", soundOn ? "Выключить звук" : "Включить звук");
  button.title = `Звук (M) · ${TRACK_NAME}`;
}

function toggleSound() {
  soundOn = !soundOn;
  storeSetting("neon-shift-sound", soundOn);
  updateSoundButton();
  if (soundOn) wakeAudio();
  else if (audio?.state === "running") audio.suspend().catch(() => {});
}

