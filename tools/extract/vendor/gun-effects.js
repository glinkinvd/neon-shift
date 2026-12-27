"use strict";

class GunEffects {
  constructor(reduced, decals) {
    this.reduced = reduced;
    this.decals = decals;
    this.reset();
  }

  reset() {
    this.bursts = [];
    this.cases = [];
    this.marks = [];
  }

  shoot(actor, angle, weapon) {
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const grip = 11;
    const reach = 14 + weapon.muzzle;
    const x = actor.x + cos * reach - sin * grip;
    const y = actor.y + sin * reach + cos * grip;
    this.bursts.push({ x, y, angle, cos, sin, size: weapon.flash, color: weapon.color, age: 0 });
    if (this.reduced) return;
    const large = weapon === WEAPONS.mossberg;
    this.cases.push({
      x: actor.x + cos * 10 - sin * grip, y: actor.y + sin * 10 + cos * grip,
      dx: cos * 18 - sin * 109, dy: sin * 18 + cos * 109,
      angle: angle + Math.random() * 2, life: 9, large,
    });
    if (this.cases.length > 64) {
      const oldest = this.cases.shift();
      this.decals?.casing(oldest);
    }
  }

  impact(x, y, color) {
    this.decals?.impact(x, y);
    this.marks.push({ x, y, color, age: 0 });
    if (this.marks.length > 90) this.marks.shift();
  }

  update(dt, solid) {
    for (const effect of this.bursts) effect.age += dt;
    this.bursts = this.bursts.filter((effect) => effect.age < (this.reduced ? .065 : .39));
    for (const mark of this.marks) mark.age += dt;
    this.marks = this.marks.filter((mark) => mark.age < .12);
    for (const casing of this.cases) {
      casing.life -= dt;
      const speed = Math.hypot(casing.dx, casing.dy);
      if (speed < 2) continue;
      const x = casing.x + casing.dx * dt;
      const y = casing.y + casing.dy * dt;
      if (solid(x, casing.y, 1)) casing.dx *= -.4;
      else casing.x = x;
      if (solid(casing.x, y, 1)) casing.dy *= -.4;
      else casing.y = y;
      const friction = Math.exp(-7 * dt);
      casing.dx *= friction;
      casing.dy *= friction;
      casing.angle += speed * dt * .16;
    }
    this.cases = this.cases.filter((casing) => {
      if (casing.life > 0 && Math.hypot(casing.dx, casing.dy) >= 2) return true;
      this.decals?.casing(casing);
      return false;
    });
  }

  paintFloor(g) {
    g.save();
    for (const casing of this.cases) {
      g.save();
      g.globalAlpha = Math.min(.95, casing.life);
      g.translate(casing.x, casing.y);
      g.rotate(casing.angle);
      const length = casing.large ? 7 : 4;
      box(g, "#190f1c99", -1, 0, length + 2, 3);
      box(g, casing.large ? "#be4968" : "#b9985e", 0, -1, length, 2);
      box(g, "#ffe0a2", 0, -1, 2, 1);
      g.restore();
    }
    g.restore();
  }

  paintAir(g) {
    g.save();
    for (const mark of this.marks) {
      if (mark.age >= .12) continue;
      g.globalAlpha = (.12 - mark.age) * 5;
      g.strokeStyle = mark.color;
      g.lineWidth = 1.5;
      g.beginPath();
      g.arc(mark.x, mark.y, 3 + mark.age * 85, 0, Math.PI * 2);
      g.stroke();
    }
    for (const effect of this.bursts) {
      const { x, y, angle, size, age, color, cos, sin } = effect;
      if (!this.reduced && age > .035) {
        const drift = age * 57;
        g.globalAlpha = Math.max(0, .28 * (1 - age / .39));
        glow(g, x + cos * drift, y + sin * drift - drift * .2, 10 + drift * .55, "#dbc4d6");
      }
      if (age >= .068) continue;
      const alpha = 1 - age / .068;
      g.globalAlpha = alpha * (this.reduced ? .28 : .70);
      glow(g, x, y, this.reduced ? 15 : size * 1.45, color);
      if (this.reduced) continue;
      g.save();
      g.translate(x, y);
      g.rotate(angle);
      g.globalAlpha = alpha;
      g.fillStyle = color;
      g.beginPath();
      g.moveTo(-5, 0);
      g.lineTo(size * .31, -size * .24);
      g.lineTo(size * .26, -size * .12);
      g.lineTo(size, 0);
      g.lineTo(size * .26, size * .12);
      g.lineTo(size * .31, size * .24);
      g.closePath();
      g.fill();
      box(g, "#fff6dc", -2, -2, size * .48, 4);
      g.restore();
    }
    g.restore();
  }
}
