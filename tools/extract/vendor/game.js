"use strict";

const byId = (id) => document.getElementById(id);
const canvas = byId("arena");
const ctx = canvas.getContext("2d");
const viewport = byId("viewport");
const panel = byId("game-panel");
const overlay = byId("overlay");
const WIDTH = canvas.width;
const HEIGHT = canvas.height;
const layer = document.createElement("canvas");
layer.width = WORLD_WIDTH;
layer.height = WORLD_HEIGHT;
const paint = layer.getContext("2d");
const miniLayer = document.createElement("canvas");
miniLayer.width = 138;
miniLayer.height = Math.round(138 * WORLD_HEIGHT / WORLD_WIDTH);
const camera = { x: 0, y: 0, wing: "" };
const { clamp, dist, turn, direction, point: pickPoint, Geometry } = NeonGeometry;
const { GameWorld, modes: MATCH_MODES, roles: GUARD_ROLES, killLimit: DEATHMATCH_LIMIT, maxPlayers } = NeonWorld;
const TAU = Math.PI * 2;
const PINK = "#ff629f";
const LIME = "#c9ff36";
const CYAN = "#74e9ff";
const keys = new Set();
const mouse = { x: 512, y: 249, ready: false, down: false, inside: false };
const touch = { id: null, trigger: null, revive: null, x: 0, y: 0 };
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)").matches;
const decals = new CombatDecals(WORLD_WIDTH, WORLD_HEIGHT, reduceMotion);
const gunEffects = new GunEffects(reduceMotion, decals);
const pendingActions = [];
const weaponButtons = new Map();
const soundSamples = new Map();
let audio, volume, soundtrack;
let world, geometry, zone, walls, player, exit;
let players = [], guards = [], pickups = [], shots = [], spawns = [], sparks = [], floats = [];
let mode = "ready";
let matchKind = "single";
let onlineMenu = false;
let stage = 0, entryStage = 0, score = 0, combo = 0, remaining = 0, winner = null;
let clock = 0, lastFrame = 0, shake = 0, flash = 0, killFlash = 0, toastClock = 0;
let viewKey = "", sessionSerial = 0, hudStamp = "";
let onlineStatus = "ВВЕДИТЕ АДРЕС СЕРВЕРА";
let onlineStatusKind = "";
let best = readSetting("neon-shift-record", 0);
let soundOn = readSetting("neon-shift-sound", true) === true;
let masterLevel = clamp(Number(readSetting("neon-shift-volume", .65)) || 0, 0, 1);
let selectedWeapon = WEAPON_IDS[0];
const savedSkin = readSetting("neon-shift-skin", "courier");
let selectedSkin = Object.hasOwn(COURIER_SKINS, savedSkin) ? savedSkin : "courier";

function readSetting(key, fallback) {
  try { return JSON.parse(localStorage.getItem(key)) ?? fallback; }
  catch { return fallback; }
}

function storeSetting(key, value) {
  try { localStorage.setItem(key, JSON.stringify(value)); }
  catch { /* Offline play also works with storage disabled. */ }
}

const pad = (n, width = 2) => String(n).padStart(width, "0");
const isSolid = (x, y, radius) => geometry.isSolid(x, y, radius);
const localId = () => matchKind === "single" ? 1 : network.room?.selfId ?? 1;
const profile = () => ({ id: localId(), name: byId("player-name").value.trim(), skin: selectedSkin, weapon: selectedWeapon });
const playerAccent = (actor) => matchKind === "single" ? COURIER_SKINS[actor.skin].palette.glow
  : [LIME, CYAN, "#ff986f", "#e695ff"][(actor.id - 1) % 4];

const network = new NetworkManager({
  status(message, kind) {
    onlineStatus = message;
    onlineStatusKind = kind;
    updateLobby();
  },
  error(message) {
    onlineStatus = message;
    onlineStatusKind = "error";
    updateLobby();
    if (mode === "play") notify(message);
  },
  disconnected() {
    if (matchKind === "single") return;
    onlineStatus = "СОЕДИНЕНИЕ ПОТЕРЯНО · ПОДКЛЮЧИТЕСЬ СНОВА";
    onlineStatusKind = "error";
    preview(entryStage);
    setMode("ready");
  },
  room(room) {
    onlineStatus = room.notice || "КОМНАТА ОТКРЫТА";
    onlineStatusKind = "connected";
    const changed = matchKind !== room.kind;
    matchKind = room.kind;
    selectModeButton();
    if (!room.playing) {
      if (mode !== "ready" || changed) preview(entryStage);
      setMode("ready");
    } else updateLobby();
  },
  snapshot(state, events) {
    if (matchKind === "single" || !network.room) return;
    const reset = applyState(state, `net-${network.room.round}`, true);
    if (reset) clearInput();
    for (const event of events) presentEvent(event);
  },
});

function resetEffects() {
  sparks = [];
  floats = [];
  gunEffects.reset();
  decals.reset();
  shake = flash = killFlash = 0;
  toastClock = 0;
  byId("toast").hidden = true;
}

function updateCamera(dt, snap = false) {
  const response = snap || reduceMotion ? 1 : 1 - Math.exp(-dt * 14);
  const worldWidth = zone.viewWidth ?? WORLD_WIDTH;
  const worldHeight = zone.viewHeight ?? WORLD_HEIGHT;
  camera.x += (clamp(player.x - WIDTH * .5, 0, worldWidth - WIDTH) - camera.x) * response;
  camera.y += (clamp(player.y - HEIGHT * .5, 0, worldHeight - HEIGHT) - camera.y) * response;
  const wing = player.x >= ANNEX_LEFT ? "annex"
    : (player.y < WORLD_HEIGHT / 2 ? "n" : "s") + (player.x < (WIDTH + WING_WIDTH) / 2 ? "w" : "e");
  if (snap || camera.wing !== wing) {
    camera.wing = wing;
    byId("camera-label").textContent = matchKind === "ffa" ? "АРЕНА · СЕТЕВОЙ БОЙ" : `СЕКТОР ${pad(stage + 1)} · ${zone.titles[wing] ?? zone.name}`;
  }
}

function pointerAngle() {
  return Math.atan2(mouse.y + Math.round(camera.y) - player.y, mouse.x + Math.round(camera.x) - player.x);
}

function applyState(state, session, running) {
  const key = `${session}/${state.kind}/${state.epoch}/${state.stage}`;
  const reset = viewKey !== key;
  const previous = player;
  viewKey = key;
  stage = state.stage;
  clock = state.clock;
  score = state.score;
  combo = state.combo;
  remaining = state.remaining;
  winner = state.winner;
  players = state.players;
  player = players.find((actor) => actor.id === localId()) ?? players[0];
  if (!player) return false;
  guards = state.guards.map((guard) => ({ ...guard, role: GUARD_ROLES[guard.type] }));
  pickups = state.pickups;
  shots = state.shots;
  spawns = state.spawns;
  if (reset) {
    zone = state.kind === "ffa" ? ARENA_ZONE : ZONES[stage];
    geometry = new Geometry(zone, false);
    walls = zone.walls;
    exit = pickPoint(zone.exit);
    resetEffects();
    byId("stage").innerHTML = matchKind === "ffa" ? "FFA" : `${pad(stage + 1)} <span>/</span> ${pad(ZONES.length)}`;
    byId("area").textContent = matchKind === "ffa" ? "АРЕНА" : `СЕКТОР ${pad(stage + 1)}`;
    byId("level-name").textContent = zone.name;
    const art = byId("zone-art");
    art.src = `assets/${zone.art ?? "night-courier.jpg"}`;
    art.alt = zone.artAlt ?? "Курьер в яркой куртке в дождливом переулке";
    paintMap();
  }
  geometry.applyFixtures(state.fixtures);
  if (reset || previous && (previous.id !== player.id || dist(previous, player) > 160)) updateCamera(0, true);
  if (running && mode !== state.mode && mode !== "pause") {
    onlineMenu = false;
    setMode(state.mode);
  }
  if (score > best) {
    best = score;
    storeSetting("neon-shift-record", best);
  }
  syncHUD(reset);
  return reset;
}

function preview(index = 0) {
  world = null;
  onlineMenu = false;
  ++sessionSerial;
  const temporary = new GameWorld(matchKind, [profile()], index);
  applyState(temporary.snapshot(), `preview-${sessionSerial}`, false);
}

function initStage(index) {
  ++sessionSerial;
  world = new GameWorld("single", [profile()], index);
  applyState(world.snapshot(), `offline-${sessionSerial}`, false);
}

const screens = {
  ready: ["ПЕРВАЯ СМЕНА", "ГОРОД<br><em>НЕ СПИТ.</em>", MATCH_MODES.single, "НАЧАТЬ ИГРУ", "ENTER"],
  pause: ["СМЕНА ПРИОСТАНОВЛЕНА", "<em>ПАУЗА.</em>", "Город подождёт.", "ПРОДОЛЖИТЬ", "ESC"],
  dead: ["СИГНАЛ ПОТЕРЯН", "СБОЙ<br><em>СИГНАЛА.</em>", "Начните сектор заново.", "ПОВТОРИТЬ", "R"],
  done: ["МАРШРУТ ЗАВЕРШЁН", "СМЕНА<br><em>ОКОНЧЕНА.</em>", "", "ЕЩЁ СМЕНА", "ENTER"],
};

function selectModeButton() {
  for (const button of byId("mode-picker").querySelectorAll("button")) button.setAttribute("aria-pressed", button.dataset.mode === matchKind);
}

function updateLobby() {
  const online = matchKind !== "single";
  const room = network.room;
  byId("network-lobby").hidden = !online || mode !== "ready";
  byId("network-form").hidden = Boolean(room);
  byId("room-info").hidden = !room;
  byId("network-status").textContent = onlineStatus;
  byId("network-status").dataset.state = onlineStatusKind;
  if (room) {
    byId("room-code").value = room.code;
    byId("room-count").textContent = `${room.members.length}/${maxPlayers}`;
    const list = byId("room-roster");
    list.replaceChildren(...room.members.map((member) => {
      const item = document.createElement("span");
      item.textContent = member.name + (member.id === room.selfId ? " · ВЫ" : "") + (member.id === room.hostId ? " ★" : "");
      item.style.setProperty("--player-color", playerAccent(member));
      return item;
    }));
  }
  if (mode === "ready" && online) {
    const ready = room && network.host && room.members.length >= 2 && !room.playing;
    byId("primary").disabled = !ready;
    byId("primary-label").textContent = !room ? "СОЗДАЙТЕ КОМНАТУ" : room.playing ? "ЗАПУСК…" : !network.host ? "ОЖИДАНИЕ ХОСТА" : ready ? "НАЧАТЬ МАТЧ" : "НУЖЕН НАПАРНИК";
  }
}

function setMode(next) {
  mode = next;
  const inGame = mode === "play";
  const running = inGame && !onlineMenu;
  const online = matchKind !== "single";
  panel.classList.toggle("playing", running);
  overlay.hidden = running;
  byId("mode-picker").hidden = mode !== "ready";
  byId("back-to-menu").hidden = mode === "ready" || running;
  byId("multiplayer-hud").hidden = !online || mode === "ready";
  byId("revive-control").hidden = matchKind !== "coop";
  byId("touch-revive").hidden = matchKind !== "coop";
  byId("restart-control").hidden = online;
  const status = byId("status-button");
  status.classList.toggle("live", inGame);
  status.disabled = mode !== "play" && mode !== "pause";
  status.title = online ? "Меню матча (Esc)" : "Пауза (Esc)";
  byId("status").textContent = onlineMenu ? "МЕНЮ" : { ready: "ОЖИДАНИЕ", play: "В ИГРЕ", pause: "ПАУЗА", dead: "СБОЙ", done: "ЗАВЕРШЕНО" }[mode];
  byId("primary").disabled = false;
  if (!running) {
    const [tag, title, description, label, key] = screens[onlineMenu ? "pause" : mode];
    byId("overlay-tag").textContent = onlineMenu ? "МАТЧ ПРОДОЛЖАЕТСЯ" : tag;
    byId("overlay-title").innerHTML = onlineMenu ? "<em>МЕНЮ.</em>" : title;
    byId("overlay-description").textContent = onlineMenu ? "Вернитесь в бой или покиньте комнату." : mode === "ready"
      ? MATCH_MODES[matchKind] : mode === "done" ? `Итоговый счёт — ${pad(score, 5)}.` : description;
    byId("primary-label").textContent = label;
    if (mode === "ready" && matchKind === "ffa") {
      byId("overlay-tag").textContent = "СВОБОДНЫЙ БОЙ";
      byId("overlay-title").innerHTML = "НОЧНАЯ<br><em>АРЕНА.</em>";
    } else if (mode === "ready" && matchKind === "coop") {
      byId("overlay-tag").textContent = "СЕТЕВАЯ КОМАНДА";
      byId("overlay-title").innerHTML = "НОЧНАЯ<br><em>СМЕНА.</em>";
    }
    if (mode === "done" && matchKind === "ffa") {
      const champion = players.find((actor) => actor.id === winner);
      byId("overlay-tag").textContent = "МАТЧ ЗАВЕРШЁН";
      byId("overlay-title").innerHTML = "<em>ПОБЕДА.</em>";
      byId("overlay-description").textContent = `${champion?.name ?? "Игрок"} — ${champion?.kills ?? DEATHMATCH_LIMIT} побед.`;
      byId("primary-label").textContent = "ЕЩЁ МАТЧ";
    }
    if (online && ["dead", "done"].includes(mode) && !network.host) {
      byId("primary").disabled = true;
      byId("primary-label").textContent = "ОЖИДАНИЕ ХОСТА";
    }
    byId("key-tip").hidden = online && mode === "ready";
    byId("key-tip").innerHTML = `ИЛИ НАЖМИ <kbd>${key}</kbd>`;
    clearInput();
  }
  updateLobby();
  syncHUD(true);
}

function syncHUD(force = false) {
  if (!player) return;
  const arena = matchKind === "ffa";
  const { loaded, reserve } = player.inventory[player.weapon];
  const reloading = player.reloadTime > 0;
  const teamStatus = players.map((actor) => [actor.id, actor.weapon, actor.kills, actor.down, Math.ceil(actor.respawnTime), Math.floor(actor.reviveProgress * 10)]);
  const stamp = JSON.stringify([mode, arena, matchKind, stage, remaining, combo, score, best, player.weapon, player.down,
    loaded, reserve, reloading, player.inventory, teamStatus, network.room?.hostId, network.room?.selfId]);
  if (!force && stamp === hudStamp) return;
  hudStamp = stamp;
  const ammo = byId("ammo");
  ammo.firstChild.nodeValue = pad(loaded);
  ammo.setAttribute("aria-label", `В магазине ${loaded}, в запасе ${reserve}`);
  byId("reserve").textContent = ` / ${pad(reserve)}`;
  byId("ammo-label").textContent = reloading ? "ПЕРЕЗАРЯДКА" : "ПАТРОНЫ";
  byId("ammo-label").classList.toggle("reloading", reloading);
  byId("reload").disabled = mode !== "play" || onlineMenu || player.down || reloading || reserve === 0 || loaded === WEAPONS[player.weapon].capacity;
  for (const [id, button] of weaponButtons) {
    const stock = player.inventory[id];
    button.disabled = !["ready", "play", "pause"].includes(mode) || onlineMenu || player.down
      || (arena && id !== player.weapon && !stock.loaded && !stock.reserve);
    button.setAttribute("aria-pressed", id === player.weapon);
  }
  const leader = Math.max(...players.map((actor) => actor.kills));
  byId("combo-label").textContent = arena ? "ВАШИ ПОБЕДЫ" : "КОМБО";
  byId("score-label").textContent = arena ? "ЛИДЕР" : "СЧЁТ";
  byId("combo").textContent = arena ? pad(player.kills) : `×${combo}`;
  byId("combo").classList.toggle("hot", !arena && combo > 1);
  byId("score").textContent = arena ? pad(leader) : pad(score, 5);
  byId("record").textContent = pad(best, 5);
  byId("signal").classList.toggle("lost", player.down);
  byId("signal").setAttribute("aria-label", player.down ? "Сигнал потерян" : "Сигнал активен");
  const cleared = guards.length - remaining;
  byId("mission-top-label").textContent = arena ? "РЕЖИМ" : "МАРШРУТ";
  byId("progress-label").textContent = arena ? "ЛИДЕР" : "ОХРАНА";
  byId("enemy-count").textContent = arena ? `${leader} / ${DEATHMATCH_LIMIT}` : `${pad(cleared)} / ${pad(guards.length)}`;
  const progress = byId("enemy-progress");
  const max = arena ? DEATHMATCH_LIMIT : guards.length;
  const progressValue = arena ? leader : cleared;
  progress.setAttribute("aria-label", arena ? "Победы лидера" : "Охранники обезврежены");
  progress.setAttribute("aria-valuemax", max);
  progress.setAttribute("aria-valuenow", progressValue);
  progress.firstElementChild.style.width = `${progressValue / Math.max(1, max) * 100}%`;
  byId("goal").textContent = arena ? "Набери пять побед" : remaining ? "Обезвредь охрану" : matchKind === "coop" ? "Вся команда к выходу" : "Доберись до выхода";
  byId("brief").textContent = arena || remaining ? zone.brief : "Зелёный шлюз открыт.";
  byId("stage-track").hidden = arena;
  Array.from(byId("stage-track").children).forEach((step, index) => {
    step.classList.toggle("current", index === stage && mode !== "done");
    step.classList.toggle("done", index >= entryStage && (index < stage || mode === "done"));
    step.disabled = arena || mode !== "ready" || Boolean(network.room && !network.host);
    if (index === stage) step.setAttribute("aria-current", "step");
    else step.removeAttribute("aria-current");
  });
  if (matchKind !== "single") {
    const hud = byId("multiplayer-hud");
    hud.replaceChildren(...players.map((actor) => {
      const item = document.createElement("div");
      const title = document.createElement("b");
      title.textContent = actor.name + (actor.id === player.id ? " · ВЫ" : "");
      title.style.color = playerAccent(actor);
      const detail = document.createElement("span");
      detail.textContent = actor.down
        ? `ВОЗВРАТ ${Math.max(0, Math.ceil(actor.respawnTime))}с${actor.reviveProgress ? ` · СПАСЕНИЕ ${Math.min(100, Math.floor(actor.reviveProgress / 1.1 * 100))}%` : ""}`
        : arena ? `${actor.kills} / ${DEATHMATCH_LIMIT} · ${WEAPONS[actor.weapon].name}` : WEAPONS[actor.weapon].name;
      item.append(title, detail);
      return item;
    }));
  }
}

function chooseMatch(kind) {
  if (!Object.hasOwn(MATCH_MODES, kind)) return;
  network.disconnect();
  onlineStatus = "ВВЕДИТЕ АДРЕС СЕРВЕРА";
  onlineStatusKind = "";
  matchKind = kind;
  entryStage = 0;
  selectModeButton();
  preview(0);
  setMode("ready");
}

function setupRoute() {
  for (const [index, level] of ZONES.entries()) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = pad(index + 1);
    button.title = level.name;
    button.setAttribute("aria-label", `Сектор ${index + 1}. ${level.name}`);
    button.addEventListener("click", () => {
      if (button.disabled) return;
      button.blur();
      entryStage = index;
      preview(index);
      setMode("ready");
    });
    byId("stage-track").append(button);
  }
}

function setupSkins() {
  const buttons = [];
  for (const [id, skin] of Object.entries(COURIER_SKINS)) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "skin-option";
    button.title = skin.name;
    button.setAttribute("aria-label", skin.name);
    button.setAttribute("aria-pressed", id === selectedSkin);
    button.style.setProperty("--skin-color", skin.palette.glow);
    const icon = document.createElement("canvas");
    icon.width = 48;
    icon.height = 43;
    icon.setAttribute("aria-hidden", "true");
    drawCharacter(icon.getContext("2d"), { x: 24, y: 20, type: "courier", skin: id, steps: 0, angle: -Math.PI / 2 }, 0, true);
    button.append(icon);
    button.addEventListener("click", () => {
      button.blur();
      if (matchKind !== "single" && mode !== "ready") return;
      selectedSkin = id;
      storeSetting("neon-shift-skin", id);
      if (mode === "ready") {
        player.skin = id;
        network.profile(profile());
      } else if (mode === "play") queueAction("skin", { skin: id });
      else if (world) {
        world.players[0].skin = id;
        world.profiles[0].skin = id;
        applyState(world.snapshot(), `offline-${sessionSerial}`, false);
      }
      for (const option of buttons) option.setAttribute("aria-pressed", option === button);
      sound("equip");
    });
    buttons.push(button);
    byId("skin-list").append(button);
  }
}

function setupArmory() {
  for (const [index, id] of WEAPON_IDS.entries()) {
    const weapon = WEAPONS[id];
    const button = document.createElement("button");
    button.type = "button";
    button.className = "weapon-option";
    button.innerHTML = `<kbd>${index + 1}</kbd><span><strong>${weapon.name}</strong><small>${weapon.category}</small></span><canvas width="128" height="40" aria-hidden="true"></canvas>`;
    const icon = button.lastElementChild.getContext("2d");
    drawWeaponSprite(icon, id, id === "glock" ? 43 : 54, 20, 0, id === "glock" ? 3.9 : 2.8);
    button.addEventListener("click", () => { equip(id); button.blur(); });
    byId("weapon-list").append(button);
    weaponButtons.set(id, button);
  }
}

function equip(id) {
  if (!Object.hasOwn(WEAPONS, id) || player.down || player.weapon === id || onlineMenu) return;
  if (mode === "ready" && matchKind !== "ffa") {
    selectedWeapon = id;
    player.weapon = id;
    network.profile(profile());
    syncHUD(true);
    sound("equip");
  } else if (mode === "play") {
    if (matchKind === "single") selectedWeapon = id;
    mouse.down = false;
    touch.trigger = null;
    queueAction("equip", { weapon: id });
  } else if (mode === "pause" && world) {
    selectedWeapon = id;
    world.equip(world.players[0], id);
    applyState(world.snapshot(), `offline-${sessionSerial}`, false);
  }
}

function notify(message) {
  const toast = byId("toast");
  toast.textContent = message;
  toast.hidden = false;
  toastClock = 2.4;
}

function start() {
  wakeAudio();
  if (onlineMenu) {
    onlineMenu = false;
    setMode("play");
    return;
  }
  if (matchKind !== "single") {
    if (network.room && network.host && network.room.members.length >= 2 && mode !== "play") {
      network.start(entryStage);
      byId("primary").disabled = true;
    }
    return;
  }
  if (mode === "pause") {
    setMode("play");
    return;
  }
  if (mode === "dead" && world) {
    world.restart();
    applyState(world.snapshot(), `offline-${sessionSerial}`, false);
  } else {
    initStage(entryStage);
  }
  setMode("play");
}

function burst(x, y, color, count, speed) {
  for (let i = 0; i < count; i++) {
    const angle = Math.random() * TAU;
    const velocity = 24 + Math.random() * speed;
    const life = .12 + Math.random() * .46;
    sparks.push({ x, y, dx: Math.cos(angle) * velocity, dy: Math.sin(angle) * velocity, color, life, max: life, size: 2 + Math.floor(Math.random() * 4) });
  }
  if (sparks.length > 700) sparks.splice(0, sparks.length - 700);
}

function presentEvent(event) {
  const near = Number.isFinite(event.x) && dist(event, player) < 300;
  const own = event.id === player.id;
  if (event.type === "stage") {
    notify(matchKind === "ffa" ? "СЕТЕВОЙ БОЙ НАЧАЛСЯ" : `СЕКТОР ${pad(stage + 1)} · ${zone.name.toUpperCase()}`);
    sound("start");
  } else if (event.type === "fire") {
    const weapon = WEAPONS[event.weapon];
    gunEffects.shoot(event, event.angle, weapon);
    playRecording(event.weapon, event);
    if (event.weapon === "mossberg") playRecording("pump", event, .37);
    if (own || near) shake = Math.max(shake, weapon.shake * (own ? 1 : .28));
  } else if (event.type === "impact") {
    gunEffects.impact(event.x, event.y, event.color);
    decals.debris(event.x, event.y, event.angle + Math.PI, "#a18a96", 4);
    burst(event.x, event.y, event.color, 5, 110);
  } else if (event.type === "fixture") {
    const glass = event.kind === "glass";
    decals.debris(event.x, event.y, event.angle, glass ? "#83dbe8" : "#b79075", glass ? 20 : 13);
    burst(event.x, event.y, glass ? "#b9f5ff" : "#e2b69a", 9, 130);
    if (near) {
      sound(glass ? "glass" : "breach");
      shake = Math.max(shake, glass ? 3 : 7);
    }
  } else if (event.type === "guardDown") {
    decals.blood(event.x, event.y, event.angle, event.heavy);
    burst(event.x, event.y, "#c52542", 14, event.heavy ? 250 : 170);
    burst(event.x, event.y, "#f7a4aa", 4, 140);
    floats.push({ x: event.x, y: event.y - 12, life: .8, caption: `+${event.reward}` });
    if (near) {
      shake = Math.max(shake, event.heavy ? 10 : 6);
      killFlash = Math.max(killFlash, event.heavy ? .21 : .12);
      sound("hit");
    }
  } else if (event.type === "playerDown") {
    decals.blood(event.x, event.y, event.angle, event.heavy);
    burst(event.x, event.y, "#d94450", 17, 200);
    if (own || near) {
      flash = own ? .18 : .07;
      shake = Math.max(shake, own ? 11 : 4);
      killFlash = Math.max(killFlash, .16);
      sound(own ? "fail" : "hit");
    }
    if (matchKind === "coop") notify(own ? "ВЫ РАНЕНЫ · ЖДИТЕ ПОМОЩИ" : "НАПАРНИК РАНЕН · УДЕРЖИВАЙТЕ E РЯДОМ");
  } else if (event.type === "pickup" || event.type === "revive") {
    burst(event.x, event.y, event.color ?? CYAN, 9, 80);
    if (own || near) sound("pickup");
    if (event.type === "revive" && own) notify("В СТРОЮ");
  } else if (event.type === "dash") {
    burst(event.x, event.y, COURIER_SKINS[event.skin].palette.glow, 9, 130);
    if (own || near) sound("dash");
  } else if (event.type === "sound" && (event.id === undefined || own)) sound(event.name);
  else if (event.type === "notice" && (event.id === undefined || own)) notify(event.message);
}

function queueAction(type, data = {}) {
  if (mode !== "play" || onlineMenu || pendingActions.length >= 12) return;
  pendingActions.push({ type, ...data });
}

function movement() {
  const x = Number(keys.has("KeyD") || keys.has("ArrowRight")) - Number(keys.has("KeyA") || keys.has("ArrowLeft")) + touch.x;
  const y = Number(keys.has("KeyS") || keys.has("ArrowDown")) - Number(keys.has("KeyW") || keys.has("ArrowUp")) + touch.y;
  const scale = Math.max(1, Math.hypot(x, y));
  return { x: x / scale, y: y / scale };
}

function inputState() {
  if (onlineMenu || mode !== "play") return { x: 0, y: 0, aim: null, fireHeld: false, revive: false };
  return { ...movement(), aim: mouse.ready ? pointerAngle() : null, fireHeld: mouse.down || touch.trigger !== null,
    revive: keys.has("KeyE") || touch.revive !== null, assist: touch.trigger !== null || matchMedia("(pointer: coarse)").matches };
}

function clearInput() {
  keys.clear();
  pendingActions.length = 0;
  mouse.down = false;
  touch.id = touch.trigger = touch.revive = null;
  touch.x = touch.y = 0;
  byId("stick").firstElementChild.style.transform = "translate(-50%, -50%)";
}

function togglePause() {
  if (matchKind !== "single") {
    if (mode !== "play") return;
    onlineMenu = !onlineMenu;
    setMode("play");
    if (onlineMenu) network.input(inputState(), [], true);
  } else if (mode === "play") setMode("pause");
  else if (mode === "pause") start();
}

function updatePointer(event) {
  const area = canvas.getBoundingClientRect();
  mouse.x = clamp((event.clientX - area.left) * WIDTH / area.width, 0, WIDTH);
  mouse.y = clamp((event.clientY - area.top) * HEIGHT / area.height, 0, HEIGHT);
  mouse.inside = true;
  mouse.ready = true;
}

function updateStick(event) {
  const area = byId("stick").getBoundingClientRect();
  const radius = area.width * .32;
  const x = (event.clientX - area.left - area.width / 2) / radius;
  const y = (event.clientY - area.top - area.height / 2) / radius;
  const magnitude = Math.max(1, Math.hypot(x, y));
  touch.x = x / magnitude;
  touch.y = y / magnitude;
  mouse.ready = false;
  byId("stick").firstElementChild.style.transform = `translate(calc(-50% + ${touch.x * radius}px), calc(-50% + ${touch.y * radius}px))`;
}

const movementKeys = ["KeyW", "KeyA", "KeyS", "KeyD", "ArrowUp", "ArrowLeft", "ArrowDown", "ArrowRight", "KeyE"];
window.addEventListener("keydown", (event) => {
  if (event.ctrlKey || event.metaKey || event.altKey || event.target instanceof HTMLInputElement) return;
  const key = event.code;
  if ((mode !== "play" || onlineMenu) && ["Enter", "Space"].includes(key) && event.target instanceof HTMLButtonElement) return;
  if (movementKeys.includes(key)) {
    if (mode === "play" && !onlineMenu) {
      event.preventDefault();
      keys.add(key);
    }
    return;
  }
  if (event.repeat) return;
  if (key === "Enter" && (mode !== "play" || onlineMenu)) start();
  else if (key === "Escape") togglePause();
  else if (key === "KeyR" && matchKind === "single" && world && mode !== "ready" && mode !== "done") {
    world.score = world.checkpoint;
    world.startStage(stage);
    applyState(world.snapshot(), `offline-${sessionSerial}`, false);
    setMode("play");
  } else if (key === "Space") queueAction("dash");
  else if (key === "KeyF") queueAction("reload");
  else if (["Digit1", "Digit2", "Digit3", "Numpad1", "Numpad2", "Numpad3"].includes(key)) equip(WEAPON_IDS[Number(key.at(-1)) - 1]);
  else if (key === "KeyM") toggleSound();
  else return;
  event.preventDefault();
});
window.addEventListener("keyup", (event) => keys.delete(event.code));
window.addEventListener("pointerup", () => { mouse.down = false; });
function loseFocus() {
  clearInput();
  if (mode === "play" && matchKind === "single") setMode("pause");
  else if (mode === "play") network.input(inputState(), [], true);
}
window.addEventListener("blur", loseFocus);
document.addEventListener("visibilitychange", () => { if (document.hidden) loseFocus(); });
canvas.addEventListener("pointermove", (event) => {
  if (mode === "play" && !onlineMenu && event.pointerType !== "touch") updatePointer(event);
});
canvas.addEventListener("pointerdown", (event) => {
  if (mode !== "play" || onlineMenu || event.pointerType === "touch") return;
  event.preventDefault();
  updatePointer(event);
  if (event.button === 0) { mouse.down = true; queueAction("fire"); }
  if (event.button === 2) queueAction("strike");
});
canvas.addEventListener("pointerleave", () => { mouse.inside = false; mouse.down = false; });
viewport.addEventListener("contextmenu", (event) => event.preventDefault());

const stick = byId("stick");
stick.addEventListener("pointerdown", (event) => {
  if (touch.id !== null) return;
  touch.id = event.pointerId;
  stick.setPointerCapture(event.pointerId);
  updateStick(event);
});
stick.addEventListener("pointermove", (event) => { if (event.pointerId === touch.id) updateStick(event); });
stick.addEventListener("lostpointercapture", (event) => {
  if (event.pointerId !== touch.id) return;
  touch.id = null;
  touch.x = touch.y = 0;
  stick.firstElementChild.style.transform = "translate(-50%, -50%)";
});
for (const button of viewport.querySelectorAll("[data-action]")) {
  button.addEventListener("pointerdown", (event) => {
    event.preventDefault();
    const action = button.dataset.action;
    mouse.ready = false;
    if (action === "fire") {
      button.setPointerCapture(event.pointerId);
      touch.trigger = event.pointerId;
    } else if (action === "revive") {
      button.setPointerCapture(event.pointerId);
      touch.revive = event.pointerId;
      return;
    }
    queueAction(action);
  });
  button.addEventListener("lostpointercapture", (event) => {
    if (touch.trigger === event.pointerId) touch.trigger = null;
    if (touch.revive === event.pointerId) touch.revive = null;
  });
}

byId("primary").addEventListener("click", () => { start(); byId("primary").blur(); });
byId("sound").addEventListener("click", toggleSound);
byId("master-volume").value = Math.round(masterLevel * 100);
byId("master-volume").addEventListener("input", (event) => {
  masterLevel = Number(event.target.value) / 100;
  storeSetting("neon-shift-volume", masterLevel);
  if (volume) volume.gain.setTargetAtTime(masterLevel * .72, audio.currentTime, .03);
});
byId("master-volume").addEventListener("pointerup", (event) => event.target.blur());
byId("reload").addEventListener("click", () => queueAction("reload"));
byId("status-button").addEventListener("click", togglePause);
byId("back-to-menu").addEventListener("click", () => chooseMatch(matchKind));
for (const button of byId("mode-picker").querySelectorAll("button")) {
  button.addEventListener("click", () => {
    if (button.dataset.mode !== matchKind) chooseMatch(button.dataset.mode);
    button.blur();
  });
}
byId("server-url").value = readSetting("neon-shift-server", NetworkManager.defaultURL());
byId("player-name").value = readSetting("neon-shift-name", "");
function saveOnlineFields() {
  storeSetting("neon-shift-server", byId("server-url").value);
  storeSetting("neon-shift-name", byId("player-name").value);
  wakeAudio();
}
byId("create-room").addEventListener("click", () => {
  saveOnlineFields();
  network.create(byId("server-url").value, matchKind, profile());
});
byId("join-room").addEventListener("click", () => {
  saveOnlineFields();
  network.join(byId("server-url").value, byId("join-code").value, profile());
});
byId("join-code").addEventListener("input", (event) => { event.target.value = event.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ""); });
byId("join-code").addEventListener("keydown", (event) => { if (event.key === "Enter") byId("join-room").click(); });
byId("leave-room").addEventListener("click", () => chooseMatch(matchKind));
byId("copy-room").addEventListener("click", async () => {
  const field = byId("room-code");
  field.select();
  try {
    await navigator.clipboard.writeText(field.value);
    onlineStatus = "КОД СКОПИРОВАН";
    updateLobby();
  } catch { document.execCommand("copy"); }
});
byId("fullscreen").addEventListener("click", async () => {
  try {
    if (document.fullscreenElement) await document.exitFullscreen();
    else await panel.requestFullscreen();
  } catch { notify("ПОЛНОЭКРАННЫЙ РЕЖИМ НЕДОСТУПЕН"); }
});

function update(dt) {
  if (mode === "pause") return;
  gunEffects.update(dt, isSolid);
  decals.update(dt, isSolid);
  shake = Math.max(0, shake - dt * 30);
  flash = Math.max(0, flash - dt);
  killFlash = Math.max(0, killFlash - dt);
  for (const spark of sparks) {
    spark.x += spark.dx * dt;
    spark.y += spark.dy * dt;
    spark.dx *= 1 - dt * 7;
    spark.dy *= 1 - dt * 7;
    spark.life -= dt;
  }
  for (const label of floats) { label.y -= dt * 28; label.life -= dt; }
  sparks = sparks.filter((spark) => spark.life > 0);
  floats = floats.filter((label) => label.life > 0);
  if (toastClock > 0 && (toastClock -= dt) <= 0) byId("toast").hidden = true;
  if (matchKind === "single" && world && mode !== "ready") {
    if (mode === "play") world.setInput(1, { ...inputState(), actions: pendingActions.splice(0) });
    world.tick(dt);
    applyState(world.snapshot(), `offline-${sessionSerial}`, true);
    for (const event of world.drainEvents()) presentEvent(event);
  } else if (matchKind !== "single" && network.room?.playing) {
    if (mode === "play" && network.input(inputState(), pendingActions)) pendingActions.length = 0;
    const sample = network.sample();
    if (sample) applyState(sample, `net-${network.room.round}`, true);
  }
  if (!reduceMotion && mode === "play") {
    for (const actor of players) if (actor.dashTime > 0) burst(actor.x, actor.y, COURIER_SKINS[actor.skin].palette.glow, 1, 26);
  }
  updateCamera(dt);
}

function frame(time) {
  const dt = lastFrame ? Math.min((time - lastFrame) / 1000, .027) : 0;
  lastFrame = time;
  update(dt);
  playMusic();
  render();
  requestAnimationFrame(frame);
}

updateSoundButton();
setupSkins();
setupRoute();
setupArmory();
preview(0);
setMode("ready");
requestAnimationFrame(frame);
