"use strict";

const LevelLayout = (() => {
  // Props retain their world-space collision bounds. The optional last field
  // says which way the front faces, with south as the native sprite pose.
  function row(kind, x, y, w, h, count, gap, face = "s") {
    return Array.from({ length: count }, (_, i) => [kind, x + i * (w + gap), y, w, h, face]);
  }

  function station(kind, x, y, w, h, face, seats = 1) {
    const horizontal = face === "n" || face === "s";
    const opposite = { n: "s", s: "n", w: "e", e: "w" };
    const props = [[kind, x, y, w, h, face]];
    for (let i = 0; i < seats; i++) {
      const offset = Math.round((i + .5) * (horizontal ? w : h) / seats) - 9;
      const cx = horizontal ? offset : face === "e" ? w + 3 : -21;
      const cy = horizontal ? (face === "s" ? h + 3 : -21) : offset;
      props.push(["chair", x + cx, y + cy, 18, 18, opposite[face]]);
    }
    return props;
  }

  // Reserve the entire cut through the wall and two player diameters on
  // either side. An open passage has exactly the same footprint as a door.
  function approach([x, y, w, h]) {
    return w > h ? [x, y - 40, w, h + 80] : [x - 40, y, w + 80, h];
  }

  function overlaps([x, y, w, h], [a, b, c, d]) {
    return x < a + c && a < x + w && y < b + d && b < y + h;
  }

  function finish(zone) {
    // Validate once, after all wings have been shifted into world space.
    // Never silently drop a cover object or move it into a neighboring room.
    const solids = [...zone.walls];
    for (const prop of zone.props) {
      const rect = prop.slice(1, 5);
      if (solids.some(other => overlaps(rect, other))) throw new Error(`${zone.name}: overlapping ${prop}`);
      solids.push(rect);
    }
    function reserve(rect) {
      const blocked = solids.find(other => overlaps(rect, other));
      if (blocked) throw new Error(`${zone.name}: route ${rect} obstructed by ${blocked}`);
    }
    const fixtures = [];
    const markings = [...zone.markings];
    for (const [x, y, w, h, kind, thickness = 5] of zone.passages) {
      if (Math.max(w, h) < 40) throw new Error(`${zone.name}: narrow opening at ${x},${y}`);
      reserve(approach([x, y, w, h]));
      markings.push(["threshold", x, y, w, h]);
      if (!kind) continue;
      const offset = Math.floor((Math.min(w, h) - thickness) / 2);
      const rect = w > h ? [x, y + offset, w, thickness] : [x + offset, y, thickness, h];
      fixtures.push({ kind, rect });
    }
    for (const lane of zone.lanes) reserve(lane);
    // A breach may be required along a route, never at a spawn or pickup.
    solids.push(...fixtures.map(item => item.rect));
    for (const [x, y] of zone.playerSpawns ?? [zone.start, zone.exit]) reserve([x - 30, y - 30, 60, 60]);
    for (const [x, y] of [...zone.guards, ...zone.supplies, ...(zone.weaponSpawns ?? [])]) {
      reserve([x - 12, y - 12, 24, 24]);
    }
    return { ...zone, markings, fixtures };
  }

  return { row, station, finish };
})();

function drawLevelFixtures(g, items) {
  for (const item of items) {
    const [x, y, w, h] = item.rect;
    const horizontal = w > h;
    const length = horizontal ? w : h;
    const thickness = horizontal ? h : w;
    g.save();
    g.translate(x, y);
    if (!horizontal) {
      g.translate(thickness, 0);
      g.rotate(Math.PI / 2);
    }
    const glass = item.kind === "glass";
    // The jambs remain visible when the opening is walkable.
    box(g, "#171c26", -3, -3, 9, thickness + 6);
    box(g, "#a4a7ae", -1, -2, 4, thickness + 4);
    box(g, "#171c26", length - 6, -3, 9, thickness + 6);
    box(g, "#a4a7ae", length - 3, -2, 4, thickness + 4);
    if (!item.broken) {
      box(g, "#151a23", 3, -1, length - 6, thickness + 2);
      box(g, glass ? "#377e93" : "#986b48", 3, 0, length - 6, thickness);
      box(g, glass ? "#c2f4ff" : "#e4ad75", 4, 0, length - 8, 1);
      if (glass) {
        for (let px = 7; px < length - 7; px += 12) line(g, "#b0e8efb0", px, thickness - 1, px + 7, 0);
      } else {
        box(g, "#f6d885", length - 10, 1, 5, Math.max(2, thickness - 2));
        box(g, "#553a38", 8, thickness - 1, length - 18, 1);
      }
    } else {
      box(g, glass ? "#4c899690" : "#795149ac", 5, 0, 5, thickness);
      box(g, glass ? "#4c899690" : "#795149ac", length - 10, 0, 5, thickness);
    }
    g.restore();
  }
}
const ARENA_ZONE = LevelLayout.finish({
  name: "Промзона · Арена", brief: "Первый до пяти побед. Оружие появляется на площадках.",
  base: "#29233d", start: [116, 360], exit: [1084, 360], titles: { nw: "АРЕНА" },
  viewWidth: 1200, viewHeight: 720,
  playerSpawns: [[116, 360], [1084, 360], [600, 100], [600, 620]],
  bounds: { left: 56, top: 49, right: 1143, bottom: 670 },
  floor: [[56, 49, 1087, 621, "#302d41", "concrete"], [503, 228, 194, 266, "#4a3150", "carpet"]],
  walls: [[43, 36, 1114, 13], [43, 670, 1114, 14], [43, 49, 13, 621], [1143, 49, 14, 621],
    [300, 49, 15, 191], [300, 480, 15, 190], [885, 49, 15, 191], [885, 480, 15, 190],
    [503, 244, 15, 89], [682, 387, 15, 89]],
  props: [["crate", 244, 154, 48, 48], ["crate", 244, 518, 48, 48],
    ["crate", 908, 154, 48, 48], ["crate", 908, 518, 48, 48],
    ["rack", 535, 144, 130, 30], ["rack", 535, 546, 130, 30, "n"],
    ["workbench", 551, 337, 98, 46], ["rack", 462, 249, 32, 78, "w"], ["rack", 706, 393, 32, 78, "e"],
    ...LevelLayout.station("desk", 323, 496, 28, 76, "e"), ...LevelLayout.station("desk", 849, 148, 28, 76, "w")],
  markings: [["runner", 355, 340, 90, 40, "#875073"], ["runner", 755, 340, 90, 40, "#875073"],
    ["neon", 600, 212, "НЕОНОВАЯ АРЕНА", "#e685b7"], ["hazard", 56, 355, 35, 12], ["hazard", 1108, 355, 35, 12]],
  lights: [[120, 88, "#e65da7"], [120, 632, "#e65da7"], [1080, 88, "#66ddee"], [1080, 632, "#66ddee"], [600, 220, "#d36cfa"]],
  guards: [], supplies: [],
  passages: [[300, 240, 15, 55, "glass", 15], [885, 425, 15, 55, "glass", 15], [300, 295, 15, 185], [885, 240, 15, 185]],
  lanes: [[56, 334, 495, 52], [649, 334, 494, 52], [375, 60, 72, 600], [753, 60, 72, 600]],
  weaponSpawns: [[400, 155, "mossberg"], [800, 565, "mossberg"], [400, 565, "p90"], [800, 155, "p90"], [600, 420, "glock"]],
});

if (typeof module !== "undefined" && module.exports) module.exports = { LevelLayout, ARENA_ZONE };
