"use strict";

function box(g, color, x, y, w, h) {
  g.fillStyle = color;
  g.fillRect(x, y, w, h);
}

function line(g, color, x1, y1, x2, y2, width = 1) {
  g.strokeStyle = color;
  g.lineWidth = width;
  g.beginPath();
  g.moveTo(x1, y1);
  g.lineTo(x2, y2);
  g.stroke();
}

function glow(g, x, y, radius, color) {
  const gradient = g.createRadialGradient(x, y, 0, x, y, radius);
  gradient.addColorStop(0, color);
  gradient.addColorStop(1, "#0000");
  box(g, gradient, x - radius, y - radius, radius * 2, radius * 2);
}

function floorTiles(g, x, y, w, h, color, pattern = "tile") {
  const tone = /^#[0-9a-f]{6}$/i.test(color) ? "#" + [38, 40, 47].map((neutral, index) => {
    const channel = parseInt(color.slice(1 + index * 2, 3 + index * 2), 16);
    return Math.round(channel * .63 + neutral * .37).toString(16).padStart(2, "0");
  }).join("") : color;
  box(g, tone, x, y, w, h);
  g.save();
  g.beginPath();
  g.rect(x, y, w, h);
  g.clip();
  const step = pattern === "concrete" ? 32 : pattern === "carpet" ? 24 : 20;
  for (let py = y; py < y + h; py += step) {
    for (let px = x; px < x + w; px += step) {
      if (((px - x + py - y) / step) % 2 < 1) box(g, "#0000000c", px, py, step, step);
      box(g, "#dfd9d90a", px + 1, py + 1, step - 2, 1);
      box(g, "#00000015", px, py + step - 1, step, 1);
      if (pattern === "carpet") {
        box(g, "#edb6c60e", px + 8, py + 7, 2, 4);
        box(g, "#edb6c60e", px + 7, py + 8, 4, 2);
      }
    }
  }
  g.restore();
}

function drawWall(g, [x, y, w, h]) {
  box(g, "#11151dbb", x + 3, y + 4, w + 2, h + 2);
  box(g, "#1c232b", x, y, w, h);
  box(g, "#5e6876", x + 1, y + 1, w - 2, h - 2);
  box(g, "#a2aab4", x + 1, y + 1, w - 2, 2);
  box(g, "#7f8a96", x + 1, y + 3, 2, h - 5);
  box(g, "#36424e", x + 2, y + h - 4, w - 4, 3);
  box(g, "#323c49", x + w - 4, y + 3, 3, h - 6);
  if (w >= h) {
    for (let px = x + 27; px < x + w - 9; px += 44) box(g, "#454f5e", px, y + 4, 1, Math.max(1, h - 8));
  } else {
    for (let py = y + 27; py < y + h - 9; py += 44) box(g, "#454f5e", x + 4, py, Math.max(1, w - 8), 1);
  }
}

// A floor light can cast a glow anywhere. Mount its visible strip only if
// there is a nearby wall long enough to support it, clear of the jambs.
function wallLight(g, [x, y, color]) {
  let mount;
  let distance = 62;
  for (const [left, top, w, h] of walls) {
    if (Math.max(w, h) < 36) continue;
    const horizontal = w >= h;
    const px = horizontal ? clamp(x, left + 18, left + w - 18) : left + w / 2;
    const py = horizontal ? top + h / 2 : clamp(y, top + 18, top + h - 18);
    const gap = Math.hypot(px - x, py - y);
    if (gap >= distance) continue;
    distance = gap;
    mount = { px, py, horizontal };
  }
  if (!mount) return;
  g.save();
  g.translate(Math.round(mount.px), Math.round(mount.py));
  if (!mount.horizontal) g.rotate(Math.PI / 2);
  box(g, "#1d1329", -12, -2, 24, 5);
  box(g, color, -10, -1, 20, 2);
  box(g, "#ffeaff", -7, -1, 14, 1);
  g.restore();
}

function paintMap() {
  const backdrop = paint.createLinearGradient(0, 0, WORLD_WIDTH, WORLD_HEIGHT);
  const [first, middle, last] = zone.backdrop ?? ["#2a1331", "#1b142b", "#38152e"];
  backdrop.addColorStop(0, first);
  backdrop.addColorStop(.52, middle);
  backdrop.addColorStop(1, last);
  box(paint, backdrop, 0, 0, WORLD_WIDTH, WORLD_HEIGHT);
  for (let x = 8; x < WORLD_WIDTH; x += 32) line(paint, "#8f538214", x, 0, x, WORLD_HEIGHT);
  for (let y = 8; y < WORLD_HEIGHT; y += 32) line(paint, "#8f538214", 0, y, WORLD_WIDTH, y);
  box(paint, "#0e0a1add", 35, 29, WORLD_WIDTH - 70, WORLD_HEIGHT - 57);
  const { left, top, right, bottom } = zone.bounds ?? WORLD_FACE;
  floorTiles(paint, left, top, right - left, bottom - top, zone.base ?? "#2a2239", "concrete");
  for (const [x, y, w, h, color, pattern] of zone.floor) {
    floorTiles(paint, x, y, w, h, color, pattern);
    line(paint, "#9d9ba914", x + 5, y + 5, x + w - 5, y + 5);
    line(paint, "#9d9ba914", x + 5, y + h - 6, x + w - 5, y + h - 6);
  }
  for (const [x, y, color] of zone.lights) {
    glow(paint, x, y, 88, `${color}46`);
    glow(paint, x, y, 37, `${color}42`);
  }
  for (let i = 0; i < 6500; i++) {
    const x = (i * 127 + i * i * 19) % WORLD_WIDTH;
    const y = (i * 151 + ((i * 37) % 593) * 17) % WORLD_HEIGHT;
    box(paint, i % 2 ? "#e7e1d80b" : "#09050f10", x, y, 1 + i % 2, 1);
  }
  for (const mark of zone.markings ?? []) if (mark[0] !== "neon") drawLocationMark(paint, mark);
  for (const wall of walls) drawWall(paint, wall);
  for (const light of zone.lights) wallLight(paint, light);
  for (const mark of zone.markings ?? []) if (mark[0] === "neon") drawLocationMark(paint, mark);
  for (const prop of zone.props) PropSprites.draw(paint, prop);
  for (let x = 63; x < right - 5; x += 45) {
    box(paint, "#a3478266", x, 29, 24, 1);
    box(paint, "#a3478266", x + 11, WORLD_HEIGHT - 30, 24, 1);
  }
  paintMiniMap();
}

function paintMiniMap() {
  const map = miniLayer.getContext("2d");
  map.setTransform(1, 0, 0, 1, 0, 0);
  box(map, "#111019", 0, 0, miniLayer.width, miniLayer.height);
  map.scale(miniLayer.width / WORLD_WIDTH, miniLayer.height / WORLD_HEIGHT);
  const { left, top, right, bottom } = WORLD_FACE;
  box(map, "#2a2435", left, top, right - left, bottom - top);
  for (const [x, y, w, h, color] of zone.floor) box(map, color, x, y, w, h);
  box(map, "#0c0a1882", left, top, right - left, bottom - top);
  for (const [x, y, w, h] of walls) box(map, "#9691a0", x, y, w, h);
  for (const [, x, y, w, h] of zone.props) box(map, "#50465e", x, y, w, h);
}

function drawMiniMap(viewX, viewY) {
  const mapWidth = miniLayer.width;
  const mapHeight = Math.round(mapWidth * WORLD_HEIGHT / WORLD_WIDTH);
  const x = WIDTH - mapWidth - 19;
  const y = 17;
  ctx.save();
  ctx.globalAlpha = .94;
  box(ctx, "#17121d", x - 5, y - 5, mapWidth + 10, mapHeight + 10);
  ctx.drawImage(miniLayer, x, y, mapWidth, mapHeight);
  const fx = mapWidth / WORLD_WIDTH;
  const fy = mapHeight / WORLD_HEIGHT;
  ctx.strokeStyle = "#aaa6bd85";
  ctx.lineWidth = 1;
  ctx.strokeRect(Math.round(x + viewX * fx) + .5, Math.round(y + viewY * fy) + .5, WIDTH * fx, HEIGHT * fy);
  for (const guard of guards) {
    if (!guard.off) box(ctx, guard.alert ? "#ff8ab4" : "#bb6c91", x + guard.x * fx - 1, y + guard.y * fy - 1, 2, 2);
  }
  box(ctx, remaining ? "#b795b7" : LIME, x + exit.x * fx - 2, y + exit.y * fy - 2, 4, 4);
  for (const actor of players) {
    box(ctx, "#120f18", x + actor.x * fx - 3, y + actor.y * fy - 3, 6, 6);
    box(ctx, actor.down ? "#c44461" : playerAccent(actor), x + actor.x * fx - 2, y + actor.y * fy - 2, 4, 4);
  }
  ctx.restore();
}

function drawExit() {
  const { x, y } = exit;
  const open = !remaining;
  const color = open ? LIME : "#b16a9a";
  glow(ctx, x, y, open ? 61 : 29, open ? "#b9ff456c" : "#e375c233");
  box(ctx, "#171723", x - 22, y - 16, 44, 32);
  box(ctx, open ? "#354426" : "#38293e", x - 19, y - 13, 38, 26);
  ctx.strokeStyle = color;
  ctx.lineWidth = 1;
  ctx.strokeRect(x - 21.5, y - 15.5, 43, 31);
  ctx.strokeRect(x - 8.5, y - 7.5, 17, 15);
  line(ctx, color, x - 4, y, x + 4, y);
  line(ctx, color, x + 4, y, x + 1, y - 3);
  line(ctx, color, x + 4, y, x + 1, y + 3);
  ctx.fillStyle = color;
  ctx.font = "bold 9px Consolas, monospace";
  ctx.textAlign = "center";
  ctx.fillText(open ? "ВЫХОД" : "ШЛЮЗ", x, y - 21);
  ctx.textAlign = "start";
}

function drawThreatRay(guard, heading, extent, tint, width) {
  const dx = Math.cos(heading);
  const dy = Math.sin(heading);
  let length = 0;
  for (let step = 6; step < extent; step += 6) {
    if (isSolid(guard.x + dx * step, guard.y + dy * step, 1)) break;
    length = step;
  }
  line(ctx, tint, guard.x, guard.y, guard.x + dx * length, guard.y + dy * length, width);
}

function drawGuard(guard) {
  if (guard.off) return;
  const color = CHARACTER_COLORS[guard.type].glow;
  const { signal, range, spread, volley } = guard.role;
  if (guard.weapon && (guard.charge > 0 || guard.burstLeft > 0)) {
    const offsets = spread.length > 1 ? [spread[0], 0, spread.at(-1)] : volley > 1 ? [-.045, .045] : [0];
    for (const offset of offsets) drawThreatRay(guard, guard.aim + offset, range + 63, `${signal}85`, offsets.length === 1 ? 2 : 1);
    glow(ctx, guard.x, guard.y, 26, `${signal}75`);
  } else if (guard.state === GUARD_STATE.ATTACK && !guard.weapon) {
    glow(ctx, guard.x, guard.y, 26, "#ff9d6475");
  } else if (!guard.alert && mode !== "dead") {
    ctx.fillStyle = `${color}14`;
    ctx.beginPath();
    ctx.moveTo(guard.x, guard.y);
    for (let ray = 0; ray <= 7; ray++) {
      const heading = guard.angle - 1.08 + ray * 2.16 / 7;
      const dx = Math.cos(heading);
      const dy = Math.sin(heading);
      let length = 6;
      for (; length < 72; length += 8) if (isSolid(guard.x + dx * length, guard.y + dy * length, 1)) break;
      ctx.lineTo(guard.x + dx * length, guard.y + dy * length);
    }
    ctx.fill();
  }
  glow(ctx, guard.x, guard.y, 28, `${color}40`);
  drawCharacter(ctx, guard, clock, reduceMotion);
  if (guard.alert) {
    const marker = guard.stunned > 0 ? "#fff098" : guard.state === GUARD_STATE.INVESTIGATE ? "#9fdcea" : color;
    box(ctx, marker, guard.x - 1, guard.y - 37, 2, 5);
    box(ctx, marker, guard.x - 1, guard.y - 30, 2, 2);
    if (guard.stunned > 0) {
      box(ctx, marker, guard.x - 10, guard.y - 30, 3, 3);
      box(ctx, marker, guard.x + 7, guard.y - 33, 3, 3);
    }
  }
}

function drawCourier(actor) {
  const color = playerAccent(actor);
  if (!actor.down) glow(ctx, actor.x, actor.y, 34, `${color}50`);
  drawCharacter(ctx, actor, clock, reduceMotion);
  if (actor.slash > 0 && !actor.down) {
    ctx.strokeStyle = color;
    ctx.lineWidth = 5 * actor.slash / .17;
    ctx.beginPath();
    ctx.arc(actor.x, actor.y, 52, actor.angle - 1.16, actor.angle + 1.16);
    ctx.stroke();
  }
  if (actor.invulnerable > 0 && !actor.down) {
    ctx.strokeStyle = "#baf4f6b0";
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.arc(actor.x, actor.y, 21, 0, TAU);
    ctx.stroke();
  }
  if (matchKind !== "single") {
    ctx.font = "bold 11px Consolas, monospace";
    ctx.textAlign = "center";
    ctx.fillStyle = actor.down ? "#ff8eac" : color;
    const name = actor.id === player.id ? "ВЫ" : actor.name;
    ctx.fillText(actor.down ? `${name} · ${Math.max(0, Math.ceil(actor.respawnTime))}с` : name, actor.x, actor.y - 38);
    ctx.textAlign = "start";
  }
}

function drawWorldView() {
  const viewX = Math.round(camera.x);
  const viewY = Math.round(camera.y);
  const visible = (point) => point.x > viewX - 72 && point.x < viewX + WIDTH + 72
    && point.y > viewY - 72 && point.y < viewY + HEIGHT + 72;
  ctx.save();
  if (shake > 0 && !reduceMotion) {
    ctx.translate(Math.round(Math.sin(clock * 150) * shake), Math.round(Math.cos(clock * 161) * shake * .6));
  }
  ctx.drawImage(layer, viewX, viewY, WIDTH, HEIGHT, 0, 0, WIDTH, HEIGHT);
  ctx.drawImage(decals.canvas, viewX, viewY, WIDTH, HEIGHT, 0, 0, WIDTH, HEIGHT);
  ctx.translate(-viewX, -viewY);
  if (!reduceMotion && mode !== "pause") drawLocationMotion(ctx, zone.props, clock, visible);
  drawLevelFixtures(ctx, geometry.fixtures);
  gunEffects.paintFloor(ctx);
  if (matchKind !== "ffa" && visible(exit)) drawExit();
  for (const guard of guards) if (guard.off && visible(guard)) drawCharacter(ctx, guard, clock, reduceMotion);
  for (const pickup of pickups) {
    if (!visible(pickup)) continue;
    const y = Math.round(pickup.y + Math.sin(clock * 4 + pickup.x) * (reduceMotion ? 0 : 2));
    glow(ctx, pickup.x, y, 24, "#6be9ff45");
    box(ctx, "#1b3947", pickup.x - 7, y - 5, 14, 10);
    box(ctx, CYAN, pickup.x - 5, y - 3, 10, 6);
    box(ctx, "#1e4a67", pickup.x - 1, y - 3, 2, 6);
  }
  for (const spawn of spawns) {
    if (spawn.timer > 0 || !visible(spawn)) continue;
    const weapon = WEAPONS[spawn.id];
    glow(ctx, spawn.x, spawn.y, 29, `${weapon.color}56`);
    ctx.strokeStyle = weapon.color;
    ctx.strokeRect(spawn.x - 17, spawn.y - 12, 34, 24);
    drawWeaponSprite(ctx, spawn.id, spawn.x, spawn.y, 0, .9);
  }
  for (const guard of guards) if (visible(guard)) drawGuard(guard);
  for (const actor of players) if (visible(actor)) drawCourier(actor);
  for (const shot of shots) {
    if (shot.life <= 0 || !visible(shot)) continue;
    line(ctx, shot.color, shot.x - shot.dx * .025, shot.y - shot.dy * .025, shot.x, shot.y, shot.friendly ? 2 : 3);
    box(ctx, shot.friendly ? "#fff6e3" : "#ffc8dd", shot.x - 1, shot.y - 1, 3, 3);
  }
  gunEffects.paintAir(ctx);
  decals.paintAir(ctx);
  for (const spark of sparks) {
    ctx.globalAlpha = Math.min(1, spark.life / spark.max * 1.8);
    box(ctx, spark.color, Math.round(spark.x), Math.round(spark.y), spark.size, spark.size);
  }
  ctx.globalAlpha = 1;
  ctx.font = "bold 16px Consolas, monospace";
  ctx.textAlign = "center";
  for (const label of floats) {
    ctx.globalAlpha = Math.min(1, label.life * 3);
    ctx.fillStyle = "#221230";
    ctx.fillText(label.caption, label.x + 1, label.y + 1);
    ctx.fillStyle = LIME;
    ctx.fillText(label.caption, label.x, label.y);
  }
  ctx.restore();
  if (mode === "play" && matchKind !== "ffa") drawMiniMap(viewX, viewY);
}

function render() {
  if (shake > 0 && !reduceMotion) box(ctx, "#201022", 0, 0, WIDTH, HEIGHT);
  drawWorldView();
  if (mode === "play" && !onlineMenu && !player.down && mouse.inside && mouse.ready) {
    const x = Math.round(mouse.x);
    const y = Math.round(mouse.y);
    const gap = player.weapon === "mossberg" ? 7 : 4;
    const reach = gap + 6 + Math.round((reduceMotion ? 0 : player.recoil) * 26);
    const color = WEAPONS[player.weapon].color;
    for (const [stroke, width] of [["#15121b", 3], [color, 1]]) {
      line(ctx, stroke, x - reach, y, x - gap, y, width);
      line(ctx, stroke, x + gap, y, x + reach, y, width);
      line(ctx, stroke, x, y - reach, x, y - gap, width);
      line(ctx, stroke, x, y + gap, x, y + reach, width);
    }
    box(ctx, color, x, y, 1, 1);
    if (player.reloadTime > 0) {
      const progress = 1 - player.reloadTime / WEAPONS[player.weapon].reload;
      ctx.strokeStyle = LIME;
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(x, y, 17, -Math.PI / 2, -Math.PI / 2 + TAU * progress);
      ctx.stroke();
    }
  }
  if (killFlash > 0 && !reduceMotion) {
    const offset = Math.ceil(killFlash * 19);
    ctx.save();
    ctx.globalCompositeOperation = "screen";
    ctx.globalAlpha = killFlash * .38;
    ctx.filter = "grayscale(1) sepia(1) saturate(4) hue-rotate(300deg)";
    ctx.drawImage(canvas, -offset, 0);
    ctx.filter = "grayscale(1) sepia(1) saturate(4) hue-rotate(145deg)";
    ctx.drawImage(canvas, offset, 0);
    ctx.restore();
  }
  if (flash > 0 && !reduceMotion) {
    ctx.globalAlpha = flash * 1.35;
    box(ctx, PINK, 0, 0, WIDTH, HEIGHT);
    ctx.globalAlpha = 1;
  }
}

