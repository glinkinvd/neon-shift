"use strict";

// Shared by the browser's standalone game and each authoritative server room.
const NeonGeometry = (() => {
  const dimensions = typeof module !== "undefined" && module.exports
    ? require("./expanded-zones") : { WORLD_WIDTH, WORLD_HEIGHT, WORLD_FACE };
  const { WORLD_WIDTH: width, WORLD_HEIGHT: height, WORLD_FACE: face } = dimensions;
  const radius = 10;
  const cellSize = 14;
  const cols = Math.ceil(width / cellSize);
  const rows = Math.ceil(height / cellSize);
  const cells = cols * rows;
  const binSize = 112;
  const binCols = Math.ceil(width / binSize);
  const binRows = Math.ceil(height / binSize);
  const clamp = (n, low, high) => Math.min(high, Math.max(low, n));
  const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
  const turn = (a, b) => Math.atan2(Math.sin(b - a), Math.cos(b - a));
  const direction = (from, to) => Math.atan2(to.y - from.y, to.x - from.x);
  const point = ([x, y]) => ({ x, y });

  function circleHits(x, y, r, [left, top, w, h]) {
    const dx = x - clamp(x, left, left + w);
    const dy = y - clamp(y, top, top + h);
    return dx * dx + dy * dy < r * r;
  }

  function lineIntersects(a, b, [x, y, w, h]) {
    let low = 0;
    let high = 1;
    for (const [origin, delta, min, max] of [[a.x, b.x - a.x, x, x + w], [a.y, b.y - a.y, y, y + h]]) {
      if (delta === 0) {
        if (origin < min || origin > max) return false;
        continue;
      }
      const first = (min - origin) / delta;
      const second = (max - origin) / delta;
      low = Math.max(low, Math.min(first, second));
      high = Math.min(high, Math.max(first, second));
      if (low > high) return false;
    }
    return true;
  }

  function neighbors(cell) {
    const column = cell % cols;
    const result = [];
    if (cell >= cols) result.push(cell - cols);
    if (cell < cells - cols) result.push(cell + cols);
    if (column > 0) result.push(cell - 1);
    if (column < cols - 1) result.push(cell + 1);
    return result;
  }

  class Geometry {
    constructor(zone, pathfinding = true) {
      this.zone = zone;
      this.bounds = zone.bounds ?? face;
      this.fixtures = (zone.fixtures ?? []).map(({ kind, rect }, id) => ({
        id, kind, rect: [...rect], x: rect[0] + rect[2] / 2, y: rect[1] + rect[3] / 2,
        broken: false, health: kind === "glass" ? 1 : 2,
      }));
      this.byRect = new Map(this.fixtures.map((fixture) => [fixture.rect, fixture]));
      this.staticObstacles = [...zone.walls, ...zone.props.map((prop) => prop.slice(1, 5))];
      this.refresh();
      if (pathfinding) this.navigation = this.buildNavigation();
    }

    refresh() {
      this.obstacles = [...this.staticObstacles, ...this.fixtures.filter((fixture) => !fixture.broken).map((fixture) => fixture.rect)];
      const bins = Array.from({ length: binCols * binRows }, () => []);
      for (const rect of this.obstacles) {
        const [x, y, w, h] = rect;
        for (let row = Math.max(0, Math.floor(y / binSize)); row <= Math.min(binRows - 1, Math.floor((y + h) / binSize)); row++) {
          for (let col = Math.max(0, Math.floor(x / binSize)); col <= Math.min(binCols - 1, Math.floor((x + w) / binSize)); col++) {
            bins[row * binCols + col].push(rect);
          }
        }
      }
      this.bins = bins;
    }

    applyFixtures(states) {
      let changed = false;
      for (const state of states) {
        const fixture = this.fixtures[state.id];
        if (!fixture) continue;
        changed ||= fixture.broken !== state.broken;
        fixture.broken = state.broken;
        fixture.health = state.health;
      }
      if (changed) this.refresh();
    }

    isSolid(x, y, r = radius, ignoreFixtures = false) {
      if (x < 0 || y < 0 || x >= width || y >= height) return true;
      const firstRow = Math.max(0, Math.floor((y - r) / binSize));
      const lastRow = Math.min(binRows - 1, Math.floor((y + r) / binSize));
      const firstColumn = Math.max(0, Math.floor((x - r) / binSize));
      const lastColumn = Math.min(binCols - 1, Math.floor((x + r) / binSize));
      for (let row = firstRow; row <= lastRow; row++) {
        for (let col = firstColumn; col <= lastColumn; col++) {
          for (const obstacle of this.bins[row * binCols + col]) {
            if (ignoreFixtures && this.byRect.has(obstacle)) continue;
            if (circleHits(x, y, r, obstacle)) return true;
          }
        }
      }
      return false;
    }

    obstaclesAlong(a, b) {
      const result = new Set();
      const firstColumn = Math.max(0, Math.floor(Math.min(a.x, b.x) / binSize));
      const lastColumn = Math.min(binCols - 1, Math.floor(Math.max(a.x, b.x) / binSize));
      const firstRow = Math.max(0, Math.floor(Math.min(a.y, b.y) / binSize));
      const lastRow = Math.min(binRows - 1, Math.floor(Math.max(a.y, b.y) / binSize));
      for (let row = firstRow; row <= lastRow; row++) {
        for (let col = firstColumn; col <= lastColumn; col++) {
          for (const rect of this.bins[row * binCols + col]) result.add(rect);
        }
      }
      return [...result];
    }

    canSee(a, b, ignored = null) {
      return !this.obstaclesAlong(a, b).some((rect) => rect !== ignored && this.byRect.get(rect)?.kind !== "glass" && lineIntersects(a, b, rect));
    }

    clearShot(a, b) {
      return !this.obstaclesAlong(a, b).some((rect) => lineIntersects(a, b, rect));
    }

    canMoveDirect(a, b) {
      const steps = Math.max(1, Math.ceil(dist(a, b) / 7));
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        if (this.isSolid(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, radius, true)) return false;
      }
      return true;
    }

    move(actor, dx, dy, clock) {
      const { x, y } = actor;
      if (!this.isSolid(actor.x + dx, actor.y)) actor.x += dx;
      if (!this.isSolid(actor.x, actor.y + dy)) actor.y += dy;
      const traveled = Math.hypot(actor.x - x, actor.y - y);
      if (traveled > .05) {
        actor.steps = (actor.steps + traveled / 48 * Math.PI * 2) % (Math.PI * 2);
        actor.stepUntil = clock + .10;
        actor.stepAngle = Math.atan2(actor.y - y, actor.x - x);
      }
    }

    cellOf(actor) {
      return Math.floor(actor.y / cellSize) * cols + Math.floor(actor.x / cellSize);
    }

    cellPoint(cell) {
      return { x: (cell % cols + .5) * cellSize, y: (Math.floor(cell / cols) + .5) * cellSize };
    }

    buildNavigation() {
      const open = new Uint8Array(cells);
      const { left, top, right, bottom } = this.bounds;
      for (let cell = 0; cell < cells; cell++) {
        const { x, y } = this.cellPoint(cell);
        open[cell] = Number(x >= left && x < right && y >= top && y < bottom && !this.isSolid(x, y, radius, true));
      }
      const links = Array.from({ length: cells }, (_, cell) => neighbors(cell).filter((neighbor) => open[neighbor]));
      return { open, links };
    }
  }

  return { Geometry, radius, cells, clamp, dist, turn, direction, point, circleHits, lineIntersects, neighbors };
})();

if (typeof module !== "undefined" && module.exports) module.exports = NeonGeometry;
