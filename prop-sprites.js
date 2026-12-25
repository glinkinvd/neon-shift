"use strict";

// Sprites are drawn at their exact collision footprint, with only the shadow
// extending outside it. Each kind/size/variant is rendered once.
const PropSprites = (() => {
  const cache = new Map();
  const pad = 6;

  function rect(g, color, x, y, w, h) {
    if (w <= 0 || h <= 0) return;
    g.fillStyle = color;
    g.fillRect(Math.round(x), Math.round(y), Math.max(1, Math.round(w)), Math.max(1, Math.round(h)));
  }

  function oval(g, color, x, y, rx, ry, angle = 0) {
    if (rx <= 0 || ry <= 0) return;
    g.fillStyle = color;
    g.beginPath();
    g.ellipse(x, y, rx, ry, angle, 0, Math.PI * 2);
    g.fill();
  }

  function edge(g, w, h, color, highlight, shade) {
    rect(g, color, 0, 0, w, h);
    rect(g, highlight, 2, 1, w - 4, 2);
    rect(g, shade, 2, h - 4, w - 4, 3);
    rect(g, shade, w - 4, 3, 3, h - 7);
  }

  function horizontal(g, w, h, draw) {
    g.save();
    if (h > w) {
      g.translate(w, 0);
      g.rotate(Math.PI / 2);
      draw(g, h, w);
    } else draw(g, w, h);
    g.restore();
  }

  // Rotate only the ink. The outline, drop shadow and collision box stay
  // in world space even for a square prop or an east/west-facing chair.
  function oriented(g, w, h, face, draw) {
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

  function leather(g, length, depth, variant, lounge = false) {
    const colors = lounge ? ["#3a7776", "#65a49a", "#23484e"] : [
      ["#a1664e", "#d18c6b", "#633e39"],
      ["#884761", "#c27590", "#513044"],
      ["#46717b", "#75a0a6", "#294752"],
    ][variant];
    const [base, light, shade] = colors;
    const arm = Math.max(5, Math.min(10, depth * .23));
    const back = Math.max(5, depth * .32);
    rect(g, shade, 0, 0, length, depth);
    rect(g, base, 2, 2, length - 4, back);
    rect(g, light, 3, 3, length - 6, 2);
    rect(g, "#27212a", arm, back + 2, length - 2 * arm, depth - back - 4);
    const count = Math.max(1, Math.round((length - 2 * arm) / 24));
    const seat = (length - 2 * arm) / count;
    for (let i = 0; i < count; i++) {
      const x = arm + i * seat;
      rect(g, base, x + 1, back + 4, seat - 2, depth - back - 7);
      rect(g, light, x + 3, back + 5, seat - 6, 1);
      rect(g, shade, x + 2, depth - 4, seat - 4, 2);
      rect(g, shade, x + seat - 1, back + 3, 1, depth - back - 6);
    }
    for (const x of [2, length - arm]) {
      rect(g, base, x, back + 1, arm - 2, depth - back - 3);
      rect(g, light, x + 1, back + 2, arm - 4, 2);
      rect(g, shade, x + 1, depth - 4, arm - 4, 1);
    }
  }

  function table(g, w, h, variant) {
    const [base, light, shade] = [
      ["#a77b54", "#d3ab78", "#6a493c"],
      ["#84604e", "#bb9573", "#553d3b"],
      ["#949c99", "#c6cbba", "#586168"],
    ][variant];
    edge(g, w, h, shade, light, "#402f32");
    rect(g, base, 3, 3, w - 6, h - 7);
    for (let y = 7; y < h - 5; y += 6) rect(g, shade + "65", 5 + y % 5, y, w - 13, 1);
    rect(g, light, 4, 4, w - 8, 1);
    const x = Math.round(w * .65);
    rect(g, "#e1d8b8", x, h * .30, 9, 7);
    rect(g, "#8f969b", x + 1, h * .30 + 2, 6, 1);
    oval(g, "#3d3740", w * .28, h * .64, 4, 4);
    oval(g, "#c8ad91", w * .28, h * .64, 2.6, 2.6);
  }

  function monitor(g, x, y, w, h, variant) {
    rect(g, "#18232e", x, y, w, h);
    rect(g, "#6a8491", x + 1, y + 1, w - 2, 1);
    rect(g, variant % 2 ? "#387e84" : "#25485c", x + 2, y + 2, w - 4, h - 3);
    rect(g, "#b2edcb", x + 4, y + 3, Math.max(2, w * .45), 1);
    rect(g, "#64b5b8", x + 4, y + 5, Math.max(2, w * .3), 1);
    rect(g, "#91d4ce", x + w - 4, y + h - 2, 2, 1);
  }

  function desk(g, length, depth, variant, console = false) {
    edge(g, length, depth, console ? "#6d8891" : "#9b8064", "#cfbfa1", "#39434e");
    const stations = Math.max(1, Math.round(length / (console ? 38 : 65)));
    const stride = (length - 8) / stations;
    for (let i = 0; i < stations; i++) {
      const x = 4 + stride * i;
      const mw = Math.min(stride - 7, Math.max(18, depth * .88));
      const mh = Math.max(7, depth * .36);
      const mx = x + (stride - mw) * .5;
      monitor(g, mx, 3, mw, mh, i + variant);
      rect(g, "#27343d", mx + mw * .42, mh + 3, mw * .16, 3);
      rect(g, "#4c5b62", mx + mw * .25, mh + 5, mw * .5, 2);
      const ky = Math.min(depth - 7, mh + 9);
      rect(g, "#26313c", mx + 1, ky, mw - 2, Math.max(4, depth * .19));
      for (let px = mx + 3; px < mx + mw - 3; px += 3) rect(g, "#a2a4ac", px, ky + 1, 2, 1);
      oval(g, "#d4d7d0", mx + mw + 4, ky + 2, 2, 3);
      if (console) {
        rect(g, "#f5c27d", x + 1, depth - 5, 3, 2);
        rect(g, "#65f0bf", x + 6, depth - 5, 3, 2);
      }
    }
  }

  function chair(g, w, h, variant) {
    const color = ["#6c777f", "#9d6570", "#527f83"][variant];
    rect(g, "#303741", 2, 2, w - 4, h - 4);
    const cx = w / 2, cy = h * .60;
    for (let i = 0; i < 5; i++) {
      const angle = i * Math.PI * 2 / 5 + .4;
      const x = cx + Math.cos(angle) * (w * .4);
      const y = cy + Math.sin(angle) * (h * .33);
      line(g, "#a1a5a9", cx, cy, x, y, 2);
      oval(g, "#101820", x, y, 2, 2);
    }
    rect(g, "#202735", w * .2, h * .12, w * .6, h * .68);
    rect(g, color, w * .25, h * .22, w * .5, h * .51);
    rect(g, "#b5bac2", w * .25, h * .15, w * .5, 2);
    rect(g, "#1c2834", 2, h * .40, 3, h * .28);
    rect(g, "#1c2834", w - 5, h * .40, 3, h * .28);
    rect(g, "#88949e", w * .28, 2, w * .44, h * .20);
  }

  function serverRack(g, width, length) {
    edge(g, width, length, "#566875", "#a2bdc7", "#263642");
    rect(g, "#171f2b", 4, 4, width - 8, length - 8);
    rect(g, "#91a4ad", 4, 4, 2, length - 8);
    rect(g, "#697d88", width - 6, 4, 2, length - 8);
    for (let y = 7; y < length - 7; y += 10) {
      rect(g, "#344756", 7, y, width - 14, 8);
      rect(g, "#94aab1", 8, y, width - 16, 1);
      for (let x = 9; x < width - 16; x += 3) rect(g, "#111e29", x, y + 2, 1, 5);
      rect(g, "#5ef5ab", width - 12, y + 3, 3, 2);
      rect(g, "#ebbc68", width - 12, y + 6, 2, 1);
    }
    rect(g, "#dde7df", width * .38, 2, width * .24, 2);
  }

  function rack(g, length, depth, variant) {
    edge(g, length, depth, "#71808a", "#b8c5c6", "#3a3f49");
    rect(g, "#2a3241", 4, 4, length - 8, depth - 8);
    for (let x = 6; x < length - 9; x += 15) {
      const color = ["#a77e55", "#798c92", "#c09e76"][(x + variant) % 3];
      rect(g, color, x, 6, Math.min(12, length - x - 5), depth - 13);
      rect(g, "#dac4a4", x + 2, 7, 7, 1);
      rect(g, "#3c4650", x + 2, depth - 10, 4, 3);
    }
    rect(g, "#aabfc4", 3, depth - 6, length - 6, 2);
  }

  function crate(g, w, h) {
    edge(g, w, h, "#876341", "#d4aa76", "#51392e");
    rect(g, "#b38957", 4, 4, w - 8, h - 8);
    for (let y = 8; y < h - 5; y += 6) rect(g, "#755239", 4, y, w - 8, 1);
    line(g, "#6d503a", 5, 5, w - 5, h - 5, 3);
    line(g, "#d5a976", 5, h - 5, w - 5, 5, 3);
    rect(g, "#e5d4a9", w * .54, h * .19, 8, 5);
    rect(g, "#5b5146", w * .54 + 1, h * .19 + 1, 5, 1);
  }

  function bar(g, length, depth) {
    edge(g, length, depth, "#8c5b43", "#d5a780", "#4d3534");
    rect(g, "#4f3837", 4, 4, length - 8, depth * .32);
    for (let x = 7; x < length - 7; x += 10) {
      rect(g, ["#91ce92", "#cf98a2", "#dbb76d"][x % 3], x, 5, 4, Math.max(5, depth * .25));
      rect(g, "#e1d5bc", x + 1, 3, 2, 3);
      rect(g, "#e9c2a8", x + 1, 7, 2, 1);
    }
    rect(g, "#c2946c", 3, depth * .47, length - 6, depth * .38);
    rect(g, "#f0c894", 3, depth * .47, length - 6, 1);
    for (let x = 15; x < length - 7; x += 39) {
      oval(g, "#57454a", x, depth * .67, 4, 4);
      oval(g, "#e9d8bd", x, depth * .67, 2.7, 2.7);
      rect(g, "#c4a87c", x + 7, depth * .58, 8, 5);
    }
    rect(g, "#583c36", 2, depth - 5, length - 4, 3);
  }

  function planter(g, w, h, variant) {
    horizontal(g, w, h, (g, length, depth) => {
      edge(g, length, depth, "#9b7864", "#d7b99b", "#563e39");
      rect(g, "#493d30", 4, 4, length - 8, depth - 8);
      const count = Math.max(1, Math.round(length / depth));
      for (let i = 0; i < count; i++) {
        const x = (i + .5) * length / count;
        const y = depth * .5;
        const size = Math.min(depth, length / count) * .42;
        oval(g, "#b08364", x, y, size * .85, size * .85);
        oval(g, "#354337", x, y, size * .70, size * .70);
        for (let leaf = 0; leaf < 8; leaf++) {
          const angle = leaf * Math.PI / 4 + variant * .17;
          const lx = x + Math.cos(angle) * size * .45;
          const ly = y + Math.sin(angle) * size * .45;
          oval(g, ["#3f825b", "#72b977", "#a0c68a"][leaf % 3], lx, ly, size * .54, size * .22, angle);
          line(g, "#b8d7a180", x, y, lx, ly, 1);
        }
        oval(g, "#a4d189", x, y, size * .22, size * .22);
      }
    });
  }

  function arcade(g, width, length, variant) {
    const accent = ["#eb77b3", "#75dcdf", "#e7b66b"][variant];
    edge(g, width, length, "#40334f", accent, "#171b29");
    rect(g, "#151f2c", 4, 3, width - 8, length * .53);
    rect(g, accent, 5, 4, width - 10, 3);
    rect(g, "#295166", 6, 9, width - 12, length * .29);
    rect(g, "#bce4c5", 8, 11, Math.max(3, width * .16), 2);
    rect(g, accent, width * .55, length * .38, 4, 3);
    rect(g, "#a29bbb", 4, length * .60, width - 8, length * .24);
    oval(g, "#242231", width * .27, length * .72, 4, 4);
    oval(g, "#f5af83", width * .27, length * .70, 2, 2);
    oval(g, accent, width * .65, length * .72, 2.4, 2.4);
    oval(g, "#f3db8d", width * .79, length * .72, 2, 2);
    rect(g, "#7b698a", width * .38, length - 5, width * .24, 2);
  }

  function sink(g, w, h) {
    edge(g, w, h, "#a9b5b2", "#e0e9df", "#54656b");
    const r = Math.min(w, h);
    oval(g, "#627782", w * .50, h * .55, w * .32, h * .27);
    oval(g, "#d4e5e0", w * .50, h * .53, w * .27, h * .21);
    oval(g, "#617d88", w * .50, h * .55, 2, 2);
    rect(g, "#536470", w * .46, 2, r * .16, h * .19);
    rect(g, "#f2f4e3", w * .46, 2, r * .11, 2);
  }

  function kitchen(g, length, depth) {
    edge(g, length, depth, "#929b98", "#d5e0d1", "#4e6469");
    const unit = Math.min(length * .3, 44);
    g.save();
    g.translate(3, 2);
    sink(g, unit, depth - 6);
    g.restore();
    const x = length * .53;
    rect(g, "#293744", x, 3, unit, depth - 6);
    const radius = Math.max(2, Math.min(unit / 7, depth / 6));
    for (const bx of [x + unit * .25, x + unit * .75]) {
      for (const by of [depth * .30, depth * .68]) {
        oval(g, "#7e8d95", bx, by, radius, radius);
        oval(g, "#202e38", bx, by, radius - 1, radius - 1);
      }
    }
    rect(g, "#c09a6b", length * .35, 5, Math.min(20, length * .13), depth - 11);
    rect(g, "#e3d1a5", length * .37, 6, 8, 2);
    rect(g, "#52646b", 3, depth - 5, length - 6, 2);
  }

  function toilet(g, width, length) {
    rect(g, "#65717a", 1, 1, width - 2, length - 2);
    rect(g, "#eef1df", 3, 2, width - 6, length * .28);
    rect(g, "#bdc9c6", 4, length * .27, width - 8, 2);
    rect(g, "#7e969c", width - 8, 4, 4, 2);
    oval(g, "#e1e9df", width / 2, length * .65, width * .42, length * .31);
    oval(g, "#91aeb2", width / 2, length * .64, width * .27, length * .21);
    oval(g, "#345b75", width / 2, length * .68, width * .17, length * .11);
    oval(g, "#e9f4e8", width * .39, length * .54, width * .08, 2);
  }

  function shower(g, w, h) {
    edge(g, w, h, "#b6c4bf", "#e9f1e7", "#6d818b");
    rect(g, "#506f78", 3, 3, w - 6, h - 6);
    rect(g, "#9dbab9", 5, 5, w - 10, h - 10);
    for (let y = 6; y < h - 5; y += 7) line(g, "#647e88", 5, y, w - 5, y);
    oval(g, "#576b76", w * .5, h * .6, 3, 3);
    rect(g, "#e5efdc", 4, 3, 6, 3);
  }

  function bed(g, width, length, variant) {
    const blanket = ["#9e6479", "#6d999a", "#94816a"][variant];
    edge(g, width, length, "#89634e", "#c8a47f", "#423132");
    rect(g, "#ded4c2", 4, 7, width - 8, length - 12);
    rect(g, "#ad866a", 3, 2, width - 6, 6);
    for (let i = 0; i < 2; i++) {
      const pillow = (width - 13) / 2;
      rect(g, "#f0e5d0", 5 + i * (pillow + 3), 10, pillow, Math.max(6, length * .16));
      rect(g, "#c7b9aa", 6 + i * (pillow + 3), length * .16 + 9, pillow - 2, 1);
    }
    rect(g, blanket, 4, length * .34, width - 8, length * .60);
    rect(g, "#ddc2b9", 4, length * .34, width - 8, 3);
    for (let y = length * .45; y < length - 6; y += 9) rect(g, "#e5d1be35", 5, y, width - 10, 1);
  }

  function vending(g, width, length) {
    edge(g, width, length, "#86496b", "#f0a5bf", "#393048");
    rect(g, "#34414e", 4, 4, width - 8, length * .65);
    for (let y = 7; y < length * .65 - 2; y += 6) {
      for (let x = 6; x < width - 5; x += 5) rect(g, ["#d9b469", "#6abdd1", "#e38c9a"][(x + y) % 3], x, y, 3, 4);
    }
    rect(g, "#1b2835", 4, length * .77, width - 8, length * .12);
    rect(g, "#c6e4c6", width - 6, length * .71, 3, 2);
  }

  function laundry(g, length, depth) {
    rect(g, "#5b727b", 0, 0, length, depth);
    const count = Math.max(1, Math.round(length / depth));
    const stride = length / count;
    for (let i = 0; i < count; i++) {
      const x = i * stride;
      rect(g, "#c4d2ce", x + 2, 2, stride - 4, depth - 4);
      rect(g, "#eaf1dd", x + 3, 3, stride - 6, 2);
      const r = Math.min(stride, depth) * .33;
      oval(g, "#354750", x + stride / 2, depth * .58, r, r);
      oval(g, "#719ca7", x + stride / 2, depth * .58, r - 2, r - 2);
      oval(g, "#a9d8d0", x + stride / 2 - 2, depth * .55, r * .40, r * .25);
      rect(g, "#ead0a5", x + stride - 7, 5, 3, 2);
    }
  }

  function speaker(g, w, h) {
    edge(g, w, h, "#414651", "#88919e", "#171d27");
    const r = Math.min(w, h);
    for (const [cy, size] of [[h * .29, r * .15], [h * .65, r * .25]]) {
      oval(g, "#151e28", w / 2, cy, size + 2, size + 2);
      oval(g, "#727e8b", w / 2, cy, size, size);
      oval(g, "#394652", w / 2, cy, size * .7, size * .7);
      oval(g, "#a5acb2", w / 2, cy, size * .23, size * .23);
    }
    rect(g, "#edb791", w - 6, 4, 2, 2);
  }

  function workbench(g, length, depth) {
    edge(g, length, depth, "#91795e", "#cfb482", "#494448");
    rect(g, "#51616c", 4, 3, length - 8, depth * .28);
    for (let x = 8; x < length - 8; x += 19) {
      rect(g, "#344651", x, depth * .48, 11, 5);
      rect(g, "#d8d1b3", x + 2, depth * .43, 6, 2);
      rect(g, "#b3764d", x + 4, depth * .70, 4, 4);
    }
  }

  function fan(g, w, h) {
    edge(g, w, h, "#627986", "#b6cbd0", "#354857");
    const r = Math.min(w, h) * .39;
    g.save();
    g.translate(w / 2, h / 2);
    oval(g, "#182a36", 0, 0, r + 2, r + 2);
    for (let i = 0; i < 5; i++) {
      g.rotate(Math.PI * 2 / 5);
      rect(g, "#8ba6ab", -4, -r, 8, r - 2);
      rect(g, "#c0d0c8", -4, -r, 2, r - 2);
    }
    oval(g, "#acbfc2", 0, 0, 4, 4);
    g.restore();
  }

  function turbine(g, w, h) {
    edge(g, w, h, "#727577", "#bcc5ba", "#344851");
    rect(g, "#3a4e59", 8, 8, w - 16, h - 16);
    for (let y = 11; y < h - 10; y += 7) {
      rect(g, "#93a7aa", 11, y, w - 22, 3);
      rect(g, "#536b75", 12, y + 3, w - 24, 1);
    }
    rect(g, "#e4c184", w - 17, 7, 9, 5);
  }

  function antenna(g, w, h) {
    edge(g, w, h, "#6b7787", "#b1c4cb", "#435261");
    rect(g, "#384857", 5, 5, w - 10, h - 10);
    for (const x of [9, w - 9]) for (const y of [9, h - 9]) {
      line(g, "#a6c4c8", x, y, w / 2, h / 2, 2);
      rect(g, "#d0d5c6", x - 2, y - 2, 5, 5);
    }
    rect(g, "#9db0b7", w * .18, h / 2 - 3, w * .64, 6);
    rect(g, "#f29ca3", w / 2 - 2, h / 2 - 2, 4, 4);
  }

  function spools(g, w, h) {
    rect(g, "#39444c", 0, 0, w, h);
    const r = Math.min(h * .42, w * .23);
    for (const x of [w * .25, w * .75]) {
      oval(g, "#bc9365", x, h / 2, r, r);
      oval(g, "#54483e", x, h / 2, r * .79, r * .79);
      oval(g, "#9f7d54", x, h / 2, r * .57, r * .57);
      oval(g, "#3c3942", x, h / 2, r * .22, r * .22);
      rect(g, "#e0b988", x - r * .45, h / 2 - 1, r * .9, 1);
    }
  }

  function pool(g, w, h) {
    edge(g, w, h, "#7daba9", "#d2ded0", "#395b69");
    rect(g, "#254f64", 5, 5, w - 10, h - 10);
    rect(g, "#3f8d99", 8, 8, w - 16, h - 16);
    for (let y = 13; y < h - 9; y += 8) for (let x = 11 + y % 17; x < w - 24; x += 25) rect(g, "#b1e6df55", x, y, 14, 1);
    for (let rung = 4; rung < 17; rung += 4) line(g, "#e5eee1", 15, h - rung, 33, h - rung);
    line(g, "#e5eee1", 15, h - 2, 15, h - 18, 2);
    line(g, "#e5eee1", 33, h - 2, 33, h - 18, 2);
  }

  function lounger(g, w, h) {
    horizontal(g, w, h, (g, length, depth) => {
      edge(g, length, depth, "#d0b38b", "#f0d7b1", "#625a59");
      rect(g, "#528f98", 3, 3, length - 6, depth - 6);
      for (let x = 7; x < length - 5; x += 7) rect(g, "#b3d4c6", x, 4, 3, depth - 8);
      rect(g, "#e6ceac", 4, 5, 9, depth - 10);
    });
  }

  function vehicle(g, w, h, variant, tram = false) {
    horizontal(g, w, h, (g, length, depth) => {
      const color = tram ? "#85a8a2" : ["#b07c75", "#6c9b9a", "#a29b70"][variant];
      edge(g, length, depth, "#34434d", "#738994", "#1a2734");
      rect(g, color, 4, 4, length - 8, depth - 8);
      rect(g, "#e5dbb6", 8, 6, length - 16, 2);
      if (tram) {
        for (let x = 25; x < length - 30; x += 24) {
          rect(g, "#263b4d", x, 5, 17, 7);
          rect(g, "#b2d8d3", x + 2, 6, 13, 1);
          rect(g, "#263b4d", x, depth - 12, 17, 7);
        }
        rect(g, "#6f8e98", length * .44, 13, length * .12, depth - 26);
      } else {
        rect(g, "#283a4d", length * .30, 8, length * .41, depth - 16);
        rect(g, "#a2bcc1", length * .31, 9, length * .38, 2);
        rect(g, color, length * .44, 10, length * .17, depth - 20);
      }
      for (const x of [5, length - 10]) {
        rect(g, "#f2d4a2", x, 6, 5, 5);
        rect(g, "#d36f7b", x, depth - 11, 5, 5);
      }
    });
  }

  function booth(g, w, h, variant) {
    edge(g, w, h, "#573f53", "#a77992", "#2a2938");
    rect(g, "#b37489", 5, 5, w - 10, h * .22);
    rect(g, "#b37489", 5, h * .72, w - 10, h * .22);
    rect(g, "#d1a17f", w * .25, h * .31, w * .50, h * .38);
    rect(g, "#e7c7a2", w * .26, h * .32, w * .48, 2);
    oval(g, "#4e4149", w * .62, h * .47, 4, 4);
    oval(g, "#e7d4be", w * .62, h * .47, 2, 2);
  }

  function display(g, length, depth, variant) {
    edge(g, length, depth, "#a47d77", "#d8c6b4", "#4b3b4a");
    rect(g, "#394757", 4, 4, length - 8, depth - 8);
    for (let x = 8; x < length - 12; x += 13) {
      rect(g, ["#86c2bf", "#d7b47a", "#e0a1a9"][(x + variant) % 3], x, 6, 9, depth - 13);
      rect(g, "#e0ddd0", x + 1, depth - 8, 7, 1);
    }
  }

  const art = {
    sofa: leather, lounge: (g, w, h, variant) => leather(g, w, h, variant, true), table, desk,
    chair, console: (g, w, h, variant) => desk(g, w, h, variant, true), server: serverRack, rack, crate, bar,
    planter, arcade, sink, kitchen, toilet, shower, bed, vending, laundry, speaker, workbench, fan, turbine,
    antenna, spools, pool, lounger, car: vehicle, tram: (g, w, h, variant) => vehicle(g, w, h, variant, true),
    booth, display,
  };

  function draw(g, [kind, x, y, w, h, face = "s"]) {
    const variant = (Math.floor(x / 23) + Math.floor(y / 17)) % 3;
    const key = `${kind}:${w}:${h}:${variant}:${face}`;
    let sprite = cache.get(key);
    if (!sprite) {
      if (!art[kind]) throw new Error(`Unknown level prop: ${kind}`);
      sprite = document.createElement("canvas");
      sprite.width = w + pad * 2;
      sprite.height = h + pad * 2;
      const ink = sprite.getContext("2d");
      ink.translate(pad, pad);
      rect(ink, "#10131b65", 3, 4, w + 2, h + 2);
      rect(ink, "#11151dcc", 2, 2, w + 1, h + 1);
      rect(ink, "#141922", 0, 0, w, h);
      ink.save();
      ink.beginPath();
      ink.rect(1, 1, w - 2, h - 2);
      ink.clip();
      oriented(ink, w, h, face, (g, width, height) => art[kind](g, width, height, variant));
      ink.restore();
      ink.strokeStyle = "#141923";
      ink.lineWidth = 1;
      ink.strokeRect(.5, .5, w - 1, h - 1);
      cache.set(key, sprite);
    }
    g.drawImage(sprite, x - pad, y - pad);
  }

  function animate(g, [kind, x, y, w, h, face = "s"], time) {
    if (kind !== "server") return;
    g.save();
    g.translate(x, y);
    oriented(g, w, h, face, (g, width, length) => {
      for (let row = 7; row < length - 7; row += 10) {
        const phase = Math.floor(time * 4 + x * .17 + y * .21 + row * .31);
        rect(g, phase % 4 === 0 ? "#1d5948" : "#b3ffd0", width - 12, row + 3, 3, 2);
        if (phase % 3 === 0) rect(g, "#ffd991", width - 12, row + 6, 2, 1);
      }
    });
    g.restore();
  }

  return { draw, animate, cache, kinds: Object.keys(art) };
})();
