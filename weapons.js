"use strict";

const WEAPONS = {
  glock: {
    name: "Glock 19X", category: "Пистолет",
    capacity: 12, loaded: 10, reserve: 12, crate: 6,
    interval: .22, reload: .72, speed: 805, life: .86,
    offsets: [0], color: "#ffd584", flash: 21, shake: 3.2, muzzle: 12,
    parts: [
      [-5, -4, 17, 8, "#141019"], [-4, -3, 10, 6, "#b07c4e"],
      [0, -3, 11, 6, "#535264"], [1, -3, 10, 2, "#a29bad"],
      [3, -1, 3, 2, "#181623"], [10, -2, 2, 4, "#302a38"],
    ],
  },
  mossberg: {
    name: "Mossberg 500A", category: "Дробовик",
    capacity: 5, loaded: 4, reserve: 6, crate: 3,
    interval: .68, reload: 1.09, speed: 875, life: .32,
    offsets: [-.19, -.125, -.06, 0, .06, .125, .19], color: "#ff9769", flash: 38, shake: 8.5, muzzle: 25,
    parts: [
      [-13, -5, 28, 10, "#17111d"], [12, -3, 13, 6, "#141019"],
      [-12, -4, 9, 8, "#ad6749"], [-12, -4, 8, 2, "#e29c68"],
      [-3, -4, 11, 8, "#63586a"], [0, -3, 8, 2, "#aaa1af"],
      [7, -4, 8, 8, "#a3624e"], [8, -3, 5, 2, "#da9674"],
      [16, -2, 8, 3, "#817484"], [23, -2, 2, 4, "#34303e"],
    ],
  },
  p90: {
    name: "FN P90", category: "Пистолет-пулемёт",
    capacity: 22, loaded: 16, reserve: 20, crate: 10,
    interval: .09, reload: .88, speed: 850, life: .70, automatic: true, spread: .052,
    offsets: [0], color: "#9ceafa", flash: 17, shake: 1.9, muzzle: 18,
    parts: [
      [-12, -5, 25, 10, "#17131e"], [12, -2, 6, 4, "#282434"],
      [-11, -4, 22, 8, "#64667b"], [-10, -3, 8, 6, "#3b3c4e"],
      [-1, -3, 11, 4, "#9d8b63"], [1, -3, 8, 2, "#c8b279"],
      [2, 0, 4, 3, "#272633"], [10, -1, 7, 2, "#aaa9b5"],
    ],
  },
};

const WEAPON_IDS = Object.keys(WEAPONS);

if (typeof module !== "undefined" && module.exports) module.exports = { WEAPONS, WEAPON_IDS };

function drawWeaponSprite(g, id, x, y, angle, scale = 1) {
  g.save();
  g.translate(x, y);
  g.rotate(angle);
  g.scale(scale, scale);
  for (const [left, top, width, height, color] of WEAPONS[id].parts) {
    g.fillStyle = color;
    g.fillRect(left, top, width, height);
  }
  g.restore();
}
