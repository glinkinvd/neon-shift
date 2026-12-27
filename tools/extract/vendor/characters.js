"use strict";

const CHARACTER_COLORS = {
  courier: {
    glow: "#c9ff36",
    coat: "#a7cc37", light: "#e1ff80", shade: "#617c29", trim: "#384250",
    trousers: "#596381", clothLight: "#8292ae", boot: "#cfddbd", hair: "#303e50",
    skin: "#c9866a", face: "#ffd1a2", visor: "#a4f5c2",
  },
  patrol: {
    glow: "#ffad77",
    coat: "#bd7152", light: "#ffc18a", shade: "#854953", trim: "#513e56",
    trousers: "#6d596d", clothLight: "#99849b", boot: "#daae99", hair: "#50313b",
    skin: "#d38d65", face: "#ffd2a3",
  },
  shooter: {
    glow: "#ff629f",
    coat: "#be6999", light: "#ff9bc3", shade: "#7b4469", trim: "#51415f",
    trousers: "#675d7c", clothLight: "#9186aa", boot: "#c6a9c5", hair: "#514263",
    skin: "#ac6a61", face: "#efb29a",
  },
  breacher: {
    glow: "#ffc46b", coat: "#98552f", light: "#ffbd69", shade: "#653847", trim: "#5c3c39",
    trousers: "#69545c", clothLight: "#a88982", boot: "#d8a578", hair: "#745457",
    skin: "#bc7557", face: "#f7ba90",
  },
  gunner: {
    glow: "#64dff9", coat: "#477c95", light: "#7ceaff", shade: "#364760", trim: "#426275",
    trousers: "#526081", clothLight: "#86a2b3", boot: "#afc8cf", hair: "#3e5a69",
    skin: "#a7706d", face: "#e5aa9a",
  },
};

const COURIER_SKINS = {
  courier: { name: "Лайм", palette: CHARACTER_COLORS.courier },
  ember: {
    name: "Искра",
    palette: { ...CHARACTER_COLORS.courier, glow: "#ff715d", coat: "#c75c51", light: "#ffac80", shade: "#85334e", trim: "#532f4d", visor: "#ffd3a0", helmet: "stripe" },
  },
  frost: {
    name: "Иней",
    palette: { ...CHARACTER_COLORS.courier, glow: "#6debff", coat: "#acced5", light: "#eef8f3", shade: "#5b8296", trim: "#3d6078", hair: "#7596a2", visor: "#68e5ff", helmet: "wide" },
  },
  ultraviolet: {
    name: "Ультрафиолет",
    palette: { ...CHARACTER_COLORS.courier, glow: "#ec8cff", coat: "#985db9", light: "#ebadf6", shade: "#623c86", trim: "#422a66", hair: "#493264", visor: "#ffa3d6", helmet: "split" },
  },
};

const CHARACTER_OUTLINE = "#15101d";
const STEP_CYCLE_DISTANCE = 48;
const STEP_SETTLE_TIME = .10;

function strokeLimb(g, points, width, color) {
  g.beginPath();
  g.moveTo(...points[0]);
  for (const point of points.slice(1)) g.lineTo(...point);
  g.strokeStyle = color;
  g.lineWidth = width;
  g.stroke();
}

function characterShadow(g, x, y, width, depth) {
  g.fillStyle = "#100913ad";
  g.beginPath();
  g.ellipse(x, y, width, depth, 0, 0, Math.PI * 2);
  g.fill();
}

function drawBoot(pixel, c, x, y) {
  pixel(CHARACTER_OUTLINE, x - 4, y - 5, 8, 11);
  pixel(c.trousers, x - 3, y + 1, 6, 4);
  pixel(c.trim, x - 3, y - 4, 6, 6);
  pixel(c.boot, x - 3, y - 3, 6, 3);
  pixel(c.clothLight, x - 2, y + 3, 4, 1);
}

function drawHand(pixel, c, x, y) {
  pixel(CHARACTER_OUTLINE, x - 4, y - 3, 8, 7);
  pixel(c.skin, x - 3, y - 2, 6, 5);
  pixel(c.face, x - 2, y - 2, 4, 2);
}

function drawJacket(pixel, c, type) {
  const outline = CHARACTER_OUTLINE;
  pixel(outline, -13, -7, 26, 13);
  pixel(outline, -10, 5, 20, 6);
  pixel(c.coat, -11, -6, 22, 11);
  pixel(c.shade, -8, 5, 16, 4);
  pixel(c.light, -11, -5, 6, 3);
  pixel(c.light, 5, -5, 6, 3);
  pixel(c.shade, -10, 1, 3, 3);
  pixel(c.shade, 7, 1, 3, 3);
  pixel(c.trim, -8, 8, 16, 2);

  if (type === "courier") {
    pixel(c.trim, -5, 2, 10, 7);
    pixel("#758173", -4, 5, 8, 2);
    pixel(c.light, -9, 3, 3, 2);
  } else if (type === "shooter") {
    pixel(c.trim, -8, 1, 16, 6);
    pixel(c.light, 4, 4, 3, 2);
    pixel(c.clothLight, -6, 4, 3, 1);
  } else {
    pixel(c.trim, -1, 0, 2, 8);
    pixel(c.light, 4, 3, 4, 2);
    pixel(c.light, -7, 2, 3, 1);
  }
}

function drawHead(pixel, c, type, y) {
  const outline = CHARACTER_OUTLINE;
  pixel(outline, -5, y, 10, 16);
  pixel(outline, -8, y + 3, 16, 10);
  pixel(c.hair, -4, y + 1, 8, 14);
  pixel(c.hair, -6, y + 3, 12, 10);
  if (type === "courier") {
    pixel("#96a4aa", -3, y + 2, 6, 2);
    pixel(c.visor, -5, y + 4, 10, 3);
    pixel("#e0ffe8", -3, y + 4, 4, 1);
    pixel("#527b76", -4, y + 7, 8, 2);
    pixel("#647785", -3, y + 11, 6, 2);
    pixel(c.glow, 6, y + 9, 1, 3);
    if (c.helmet === "stripe") pixel("#d56a58", -1, y + 8, 3, 5);
    if (c.helmet === "wide") pixel(c.visor, -6, y + 5, 12, 3);
    if (c.helmet === "split") pixel(c.hair, -1, y + 4, 2, 4);
  } else {
    pixel(c.skin, -7, y + 6, 2, 4);
    pixel(c.skin, 5, y + 6, 2, 4);
    pixel(c.skin, -5, y + 3, 10, 7);
    pixel(c.face, -4, y + 3, 8, 4);
    pixel(outline, -4, y + 5, 2, 1);
    pixel(outline, 2, y + 5, 2, 1);
    pixel(c.face, -1, y + 6, 2, 2);
    if (type !== "patrol") {
      pixel(c.trim, -7, y + 2, 14, 3);
      pixel(c.light, -5, y + 3, 10, 1);
      pixel(c.clothLight, -3, y + 1, 6, 1);
    } else {
      pixel(c.shade, -4, y + 10, 8, 2);
      pixel(c.hair, -4, y + 12, 8, 2);
    }
  }
}

function drawStandingCharacter(g, pixel, c, actor, time, reduced) {
  const gait = reduced ? 0 : Math.max(0, Math.min(1, ((actor.stepUntil ?? time) - time) / STEP_SETTLE_TIME));
  const phase = actor.steps / (Math.PI * 2);
  const recoil = reduced ? 0 : Math.round(3 * (actor.recoil ?? 0) / .12);
  const striking = actor.slash > 0;
  const holdingWeapon = Boolean(actor.weapon) && !striking;
  characterShadow(g, 3, 5, 15, 11);

  g.save();
  g.rotate(actor.angle + Math.PI / 2);
  const movementAngle = gait ? actor.stepAngle - actor.angle : 0;
  const sideways = -Math.sin(movementAngle);
  const forward = Math.cos(movementAngle);
  for (const side of [-1, 1]) {
    const step = (phase + (side > 0 ? .5 : 0)) % 1;
    const support = .56;
    const travel = STEP_CYCLE_DISTANCE * support;
    // The stance foot travels back at the same speed as the actor advances.
    const swing = Math.max(0, (step - support) / (1 - support));
    const offset = step < support
      ? -travel / 2 + step * STEP_CYCLE_DISTANCE
      : travel / 2 * Math.cos(swing * Math.PI);
    const footX = Math.round(side * 6 + offset * gait * sideways);
    const footY = Math.round(5 + (offset * forward - Math.sin(swing * Math.PI) * 2) * gait + (1 - gait) * side * 2);
    drawBoot(pixel, c, footX, footY);
  }
  g.restore();

  const rise = Math.round(gait * Math.abs(Math.sin(phase * Math.PI * 2)) * 2);
  g.translate(0, -rise);
  g.rotate(actor.angle + Math.PI / 2);
  g.scale(1.1, 1.06);
  const armSwing = Math.round(Math.sin(phase * Math.PI * 2) * gait * 3);
  const gripX = 11;
  const gripY = -14 + recoil + (actor.reloadTime > 0 ? 6 : 0);
  const longGun = holdingWeapon && actor.weapon !== "glock";
  for (const side of [-1, 1]) {
    const aiming = side > 0 && holdingWeapon;
    const supporting = side < 0 && longGun;
    const punching = side > 0 && striking;
    const handX = aiming ? gripX : supporting ? gripX - 4 : side * (punching ? 17 : 14);
    const handY = aiming ? gripY : supporting ? gripY - 10 : punching ? -18 : -4 - side * armSwing;
    const arm = [[side * 9, -3], [side * 15, aiming || supporting ? -5 : 2], [handX, handY]];
    strokeLimb(g, arm, 9, CHARACTER_OUTLINE);
    strokeLimb(g, arm, 6, c.coat);
    pixel(c.light, side * 15 - 2, aiming ? -6 : 1, 4, 2);
    drawHand(pixel, c, handX, handY);
  }

  drawJacket(pixel, c, actor.type);
  drawHead(pixel, c, actor.type, -13);
  if (holdingWeapon) drawWeaponSprite(g, actor.weapon, gripX, gripY, -Math.PI / 2);
}

function drawFallenCharacter(g, pixel, c, actor, time, reduced) {
  const progress = reduced ? 1 : Math.max(0, Math.min(1, (time - actor.fellAt) * 7));
  const sideOfFall = (actor.index ?? 0) % 2 === 0 ? 1 : -1;
  g.rotate(actor.angle + Math.PI / 2 + sideOfFall * (.32 + progress * .75));
  g.scale(1, .6 + progress * .42);
  characterShadow(g, 2, 4, 21, 25);
  g.globalAlpha *= .76;

  for (const side of [-1, 1]) {
    const ankle = [side * 12, 23 + side * 2];
    const leg = [[side * 5, 5], [side * 8, 15], ankle];
    strokeLimb(g, leg, 10, CHARACTER_OUTLINE);
    strokeLimb(g, leg, 7, c.trousers);
    pixel(c.clothLight, side * 8 - 2, 15, 4, 3);
    drawBoot(pixel, c, ankle[0], ankle[1] + 1);

    const hand = [side * 21, 7 + side * 4];
    const arm = [[side * 9, -4], [side * 17, -1], hand];
    strokeLimb(g, arm, 9, CHARACTER_OUTLINE);
    strokeLimb(g, arm, 6, c.shade);
    drawHand(pixel, c, hand[0], hand[1]);
  }

  drawJacket(pixel, c, actor.type);
  pixel(CHARACTER_OUTLINE, -4, -14, 8, 8);
  pixel(c.skin, -3, -13, 6, 6);
  drawHead(pixel, c, actor.type, -25);
}

function drawCharacter(g, actor, time, reduced) {
  const c = actor.type === "courier" ? COURIER_SKINS[actor.skin ?? "courier"].palette : CHARACTER_COLORS[actor.type];
  const pixel = (color, left, top, width, height) => {
    g.fillStyle = color;
    g.fillRect(left, top, width, height);
  };

  g.save();
  g.translate(Math.round(actor.x), Math.round(actor.y));
  g.lineJoin = "bevel";
  if (actor.fellAt === undefined) drawStandingCharacter(g, pixel, c, actor, time, reduced);
  else drawFallenCharacter(g, pixel, c, actor, time, reduced);
  g.restore();
}
