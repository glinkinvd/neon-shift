"use strict";

// Bakes Neon Shift assets from the original canvas drawing code:
//   - static level layer (floor + walls + baked lights) for the 3D floor quad
//   - per-prop sprite PNGs (exact collision-footprint art)
//   - character walk-cycle atlas (courier + guard roles, per weapon, 12 phases)
//   - door/glass fixture states, exit pad, ground weapons, supply pickup
//   - the synth soundtrack rendered through OfflineAudioContext
//   - CC0 weapon recordings decoded from base64
// Everything is POSTed to the helper server which writes tools/extract/out/.

const LEVEL = window.LEVEL_DATA;
const W = LEVEL.size[0];
const H = LEVEL.size[1];
const PPU_NAME = (s) => s;

window.LIME = "#c9ff36";
window.CYAN = "#74e9ff";
window.PINK = "#ff629f";
window.clamp = (n, low, high) => Math.min(high, Math.max(low, n));
window.walls = LEVEL.walls;

function canvas(w, h) {
  const c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  return c;
}

function toBlob(c) {
  return new Promise((resolve) => c.toBlob(resolve, "image/png"));
}

async function save(name, blob) {
  const res = await fetch("/save?name=" + encodeURIComponent(name), { method: "POST", body: blob });
  if (!res.ok) throw new Error("save failed: " + name);
}

async function saveCanvas(name, c) {
  await save(name, await toBlob(c));
}

function variantOf(x, y) {
  return (Math.floor(x / 23) + Math.floor(y / 17)) % 3;
}

// ---------------------------------------------------------------- custom props

// The test range is an outdoor yard; these kinds don't exist in the campaign
// art, so they are painted here in the same rect style.
function paintFountain(g, w, h) {
  const cx = w / 2;
  const cy = h / 2;
  const r = Math.min(w, h) / 2;
  g.fillStyle = "#3d4452";
  g.beginPath();
  g.ellipse(cx, cy, r, r, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#4a5262";
  g.beginPath();
  g.ellipse(cx, cy, r - 3, r - 3, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#57c1f3";
  g.beginPath();
  g.ellipse(cx, cy, r - 7, r - 7, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#8fd9ff";
  g.beginPath();
  g.ellipse(cx - r * .18, cy - r * .18, r * .38, r * .3, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#5a6070";
  g.fillRect(cx - 5, cy - 5, 10, 10);
  g.fillStyle = "#6e7688";
  g.fillRect(cx - 3, cy - 3, 6, 6);
}

function paintBench(g, w, h) {
  g.fillStyle = "#3a3128";
  g.fillRect(0, 0, w, h);
  g.fillStyle = "#8a6d4e";
  g.fillRect(1, 2, w - 2, h - 6);
  g.fillStyle = "#a9855f";
  g.fillRect(2, 3, w - 4, 2);
  for (let px = 4; px < w - 5; px += 9) g.fillRect(px, 5, 2, h - 9);
  g.fillStyle = "#241d18";
  g.fillRect(3, h - 3, 4, 3);
  g.fillRect(w - 7, h - 3, 4, 3);
}

function paintTree(g, w, h) {
  const cx = w / 2;
  const cy = h / 2;
  g.fillStyle = "#241d18";
  g.beginPath();
  g.ellipse(cx, cy + 3, w * .3, h * .3, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#1d3a26";
  g.beginPath();
  g.ellipse(cx, cy - 2, w * .52, h * .52, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#275033";
  g.beginPath();
  g.ellipse(cx - 3, cy - 5, w * .4, h * .4, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#3a6b44";
  g.beginPath();
  g.ellipse(cx - 5, cy - 7, w * .24, h * .24, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#10131b88";
  g.beginPath();
  g.ellipse(cx + 5, cy + 6, w * .3, h * .18, 0, 0, Math.PI * 2);
  g.fill();
}

function paintLamp(g, w, h) {
  const cx = w / 2;
  const cy = h / 2;
  g.fillStyle = "#10131b65";
  g.beginPath();
  g.ellipse(cx, cy + 2, 7, 4, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#2a2e3a";
  g.beginPath();
  g.ellipse(cx, cy, 5, 5, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#3a4150";
  g.beginPath();
  g.ellipse(cx, cy, 3, 3, 0, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = "#ffd584";
  g.fillRect(cx - 1, cy - 1, 2, 2);
}

const CUSTOM = { fountain: paintFountain, bench: paintBench, tree: paintTree, lamp: paintLamp };

function orient(g, w, h, face, draw) {
  g.save();
  if (face === "e") {
    g.translate(0, h);
    g.rotate(-Math.PI / 2);
  } else if (face === "w") {
    g.translate(w, 0);
    g.rotate(Math.PI / 2);
  } else if (face === "n") {
    g.translate(w, h);
    g.rotate(Math.PI);
  }
  if (face === "e" || face === "w") draw(g, h, w);
  else draw(g, w, h);
  g.restore();
}

function drawCustomProp(g, prop, ox, oy) {
  const [kind, x, y, w, h, face = "s"] = prop;
  const rect = (gg, color, px, py, pw, ph) => {
    if (pw <= 0 || ph <= 0) return;
    gg.fillStyle = color;
    gg.fillRect(Math.round(px), Math.round(py), Math.max(1, Math.round(pw)), Math.max(1, Math.round(ph)));
  };
  g.save();
  g.translate(ox, oy);
  rect(g, "#10131b65", 3, 4, w + 2, h + 2);
  rect(g, "#11151dcc", 2, 2, w + 1, h + 1);
  rect(g, "#141922", 0, 0, w, h);
  g.save();
  g.beginPath();
  g.rect(1, 1, w - 2, h - 2);
  g.clip();
  orient(g, w, h, face, (gg, W2, H2) => CUSTOM[kind](gg, W2, H2, variantOf(x, y)));
  g.restore();
  g.strokeStyle = "#141923";
  g.lineWidth = 1;
  g.strokeRect(.5, .5, w - 1, h - 1);
  g.restore();
}

function drawLevelProp(g, prop) {
  if (CUSTOM[prop[0]]) drawCustomProp(g, prop, prop[1], prop[2]);
  else PropSprites.draw(g, prop);
}

// ---------------------------------------------------------------- level layer

function paintLayer(g, withProps) {
  const backdrop = g.createLinearGradient(0, 0, W, H);
  backdrop.addColorStop(0, "#2a1331");
  backdrop.addColorStop(.52, "#1b142b");
  backdrop.addColorStop(1, "#38152e");
  box(g, backdrop, 0, 0, W, H);
  for (let x = 8; x < W; x += 32) line(g, "#8f538214", x, 0, x, H);
  for (let y = 8; y < H; y += 32) line(g, "#8f538214", 0, y, W, y);
  box(g, "#0e0a1add", 35, 29, W - 70, H - 57);
  floorTiles(g, 20, 20, W - 40, H - 40, "#262b36", "concrete");
  for (const [x, y, w, h, color, pattern] of LEVEL.floor) {
    floorTiles(g, x, y, w, h, color, pattern ?? "tile");
    line(g, "#9d9ba914", x + 5, y + 5, x + w - 5, y + 5);
    line(g, "#9d9ba914", x + 5, y + h - 6, x + w - 5, y + h - 6);
  }
  for (const [x, y, color] of LEVEL.lights) {
    glow(g, x, y, 88, color + "46");
    glow(g, x, y, 37, color + "42");
  }
  for (let i = 0; i < 6500; i++) {
    const x = (i * 127 + i * i * 19) % W;
    const y = (i * 151 + ((i * 37) % 593) * 17) % H;
    box(g, i % 2 ? "#e7e1d80b" : "#09050f10", x, y, 1 + (i % 2), 1);
  }
  for (const wall of LEVEL.walls) drawWall(g, wall);
  for (const light of LEVEL.lights) wallLight(g, light);
  if (withProps) for (const prop of LEVEL.props) drawLevelProp(g, prop);
  for (let x = 63; x < W - 5; x += 45) {
    box(g, "#a3478266", x, 29, 24, 1);
    box(g, "#a3478266", x + 11, H - 30, 24, 1);
  }
}

// ---------------------------------------------------------------- characters

const CELL = 64;
const PHASES = 12;
const CHARS = [
  ["courier", "courier", "glock"],
  ["courier", "courier", "mossberg"],
  ["courier", "courier", "p90"],
  ["patrol", "patrol", null],
  ["shooter", "shooter", "glock"],
  ["breacher", "breacher", "mossberg"],
  ["gunner", "gunner", "p90"],
];

function charManifest() {
  const frames = {};
  const cols = 16;
  const rows = Math.ceil((CHARS.length * (PHASES + 1)) / cols);
  const sheet = canvas(cols * CELL, rows * CELL);
  const g = sheet.getContext("2d");
  let index = 0;
  for (const [type, skin, weapon] of CHARS) {
    const tag = type === "courier" ? "courier" : "guard_" + type;
    for (let phase = 0; phase < PHASES; phase++) {
      const name = `${tag}:${weapon ?? "none"}:p${phase}`;
      const x = (index % cols) * CELL;
      const y = Math.floor(index / cols) * CELL;
      g.save();
      g.translate(x + CELL / 2, y + CELL / 2);
      drawCharacter(g, {
        x: 0, y: 0, angle: 0, type, skin, weapon,
        steps: phase / PHASES * Math.PI * 2,
        stepUntil: 1.2, recoil: 0, slash: 0, reloadTime: 0,
      }, 1.0, false);
      g.restore();
      frames[name] = [x, y, CELL, CELL];
      index++;
    }
    const name = `${tag}:fallen`;
    const x = (index % cols) * CELL;
    const y = Math.floor(index / cols) * CELL;
    g.save();
    g.translate(x + CELL / 2, y + CELL / 2);
    drawCharacter(g, {
      x: 0, y: 0, angle: 0, type, skin, weapon: null,
      fellAt: .85, index: 0,
    }, 1.0, false);
    g.restore();
    frames[name] = [x, y, CELL, CELL];
    index++;
  }
  return { sheet, frames, cell: CELL };
}

// ---------------------------------------------------------------- fixtures

function fixtureCanvas(item, broken) {
  const [x, y, w, h] = item.rect;
  const c = canvas(w + 20, h + 20);
  const g = c.getContext("2d");
  g.save();
  g.translate(10, 10);
  drawLevelFixtures(g, [{ kind: item.kind, rect: [0, 0, w, h], broken }]);
  g.restore();
  return { canvas: c, center: [w / 2 + 10, h / 2 + 10] };
}

// ---------------------------------------------------------------- items

function itemCanvas(w, h, draw) {
  const c = canvas(w, h);
  const g = c.getContext("2d");
  draw(g, w / 2, h / 2);
  return c;
}

function exitCanvas(open) {
  const c = canvas(150, 120);
  const g = c.getContext("2d");
  window.ctx = g;
  window.exit = { x: 75, y: 60 };
  window.remaining = open ? 0 : 1;
  drawExit();
  return c;
}

function supplyCanvas() {
  return itemCanvas(44, 44, (g, x, y) => {
    glow(g, x, y, 24, "#6be9ff45");
    box(g, "#1b3947", x - 7, y - 5, 14, 10);
    box(g, CYAN, x - 5, y - 3, 10, 6);
    box(g, "#1e4a67", x - 1, y - 3, 2, 6);
  });
}

// Bare weapon icon: no glow, no card frame. The sprite is measured
// once at unit scale and fitted into the canvas as large as its shape
// allows; the game trims remaining transparent margins at runtime.
function weaponCanvas(id) {
  return itemCanvas(72, 44, (g, x, y) => {
    const probe = canvas(200, 120);
    const pg = probe.getContext("2d");
    drawWeaponSprite(pg, id, 100, 60, 0, 1);
    const bounds = opaqueBounds(pg, 200, 120);
    const scale = Math.min(72 / bounds.w, 44 / bounds.h) * 0.92;
    drawWeaponSprite(g, id, x, y, 0, scale);
  });
}

function opaqueBounds(g, w, h) {
  const data = g.getImageData(0, 0, w, h).data;
  let loX = w, loY = h, hiX = -1, hiY = -1;
  for (let py = 0; py < h; py++) {
    for (let px = 0; px < w; px++) {
      if (data[(py * w + px) * 4 + 3] > 8) {
        if (px < loX) loX = px;
        if (px > hiX) hiX = px;
        if (py < loY) loY = py;
        if (py > hiY) hiY = py;
      }
    }
  }
  if (hiX < 0) return { x: 0, y: 0, w: 1, h: 1 };
  return { x: loX, y: loY, w: hiX - loX + 1, h: hiY - loY + 1 };
}

// ---------------------------------------------------------------- music

function renderTrack(stage, intensity, filterHz, gain, name) {
  const bpm = [128, 132, 134, 130, 136][stage % 5];
  const step = 60 / bpm / 4;
  const bars = 16;
  const steps = bars * 16 + 16; // one arrangement pass + a bar of tail
  const lead = .06;
  const sampleRate = 44100;
  const length = Math.ceil((lead + steps * step + 1.2) * sampleRate);
  const offline = new OfflineAudioContext(2, length, sampleRate);
  const score = new NeonScore(offline, offline.destination);
  score.bus.gain.value = gain;
  score.filter.frequency.value = filterHz;
  for (let i = 0; i < steps; i++) score.playStep(i, lead + i * step, step, intensity);
  return offline.startRendering().then((buffer) => encodeWav(buffer));
}

function encodeWav(buffer) {
  const channels = buffer.numberOfChannels;
  const frames = buffer.length;
  const data = new DataView(new ArrayBuffer(44 + frames * channels * 2));
  const writeStr = (offset, str) => {
    for (let i = 0; i < str.length; i++) data.setUint8(offset + i, str.charCodeAt(i));
  };
  writeStr(0, "RIFF");
  data.setUint32(4, 36 + frames * channels * 2, true);
  writeStr(8, "WAVEfmt ");
  data.setUint32(16, 16, true);
  data.setUint16(20, 1, true);
  data.setUint16(22, channels, true);
  data.setUint32(24, buffer.sampleRate, true);
  data.setUint32(28, buffer.sampleRate * channels * 2, true);
  data.setUint16(32, channels * 2, true);
  data.setUint16(34, 16, true);
  writeStr(36, "data");
  data.setUint32(40, frames * channels * 2, true);
  let offset = 44;
  const samples = [];
  for (let ch = 0; ch < channels; ch++) samples.push(buffer.getChannelData(ch));
  for (let i = 0; i < frames; i++) {
    for (let ch = 0; ch < channels; ch++) {
      const v = Math.max(-1, Math.min(1, samples[ch][i]));
      data.setInt16(offset, v < 0 ? v * 0x8000 : v * 0x7fff, true);
      offset += 2;
    }
  }
  return new Blob([data.buffer], { type: "audio/wav" });
}

function decodeRecordings() {
  const out = [];
  for (const [id, base64] of Object.entries(SHOT_RECORDINGS)) {
    const binary = atob(base64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    out.push([`gun_${id}.wav`, new Blob([bytes], { type: "audio/wav" })]);
  }
  return out;
}

// ---------------------------------------------------------------- driver

async function main() {
  const manifest = { layer: "layer.png", size: [W, H], characters: {}, props: [], fixtures: [], items: {}, audio: {} };

  const layer = canvas(W, H);
  paintLayer(layer.getContext("2d"), false);
  await saveCanvas(manifest.layer, layer);
  const full = canvas(W, H);
  paintLayer(full.getContext("2d"), true);
  await saveCanvas("layer_full_reference.png", full);

  const chars = charManifest();
  await saveCanvas("characters.png", chars.sheet);
  manifest.characters = { sheet: "characters.png", cell: chars.cell, frames: chars.frames };

  for (let i = 0; i < LEVEL.props.length; i++) {
    const prop = LEVEL.props[i];
    const [, x, y, w, h] = prop;
    const c = canvas(w + 12, h + 12);
    const g = c.getContext("2d");
    if (CUSTOM[prop[0]]) drawCustomProp(g, prop, 6, 6);
    else {
      g.save();
      g.translate(6 - prop[1], 6 - prop[2]);
      PropSprites.draw(g, prop);
      g.restore();
    }
    const file = `prop_${i}.png`;
    await saveCanvas(file, c);
    manifest.props.push({ index: i, kind: prop[0], x, y, w, h, face: prop[5] ?? "s", file, pw: w + 12, ph: h + 12 });
  }

  for (const group of [["doors", "door"], ["glass", "glass"]]) {
    for (let i = 0; i < (LEVEL[group[0]] ?? []).length; i++) {
      const item = { kind: group[1], rect: LEVEL[group[0]][i] };
      for (const state of [false, true]) {
        const made = fixtureCanvas(item, state);
        const file = `${group[1]}${i}_${state ? "broken" : "intact"}.png`;
        await saveCanvas(file, made.canvas);
        manifest.fixtures.push({
          id: `${group[1]}${i}`, kind: group[1], rect: item.rect, state: state ? "broken" : "intact",
          file, pw: made.canvas.width, ph: made.canvas.height, center: made.center,
        });
      }
    }
  }

  for (const [name, maker] of [["exit_open", () => exitCanvas(true)], ["exit_closed", () => exitCanvas(false)],
    ["supply", supplyCanvas], ["w_glock", () => weaponCanvas("glock")],
    ["w_mossberg", () => weaponCanvas("mossberg")], ["w_p90", () => weaponCanvas("p90")]]) {
    const c = maker();
    await saveCanvas(name + ".png", c);
    manifest.items[name] = { file: name + ".png", pw: c.width, ph: c.height };
  }

  manifest.audio.music_combat = "music_combat.wav";
  await save(manifest.audio.music_combat, await renderTrack(2, 0.8, 3350 + 0.8 * 9600, 0.916));
  manifest.audio.music_calm = "music_calm.wav";
  await save(manifest.audio.music_calm, await renderTrack(0, 0.15, 900, 0.35));

  for (const [name, blob] of decodeRecordings()) {
    await save(name, blob);
    manifest.audio[name.replace(/\.wav$/, "")] = name;
  }

  await save("manifest.json", new Blob([JSON.stringify(manifest)]));
  await fetch("/done", { method: "POST", body: "ok" });
}

main().catch((err) => {
  document.body.textContent = "EXTRACT FAILED: " + (err && err.stack || err);
  fetch("/fail?msg=" + encodeURIComponent(String(err && err.stack || err)), { method: "POST" });
});
