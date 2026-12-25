"use strict";

function drawLocationMark(g, mark) {
  const [kind, x, y, w, h, color] = mark;
  if (kind === "label") {
    g.save();
    g.globalAlpha = .9;
    g.font = "bold 11px Consolas, monospace";
    g.textAlign = "center";
    g.fillStyle = h;
    g.fillText(w, x, y);
    g.restore();
  } else if (kind === "neon") {
    g.save();
    g.font = "bold 9px Consolas, monospace";
    g.textAlign = "center";
    const width = Math.ceil(g.measureText(w).width) + 13;
    box(g, "#16121f", x - width / 2, y - 10, width, 15);
    g.strokeStyle = h + "a0";
    g.strokeRect(x - width / 2, y - 10, width, 15);
    g.shadowColor = h;
    g.shadowBlur = 7;
    g.fillStyle = h;
    g.fillText(w, x, y);
    g.restore();
  } else if (kind === "litter") {
    g.save();
    g.translate(x, y);
    g.rotate((x + y) % 7 * .44);
    if (w === 0) {
      box(g, "#251b2f99", 1, 1, 10, 7);
      box(g, "#c8b7b0", 0, 0, 9, 6);
      for (let row = 1; row < 5; row += 2) box(g, "#736578", 2, row, 5, 1);
    } else if (w === 1) {
      box(g, "#21192c", 1, 1, 5, 8);
      box(g, "#b5537b", 0, 0, 4, 7);
      box(g, color, 0, 0, 4, 1);
    } else {
      box(g, "#766c81", 0, 0, 5, 4);
      box(g, "#b5a4ba", 2, 1, 3, 1);
      box(g, "#4e4656", 6, 3, 3, 2);
    }
    g.restore();
  } else if (kind === "rail") {
    box(g, "#18232e", x, y, w, h);
    for (let px = x + 4; px < x + w - 5; px += 19) box(g, "#63594f", px, y + 3, 5, h - 6);
    for (const py of [y + 6, y + h - 7]) {
      box(g, "#4f5b65", x, py, w, 4);
      box(g, "#84969c", x, py, w, 1);
    }
  } else if (kind === "hazard") {
    g.save();
    g.beginPath();
    g.rect(x, y, w, h);
    g.clip();
    box(g, "#2f2a32", x, y, w, h);
    for (let px = x - h; px < x + w + h; px += 11) line(g, "#bf9b59", px, y + h, px + h, y, 4);
    g.restore();
  } else if (kind === "threshold") {
    box(g, "#a7adb02c", x, y, w, h);
    const horizontal = w > h;
    if (horizontal) {
      line(g, "#a1a5ac65", x, y + 1, x + w, y + 1);
      line(g, "#252f3b", x, y + h - 1, x + w, y + h - 1);
    } else {
      line(g, "#a1a5ac65", x + 1, y, x + 1, y + h);
      line(g, "#252f3b", x + w - 1, y, x + w - 1, y + h);
    }
  } else if (kind === "runner") {
    box(g, `${color}60`, x, y, w, h);
    g.strokeStyle = `${color}91`;
    g.strokeRect(x + 3, y + 3, w - 6, h - 6);
    for (let px = 10; px < w - 9; px += 13) {
      box(g, "#f5c7e020", x + px, y + h / 2 - 3, 5, 6);
      box(g, "#f5c7e019", x + px + 1, y + h / 2 - 5, 3, 10);
    }
  } else if (kind === "grate") {
    box(g, "#18212ac7", x, y, w, h);
    g.strokeStyle = `${color}a0`;
    g.strokeRect(x + .5, y + .5, w - 1, h - 1);
    if (w >= h) {
      for (let px = 3; px < w - 2; px += 5) box(g, `${color}77`, x + px, y + 2, 1, h - 4);
    } else {
      for (let py = 3; py < h - 2; py += 5) box(g, `${color}77`, x + 2, y + py, w - 4, 1);
    }
  } else if (kind === "cable") {
    for (let offset = -2; offset < 4; offset += 3) {
      line(g, `${color}62`, x, y + offset, x + w * .62, y + offset, 2);
      line(g, `${color}62`, x + w * .62, y + offset, x + w * .62 + h * .29, y + h + offset, 2);
      line(g, `${color}62`, x + w * .62 + h * .29, y + h + offset, x + w, y + h + offset, 2);
    }
    box(g, `${color}95`, x - 2, y - 4, 6, 8);
    box(g, `${color}95`, x + w - 4, y + h - 4, 6, 8);
  } else if (kind === "service") {
    for (const [px, py, sx, sy] of [[x, y, 1, 1], [x + w, y, -1, 1], [x, y + h, 1, -1], [x + w, y + h, -1, -1]]) {
      line(g, `${color}a0`, px, py, px + sx * 16, py, 2);
      line(g, `${color}a0`, px, py, px, py + sy * 15, 2);
    }
    line(g, `${color}4a`, x + w / 2 - 6, y + h / 2, x + w / 2 + 6, y + h / 2);
    line(g, `${color}4a`, x + w / 2, y + h / 2 - 6, x + w / 2, y + h / 2 + 6);
  } else if (kind === "roof") {
    g.strokeStyle = `${color}85`;
    g.lineWidth = 2;
    g.beginPath();
    g.ellipse(x + w / 2, y + h / 2, w / 2 - 2, h / 2 - 2, 0, 0, Math.PI * 2);
    g.stroke();
    for (const cx of [x + w * .38, x + w * .62]) line(g, `${color}62`, cx, y + h * .31, cx, y + h * .69, 3);
    line(g, `${color}62`, x + w * .38, y + h / 2, x + w * .62, y + h / 2, 2);
  } else if (kind === "wet") {
    box(g, "#231c3790", x + 5, y + 4, w - 10, h - 8);
    box(g, `${color}34`, x + 10, y + h / 3, w - 20, h / 3);
    for (let px = 8; px < w - 10; px += 12) box(g, `${color}83`, x + px, y + px * 13 % (h - 5), 7, 1);
  } else {
    g.strokeStyle = color;
    g.lineWidth = 1;
    g.strokeRect(x, y, w, h);
    line(g, color, x + w / 2, y + 4, x + w / 2, y + h - 4);
  }
}

function drawLocationMotion(g, props, time, visible) {
  for (const prop of props) {
    const [kind, x, y, w, h] = prop;
    if (kind === "server" && visible({ x: x + w / 2, y: y + h / 2 })) PropSprites.animate(g, prop, time);
  }
  const pool = props.find(([kind]) => kind === "pool");
  if (!pool) return;
  const [, x, y, w, h] = pool;
  if (!visible({ x: x + w / 2, y: y + h / 2 })) return;
  for (let row = 0; row < 7; row++) {
    const drift = (time * (7 + row % 3) + row * 37) % (w - 34);
    const py = y + 15 + row * (h - 28) / 7;
    box(g, "#b4f1e75a", x + 9 + drift, py, 10 + row % 4, 1);
    box(g, "#a0ebe82c", x + 6 + drift, py + 2, 18, 1);
  }
}
