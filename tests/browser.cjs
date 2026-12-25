const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const os = require("node:os");
const fs = require("node:fs");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const { createServer } = require("../server");

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const clients = [];

async function browser(port) {
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), "neon-online-edge-"));
  const edgeProcess = spawn("C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe", [
    "--headless=new", "--disable-gpu", "--no-first-run", "--disable-extensions",
    "--disable-background-timer-throttling", "--disable-renderer-backgrounding",
    "--remote-debugging-port=" + port, "--user-data-dir=" + profile, "about:blank",
  ], { windowsHide: true, stdio: "ignore" });
  let tab;
  for (let i = 0; i < 50 && !tab; i++) {
    try { tab = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find((page) => page.type === "page"); }
    catch {}
    if (!tab) await wait(100);
  }
  assert.ok(tab, "Headless browser tab");
  const socket = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    socket.onopen = resolve;
    socket.onerror = reject;
  });
  let id = 0;
  const pending = new Map(), errors = [];
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    if (message.method === "Runtime.exceptionThrown") {
      errors.push(message.params.exceptionDetails.exception?.description ?? message.params.exceptionDetails.text);
    }
    if (pending.has(message.id)) {
      pending.get(message.id)(message);
      pending.delete(message.id);
    }
  };
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    pending.set(++id, (message) => message.error ? reject(new Error(JSON.stringify(message.error))) : resolve(message.result));
    socket.send(JSON.stringify({ id, method, params }));
  });
  const js = async (expression) => {
    const value = await send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true });
    if (value.exceptionDetails) throw new Error(value.exceptionDetails.exception?.description ?? value.exceptionDetails.text);
    return value.result.value;
  };
  const until = async (expression) => {
    for (let i = 0; i < 80; i++) {
      try { if (await js(expression)) return; } catch {}
      await wait(75);
    }
    throw new Error("Missing browser state: " + expression + "\n" + errors.join("\n"));
  };
  const key = (code, key, type = "keyDown") => send("Input.dispatchKeyEvent", { code, key, type });
  const tap = async (code, symbol) => { await key(code, symbol); await key(code, symbol, "keyUp"); };
  const clickAt = async (x, y, button = "left") => {
    await send("Input.dispatchMouseEvent", { type: "mouseMoved", x, y, button: "none" });
    await send("Input.dispatchMouseEvent", { type: "mousePressed", x, y, button, clickCount: 1 });
    await send("Input.dispatchMouseEvent", { type: "mouseReleased", x, y, button, clickCount: 1 });
  };
  const click = async (selector) => {
    const center = await js(`(() => {
      const element = document.querySelector(${JSON.stringify(selector)});
      element.scrollIntoView({ block: "nearest" });
      const r = element.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    })()`);
    await clickAt(center.x, center.y);
  };
  const screenshot = async (name) => {
    if (!process.env.NEON_TEST_SHOTS) return;
    const result = await send("Page.captureScreenshot", { format: "png" });
    fs.writeFileSync(path.join(process.env.NEON_TEST_SHOTS, name + ".png"), Buffer.from(result.data, "base64"));
  };
  const navigate = async (url) => {
    await send("Page.navigate", { url });
    await until("document.readyState === 'complete' && typeof player !== 'undefined' && !!player && mode === 'ready'");
    assert.deepEqual(errors, [], "Startup errors");
  };
  await send("Runtime.enable");
  await send("Page.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: 1440, height: 930, deviceScaleFactor: 1, mobile: false });
  const instance = { js, until, key, tap, click, clickAt, screenshot, navigate, send, errors, close: () => { socket.close(); edgeProcess.kill(); } };
  clients.push(instance);
  return instance;
}

async function offline(client) {
  await client.navigate(pathToFileURL(path.resolve("index.html")).href);
  assert.equal(await client.js("network.connected"), false);
  await client.tap("Enter", "Enter");
  await client.until("mode === 'play'");
  const x = await client.js("player.x");
  await client.key("KeyD", "d");
  await wait(180);
  await client.key("KeyD", "d", "keyUp");
  assert.ok(await client.js("player.x") > x + 12);
  await client.tap("Escape", "Escape");
  assert.equal(await client.js("mode"), "pause");
  await client.tap("Escape", "Escape");
  assert.equal(await client.js("mode"), "play");
  await client.js("chooseMatch('single'); for (let i = 0; i < ZONES.length; i++) preview(i)");
  const cached = await client.js("({kinds: [...new Set([...PropSprites.cache.keys()].map(k => k.split(':')[0]))], total: PropSprites.cache.size, canvas: layer.width})");
  for (const kind of ["server", "sofa", "desk", "chair", "table", "planter", "arcade", "kitchen", "toilet", "sink", "shower"]) assert.ok(cached.kinds.includes(kind), kind);
  assert.ok(cached.total > 120);
  console.log("Cached prop sprites", cached.total, cached.kinds.join(", "));
  const show = async (stage, x, y, screenshot) => {
    await client.js(`initStage(${stage}); Object.assign(world.players[0], { x: ${x}, y: ${y}, invulnerable: 999 }); setMode('play'); applyState(world.snapshot(), 'offline-' + sessionSerial, false); updateCamera(0,true); render()`);
    await client.screenshot(screenshot);
  };
  await show(0, 420, 230, "neon-recognizable-club");
  await show(1, 350, 180, "neon-server-room");
  await show(3, 1630, 155, "neon-motel-bathroom");
  await show(4, 1510, 570, "neon-office");
  const frames = await client.js(`new Promise(resolve => {
    let previous; const times = [];
    function measure(time) {
      if (previous !== undefined) times.push(time - previous);
      previous = time;
      if (times.length < 60) requestAnimationFrame(measure);
      else resolve(times.reduce((sum, dt) => sum + dt, 0) / times.length);
    }
    requestAnimationFrame(measure);
  })`);
  console.log("Offline late-sector frame time", frames);
  assert.deepEqual(client.errors, []);
}

async function select(client, kind) {
  await client.click(`#mode-picker [data-mode="${kind}"]`);
  await client.until(`matchKind === '${kind}' && !byId('network-lobby').hidden`);
}

async function createAndJoin(host, guest, kind) {
  await select(host, kind);
  await select(guest, kind);
  await host.js("byId('player-name').value = 'Alpha'");
  await guest.js("byId('player-name').value = 'Bravo'");
  await host.click("#create-room");
  await host.until("network.room?.code.length === 6");
  const code = await host.js("network.room.code");
  await guest.js(`byId('join-code').value = '${code}'`);
  await guest.click("#join-room");
  await guest.until("network.room?.members.length === 2");
  await host.until("network.room?.members.length === 2 && !byId('primary').disabled");
  await host.screenshot("neon-online-lobby-" + kind);
  await host.click("#primary");
  await Promise.all([host.until("mode === 'play' && players.length === 2"), guest.until("mode === 'play' && players.length === 2")]);
  const hostIdentity = await host.js("({ id: player.id, self: network.room.selfId, width: canvas.width, camera: camera.x })");
  const guestIdentity = await guest.js("({ id: player.id, self: network.room.selfId, width: canvas.width, camera: camera.x })");
  assert.equal(hostIdentity.id, hostIdentity.self);
  assert.equal(guestIdentity.id, guestIdentity.self);
  assert.notEqual(hostIdentity.id, guestIdentity.id);
  assert.equal(hostIdentity.width, 900);
  assert.equal(guestIdentity.width, 900);
  assert.equal(await guest.js("typeof secondCamera"), "undefined");
  return { hostIdentity, guestIdentity };
}

async function online(host, guest, base) {
  await Promise.all([host.navigate(base), guest.navigate(base)]);
  const coop = await createAndJoin(host, guest, "coop");
  const guestId = coop.guestIdentity.id;
  const starting = await guest.js("player.x");
  await guest.key("ArrowRight", "ArrowRight");
  await wait(260);
  await guest.key("ArrowRight", "ArrowRight", "keyUp");
  await host.until(`players.find(p=>p.id === ${guestId}).x > ${starting + 12}`);
  await guest.until(`player.x > ${starting + 12}`);
  const ammo = await guest.js("player.inventory[player.weapon].loaded");
  const aim = await guest.js(`(() => {
    const r = canvas.getBoundingClientRect();
    return { x: r.left + (player.x - camera.x + 55) * r.width / WIDTH, y: r.top + (player.y - camera.y) * r.height / HEIGHT };
  })()`);
  await guest.clickAt(aim.x, aim.y);
  await host.until(`players.find(p=>p.id === ${guestId}).inventory.glock.loaded === ${ammo - 1}`);
  await host.screenshot("neon-online-coop");
  await guest.screenshot("neon-online-coop-guest");
  await host.tap("Escape", "Escape");
  assert.equal(await host.js("onlineMenu && mode === 'play'"), true);
  await host.click("#back-to-menu");
  await guest.until("mode === 'ready' && network.room?.members.length === 1");
  console.log("Co-op clients synchronized movement and shooting; host left without freezing the server.");

  const ffa = await createAndJoin(host, guest, "ffa");
  assert.ok(ffa.guestIdentity.camera > ffa.hostIdentity.camera + 200, "Each client has its own full viewport camera");
  await host.screenshot("neon-online-arena-host");
  await guest.screenshot("neon-online-arena-guest");
  const ffaGuestId = ffa.guestIdentity.id;
  const startX = await guest.js("player.x");
  const startCamera = await guest.js("camera.x");
  await host.tap("Escape", "Escape");
  await guest.key("KeyA", "a");
  await wait(2100);
  await guest.key("KeyA", "a", "keyUp");
  await host.until(`players.find(p => p.id === ${ffaGuestId}).x < ${startX - 200}`);
  await guest.until(`camera.x < ${startCamera - 30}`);
  assert.equal(await host.js("mode === 'play' && onlineMenu"), true);
  await host.tap("Escape", "Escape");
  await guest.screenshot("neon-online-arena-move");
  console.log("Deathmatch camera followed the guest while the host's local menu was open.");
  await host.key("KeyD", "d");
  await wait(2150);
  await host.key("KeyD", "d", "keyUp");
  await Promise.all([host.key("KeyS", "s"), guest.key("KeyS", "s")]);
  await wait(210);
  await Promise.all([host.key("KeyS", "s", "keyUp"), guest.key("KeyS", "s", "keyUp")]);
  await wait(120);
  const firingPoint = await host.js(`(() => {
    const target = players.find(p => p.id === ${ffaGuestId});
    const r = canvas.getBoundingClientRect();
    return { clear: geometry.clearShot(player,target), x: r.left + (target.x - camera.x) * r.width / WIDTH,
      y: r.top + (target.y - camera.y) * r.height / HEIGHT };
  })()`);
  assert.ok(firingPoint.clear, "Both clients reached an unobstructed PvP firing lane");
  await host.clickAt(firingPoint.x, firingPoint.y);
  await guest.until("player.down && player.health === 0");
  await host.until(`player.kills === 1 && players.find(p => p.id === ${ffaGuestId}).health === 0`);
  await guest.until("!player.down && player.health === 1");
  console.log("A live PvP projectile synchronized death, score and respawn across both browsers.");
  await guest.tap("Escape", "Escape");
  await guest.click("#back-to-menu");
  await host.until("mode === 'ready' && network.room.members.length === 1");
  await host.send("Emulation.setDeviceMetricsOverride", { width: 390, height: 844, deviceScaleFactor: 1, mobile: true });
  await host.send("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 2 });
  await host.js("chooseMatch('coop')");
  await wait(100);
  assert.ok(await host.js("document.documentElement.scrollWidth <= 390 && byId('primary').getBoundingClientRect().bottom <= viewport.getBoundingClientRect().bottom"));
  await host.screenshot("neon-online-mobile");
  assert.deepEqual(host.errors, []);
  assert.deepEqual(guest.errors, []);
}

async function main() {
  const host = await browser(9281);
  await offline(host);
  const guest = await browser(9282);
  const server = createServer();
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  try { await online(host, guest, `http://127.0.0.1:${server.address().port}/`); }
  finally { await server.stop(); }
  console.log("PASS: standalone offline play, all prop sprites, true two-client co-op and deathmatch, local camera and mobile lobby.");
}

main().catch((error) => { console.error(error); process.exitCode = 1; })
  .finally(() => { for (const client of clients) client.close(); });
