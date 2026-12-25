"use strict";

const assert = require("node:assert/strict");
const { test } = require("node:test");
const { GameWorld, killLimit } = require("../game-world");
const { ZONES } = require("../expanded-zones");
const { createServer } = require("./index");
const { SnapshotInterpolator } = require("../network-manager");
const { dist, neighbors, direction, turn, lineIntersects } = require("../world-geometry");

const profiles = [1, 2, 3, 4].map((id) => ({ id, name: `Player ${id}`, skin: ["courier", "ember", "frost", "ultraviolet"][id - 1] }));
const tick = (world, n = 1) => { for (let i = 0; i < n; i++) world.tick(1 / 60); };

test("all enlarged campaign rooms, spawns and enemies are reachable with four players", () => {
  for (let index = 0; index < ZONES.length; index++) {
    const world = new GameWorld("coop", profiles, index);
    const { geometry } = world;
    const { navigation } = geometry;
    let root = geometry.cellOf(world.players[0]);
    if (!navigation.open[root]) root = navigation.links[root][0];
    const seen = new Set([root]);
    const queue = [root];
    for (let i = 0; i < queue.length; i++) {
      for (const cell of navigation.links[queue[i]]) if (!seen.has(cell)) {
        seen.add(cell);
        queue.push(cell);
      }
    }
    for (const actor of [...world.players, ...world.guards, ...world.pickups, world.exit]) {
      assert.equal(geometry.isSolid(actor.x, actor.y), false, world.zone.name);
      const cell = geometry.cellOf(actor);
      assert.ok(seen.has(cell) || neighbors(cell).some((other) => seen.has(other)), world.zone.name);
    }
  }
});

test("the complete campaign remains traversable with actual movement and breaches", () => {
  const world = new GameWorld("single", profiles.slice(0, 1));
  const dt = 1 / 60;
  const breaches = [];
  function walkTo(goal) {
    const { geometry, epoch } = world;
    const actor = world.players[0];
    const { open, links } = geometry.navigation;
    let root = geometry.cellOf(actor);
    let destination = geometry.cellOf(goal);
    if (!open[root]) root = links[root][0];
    if (!open[destination]) destination = links[destination][0];
    const previous = new Int32Array(open.length).fill(-1);
    const queue = [root];
    previous[root] = root;
    for (let i = 0; i < queue.length && previous[destination] < 0; i++) {
      for (const cell of links[queue[i]]) if (previous[cell] < 0) {
        previous[cell] = queue[i];
        queue.push(cell);
      }
    }
    assert.ok(previous[destination] >= 0);
    const route = [goal];
    for (let cell = destination; cell !== root; cell = previous[cell]) route.push(geometry.cellPoint(cell));
    route.push(geometry.cellPoint(root));
    route.reverse();
    for (const point of route) {
      for (let step = 0; dist(actor, point) > .3; step++) {
        if (world.epoch !== epoch || world.mode === "done") return;
        assert.ok(step < 180, `Blocked in sector ${world.stage} at ${actor.x},${actor.y}`);
        const angle = direction(actor, point);
        const pace = Math.min(1, dist(actor, point) / (214 * dt));
        const ahead = { x: point.x + Math.cos(angle) * 18, y: point.y + Math.sin(angle) * 18 };
        const kick = actor.cooldown <= 0 && geometry.fixtures.some((fixture) => !fixture.broken && lineIntersects(actor, ahead, fixture.rect));
        world.setInput(actor.id, { x: Math.cos(angle) * pace, y: Math.sin(angle) * pace, aim: angle, actions: kick ? [{ type: "strike" }] : [] });
        tick(world);
      }
    }
  }
  for (let index = 0; index < ZONES.length; index++) {
    assert.equal(world.stage, index);
    for (const guard of world.guards) guard.off = true;
    world.remaining = 1;
    for (const [left, top] of [[0, 0], [840, 0], [0, 462], [840, 462], [1683, 0]]) {
      const target = world.guards.find((guard) => guard.x > left + 56 && guard.x < left + 843 && guard.y > top + 49 && guard.y < top + 460);
      assert.ok(target, `Missing area in sector ${index}`);
      walkTo({ x: target.x, y: target.y });
    }
    breaches.push(world.geometry.fixtures.filter((fixture) => fixture.broken).length);
    world.remaining = 0;
    walkTo(world.exit);
    if (index === ZONES.length - 1) assert.equal(world.mode, "done");
    else assert.equal(world.stage, index + 1);
  }
  assert.ok(breaches.every((count) => count > 0));
});

test("shared guard AI retains vision, hearing, forward-only walking and tactical cover", () => {
  const world = new GameWorld("single", profiles.slice(0, 1));
  const guard = world.guards[0];
  const player = world.players[0];
  Object.assign(guard, { x: 170, y: 230, angle: 0 });
  Object.assign(player, { x: 215, y: 230 });
  assert.equal(world.ai.perceive(guard), player);
  player.x = 110;
  assert.equal(world.ai.perceive(guard), null);
  Object.assign(player, { x: 170, y: 176 });
  assert.equal(world.geometry.canSee(guard, player), false);
  world.ai.hear(player, 500);
  assert.equal(guard.state, "Investigate");
  let moved = 0;
  for (let i = 0; i < 80; i++) {
    const old = { x: guard.x, y: guard.y };
    world.ai.walk(guard, { x: 122, y: 230 }, 1 / 60, 85);
    if (dist(old, guard) > .05) {
      moved++;
      assert.ok(Math.abs(turn(guard.angle, direction(old, guard))) < Math.PI / 2);
    }
  }
  assert.ok(moved > 0);
  const shooter = world.guards.find((item) => item.weapon && item.index % 3 === 1);
  let cover = false, flank = false;
  for (let y = 90; y < 430 && (!cover || !flank); y += 14) {
    for (let x = 90; x < 820 && (!cover || !flank); x += 14) {
      if (world.geometry.isSolid(x, y)) continue;
      Object.assign(shooter, { x, y });
      for (let angle = 0; angle < Math.PI * 2; angle += Math.PI / 4) {
        const target = { x: x + Math.cos(angle) * 112, y: y + Math.sin(angle) * 112 };
        if (world.geometry.isSolid(target.x, target.y) || !world.geometry.clearShot(shooter, target)) continue;
        if (!cover) cover = Boolean(world.ai.findCover(shooter, target));
        if (!flank) flank = world.ai.flank(shooter, target) !== target;
      }
    }
  }
  assert.ok(cover && flank);
});

test("shared combat, glass, door stuns, co-op revive and sector advancement", () => {
  const world = new GameWorld("coop", profiles.slice(0, 2));
  const [a, b] = world.players;
  const guard = world.guards[0];
  Object.assign(a, { x: 130, y: 230, angle: 0 });
  Object.assign(b, { x: 160, y: 230, angle: 0 });
  Object.assign(guard, { x: 205, y: 230 });
  world.setInput(b.id, { aim: 0, actions: [{ type: "fire" }] });
  tick(world, 10);
  assert.equal(guard.off, true);
  assert.equal(b.inventory.glock.loaded, 9);
  assert.equal(a.health, 1);
  assert.ok(world.drainEvents().some((event) => event.type === "guardDown"));
  const glass = world.geometry.fixtures.find((fixture) => fixture.kind === "glass");
  assert.ok(world.hitFixture(glass, 0, false));
  assert.equal(glass.broken, true);
  const door = world.geometry.fixtures.find((fixture) => fixture.kind === "door");
  const watcher = world.guards[1];
  watcher.x = door.x;
  watcher.y = door.y + 20;
  assert.ok(world.hitFixture(door, 0, true));
  assert.ok(watcher.stunned > 1);
  assert.equal(world.geometry.isSolid(door.x, door.y, 1), false);
  Object.assign(a, { x: 130, y: 230 });
  Object.assign(b, { x: 160, y: 230 });
  world.damagePlayer(b, watcher, 0);
  assert.equal(b.health, 0);
  for (let i = 0; i < 80; i++) {
    world.setInput(a.id, { revive: true });
    tick(world);
  }
  assert.equal(b.health, 1);
  for (const enemy of world.guards) enemy.off = true;
  world.remaining = 0;
  Object.assign(a, world.exit);
  Object.assign(b, world.exit);
  world.hitStop = 0;
  tick(world);
  assert.equal(world.stage, 1);
  assert.equal(world.players.length, 2);
});

test("authoritative deathmatch enforces hits, weapon pickups, respawns and the kill limit", () => {
  const world = new GameWorld("ffa", profiles);
  const [a, b] = world.players;
  const spawn = world.spawns.find((item) => item.id === "mossberg");
  Object.assign(a, { x: spawn.x, y: spawn.y });
  tick(world);
  assert.equal(a.weapon, "mossberg");
  assert.equal(a.inventory.mossberg.loaded, 5);
  assert.ok(spawn.timer > 0);
  Object.assign(a, { x: 130, y: 360, cooldown: 0, angle: 0 });
  Object.assign(b, { x: 190, y: 360 });
  world.setInput(a.id, { aim: 0, actions: [{ type: "fire" }] });
  tick(world, 10);
  assert.equal(b.health, 0);
  assert.equal(a.kills, 1);
  tick(world, 140);
  assert.equal(b.health, 1);
  assert.ok(!world.geometry.isSolid(b.x, b.y));
  for (let i = 1; i < killLimit; i++) {
    b.invulnerable = 0;
    world.damagePlayer(b, a, 0);
    if (i < killLimit - 1) tick(world, 140);
  }
  assert.equal(world.winner, a.id);
  assert.equal(world.mode, "done");
  assert.equal(a.kills, killLimit);
});

test("interpolated positions take the shortest angle path and never slide across respawns", () => {
  const smooth = new SnapshotInterpolator();
  const state = (clock, x, angle, down = false) => ({
    kind: "ffa", epoch: 1, clock, players: [{ id: 1, x, y: 10, angle, steps: angle, down }], guards: [], shots: [],
  });
  smooth.push(state(1, 10, Math.PI - .1), 1000);
  smooth.push(state(1.05, 30, -Math.PI + .1), 1050);
  const middle = smooth.sample(1090).players[0];
  assert.ok(middle.x > 10 && middle.x < 30);
  assert.ok(Math.abs(middle.angle) > 3);
  smooth.push(state(1.1, 600, 0, true), 1100);
  assert.equal(smooth.sample(1105).players[0].x, 600);
});

async function connect(url) {
  const socket = new WebSocket(url);
  const messages = [];
  socket.addEventListener("message", (event) => {
    messages.push(JSON.parse(event.data));
    if (messages.length > 300) messages.shift();
  });
  await new Promise((resolve, reject) => {
    socket.addEventListener("open", resolve, { once: true });
    socket.addEventListener("error", reject, { once: true });
  });
  return {
    socket, send: (msg) => socket.send(JSON.stringify(msg)),
    async wait(predicate) {
      const end = Date.now() + 3000;
      while (Date.now() < end) {
        const index = messages.findIndex(predicate);
        if (index >= 0) return messages.splice(index, 1)[0];
        await new Promise((resolve) => setTimeout(resolve, 12));
      }
      throw new Error("Missing network message: " + predicate);
    },
  };
}

test("separate WebSocket clients join by code, synchronize snapshots and actions, and survive host departure", async () => {
  const server = createServer();
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const base = `ws://127.0.0.1:${server.address().port}/ws`;
  const connections = [];
  try {
    const [host, guest, third] = await Promise.all([connect(base), connect(base), connect(base)]);
    connections.push(host, guest, third);
    host.send({ type: "create", kind: "ffa", name: "One", skin: "courier" });
    const room = await host.wait((m) => m.type === "room");
    guest.send({ type: "join", code: room.code, name: "Two", skin: "frost" });
    third.send({ type: "join", code: room.code, name: "Three", skin: "ember" });
    const [guestRoom, thirdRoom] = await Promise.all([
      guest.wait((m) => m.type === "room" && m.members.length === 3),
      third.wait((m) => m.type === "room" && m.members.length === 3),
    ]);
    assert.notEqual(guestRoom.selfId, thirdRoom.selfId);
    host.send({ type: "start" });
    const start = await guest.wait((m) => m.type === "snapshot" && m.state.players.length === 3);
    const self = start.state.players.find((actor) => actor.id === guestRoom.selfId);
    guest.send({ type: "input", round: start.round, seq: 1, x: -1, y: 0, aim: Math.PI, actions: [{ type: "fire" }] });
    const moved = await host.wait((m) => m.type === "snapshot" && m.state.players.some((actor) => actor.id === self.id && actor.x < self.x - 12));
    const remote = moved.state.players.find((actor) => actor.id === self.id);
    assert.equal(remote.inventory.glock.loaded, 9);
    assert.equal(remote.angle, Math.PI);
    assert.equal(remote.health, 1);
    const event = await third.wait((m) => m.type === "snapshot" && m.events.some((event) => event.type === "fire" && event.id === self.id));
    assert.equal(event.events.find((event) => event.type === "fire").weapon, "glock");
    host.socket.close();
    const continued = await guest.wait((m) => m.type === "room" && m.members.length === 2 && m.playing);
    assert.equal(continued.playing, true);
    assert.equal(continued.hostId, Math.min(guestRoom.selfId, thirdRoom.selfId));
    await third.wait((m) => m.type === "snapshot" && m.state.players.length === 2);
    third.socket.close();
    const lobby = await guest.wait((m) => m.type === "room" && m.members.length === 1 && m.notice);
    assert.equal(lobby.playing, false);
  } finally {
    for (const connection of connections) connection.socket.close();
    await server.stop();
  }
});
