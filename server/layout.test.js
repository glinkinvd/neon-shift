"use strict";

const assert = require("node:assert/strict");
const { test } = require("node:test");
const { existsSync, readFileSync } = require("node:fs");
const { join } = require("node:path");
const { GameWorld } = require("../game-world");
const { Geometry, radius, point, neighbors, circleHits } = require("../world-geometry");
const { ZONES, ANNEX_LEFT } = require("../expanded-zones");
const { ARENA_ZONE, LevelLayout } = require("../level-features");

const maps = [...ZONES, ARENA_ZONE];
const profiles = [1, 2, 3, 4].map(id => ({ id }));

// Follow real navigation links and check the intervening movement too.
// Closed doors and glass are handled separately by the breach test.
function reachable(geometry, start) {
  const { open, links } = geometry.navigation;
  const root = geometry.cellOf(point(start));
  assert.ok(open[root], `Spawn off grid in ${geometry.zone.name}`);
  const seen = new Set([root]);
  for (const cell of seen) {
    const from = geometry.cellPoint(cell);
    for (const next of links[cell]) {
      if (!seen.has(next) && geometry.canMoveDirect(from, geometry.cellPoint(next))) seen.add(next);
    }
  }
  assert.equal(seen.size, open.reduce((n, value) => n + value, 0), `Isolated floor in ${geometry.zone.name}`);
  return ([x, y, label = "target"]) => {
    const cell = geometry.cellOf({ x, y });
    const where = `${geometry.zone.name} ${label} at ${x},${y}`;
    assert.ok(!geometry.isSolid(x, y, radius, true), where);
    assert.ok([cell, ...neighbors(cell)].some(c => seen.has(c)
      && geometry.canMoveDirect(geometry.cellPoint(c), { x, y })), where);
  };
}

for (const [index, zone] of maps.entries()) {
  const mode = zone === ARENA_ZONE ? "ffa" : "coop";
  test(`${zone.name} connects every room, approach, spawn, pickup and objective`, () => {
    const world = new GameWorld(mode, profiles, index);
    const geometry = new Geometry(zone);
    const check = reachable(geometry, zone.start);
    for (const actor of [...world.players, ...world.guards, ...world.pickups, ...world.spawns, world.exit]) {
      assert.ok(!geometry.isSolid(actor.x, actor.y), `Occupied spawn at ${actor.x},${actor.y}`);
      check([actor.x, actor.y, actor.id]);
    }
    for (const guard of world.guards) assert.equal(world.ai.perceive(guard), null, "Exposed player spawn");
    for (const [kind, ...mark] of zone.markings) if (kind === "label") check(mark);
    for (const [x, y, w, h] of zone.lanes) {
      assert.ok(Math.min(w, h) >= radius * 4);
      check([x + w / 2, y + h / 2, "lane"]);
    }
    for (const [x, y, w, h] of zone.passages) {
      assert.ok(Math.max(w, h) >= radius * 4);
      for (const side of [-1, 1]) {
        const dx = w > h ? 0 : side * (w / 2 + 23);
        const dy = w > h ? side * (h / 2 + 23) : 0;
        check([x + w / 2 + dx, y + h / 2 + dy, "approach"]);
      }
    }
  });

  test(`${zone.name} allows a breach and a full crossing from either side of every opening`, () => {
    const world = new GameWorld(mode, profiles, index);
    const { geometry } = world;
    const initial = world.snapshot().fixtures;
    for (const [x, y, w, h, kind] of zone.passages) {
      const horizontal = w > h;
      const length = horizontal ? w : h;
      const depth = horizontal ? h : w;
      for (const sign of [-1, 1]) {
        geometry.applyFixtures(initial);
        const entry = horizontal ? { x: x + w / 2, y: y + h / 2 - sign * (h / 2 + 24) }
          : { x: x + w / 2 - sign * (w / 2 + 24), y: y + h / 2 };
        const dx = horizontal ? 0 : sign;
        const dy = horizontal ? sign : 0;
        const where = `${kind ?? "opening"} at ${x},${y} from ${sign}`;
        assert.ok(!geometry.isSolid(entry.x, entry.y), where);
        if (kind) {
          assert.ok(geometry.isSolid(x + w / 2, y + h / 2), where);
          world.kick(entry, Math.atan2(dy, dx), 66);
        }
        // Check a center crossing and the edges of the usable width.
        const offset = length / 2 - radius - 2;
        for (const across of [-offset, 0, offset]) {
          const actor = { x: entry.x + (horizontal ? across : 0), y: entry.y + (horizontal ? 0 : across), steps: 0 };
          for (let step = 0; step < depth + 48; step++) {
            geometry.move(actor, dx, dy, 0);
          }
          assert.equal((actor.x - entry.x) * dx + (actor.y - entry.y) * dy, depth + 48, where);
        }
      }
    }
  });
}

test("each wing and annex can be flanked when one connection is cut off", () => {
  for (const zone of ZONES) {
    const connections = zone.passages.filter(([x, y]) => x === 843 || y === 460 || x === ANNEX_LEFT);
    assert.equal(connections.length, 6);
    for (const passage of connections) {
      const walls = [...zone.walls, passage.slice(0, 4)];
      const check = reachable(new Geometry({ ...zone, walls }), zone.start);
      check(zone.exit);
      for (const [kind, ...mark] of zone.markings) if (kind === "label") check(mark);
    }
  }
});

test("assembly rejects obstructed approaches, lanes and objectives even when a detour exists", () => {
  const zone = ZONES[0];
  const [x, y, , h] = zone.passages[0];
  const [left, top] = zone.lanes[0];
  for (const [px, py] of [[x, y - 38], [x, y + h + 26], [left + 35, top + 8], zone.exit, zone.start, zone.supplies[0]]) {
    const props = [...zone.props, ["crate", px, py, 12, 12]];
    assert.throws(() => LevelLayout.finish({ ...zone, props }), /obstructed/);
  }
});

test("directional furniture has a clear front or a chair facing its own workstation", () => {
  const fronts = new Set(["sofa", "lounge", "bar", "kitchen", "workbench", "rack", "display",
    "laundry", "bed", "vending", "arcade", "sink", "toilet", "desk", "console", "chair"]);
  const vectors = { n: [0, -1], s: [0, 1], e: [1, 0], w: [-1, 0] };
  for (const zone of maps) {
    const geometry = new Geometry(zone, false);
    for (const prop of zone.props) {
      const [kind, x, y, w, h, face = "s"] = prop;
      if (!fronts.has(kind)) continue;
      const [dx, dy] = vectors[face];
      const px = x + w / 2 + dx * (w / 2 + 14);
      const py = y + h / 2 + dy * (h / 2 + 14);
      const adjacent = zone.props.filter(other => other !== prop && circleHits(px, py, radius, other.slice(1, 5)));
      const where = `${zone.name} ${prop}`;
      if (kind === "chair") {
        assert.ok(adjacent.some(([type, , , , , side]) => ["desk", "console"].includes(type)
          && vectors[side][0] === -dx && vectors[side][1] === -dy), where);
      } else if (kind === "desk" || (kind === "console" && adjacent.length)) {
        assert.ok(adjacent.some(([type]) => type === "chair"), where);
      } else assert.ok(!geometry.isSolid(px, py), where);
    }
  }
});

const godotLevels = join(__dirname, "../godot/data/zones.gd");
test("the three Godot sectors retain the same furniture clearances and navigable objectives", {
  skip: !existsSync(godotLevels) && "Optional comparison requires the godot branch in ./godot",
}, () => {
  // Godot stores literal level dictionaries, with its own closed outer walls and exits.
  const source = readFileSync(godotLevels, "utf8");
  const levels = JSON.parse(source.split("const LEVELS = ")[1]);
  const cores = require("../zones");
  const edge = [[43, 36, 814, 13], [43, 460, 814, 14], [43, 49, 13, 411], [843, 49, 14, 411]];
  assert.equal(levels.length, 3);
  for (const [index, level] of levels.entries()) {
    const core = cores[index];
    assert.deepEqual(level.props, core.props);
    const zone = LevelLayout.finish({ ...level, walls: [...edge, ...level.walls], bounds: { left: 56, top: 49, right: 843, bottom: 460 },
      markings: [], passages: core.passages.map(rect => rect.slice(0, 4)), lanes: core.lanes });
    const check = reachable(new Geometry(zone), zone.start);
    for (const target of [level.exit, ...level.guards, ...level.supplies]) check(target);
    for (const [kind, ...mark] of core.markings) if (kind === "label") check(mark);
  }
});
