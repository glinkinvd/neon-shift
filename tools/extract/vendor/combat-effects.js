"use strict";

// Each sector owns one transparent world-sized decal texture. Settled effects
// are painted once, so their number does not increase per-frame drawing cost.
class CombatDecals {
  constructor(width, height, reduced) {
    this.canvas = document.createElement("canvas");
    this.canvas.width = width;
    this.canvas.height = height;
    this.g = this.canvas.getContext("2d");
    this.reduced = reduced;
    this.reset();
  }

  reset() {
    this.g.clearRect(0, 0, this.canvas.width, this.canvas.height);
    this.particles = [];
  }

  blot(x, y, rx, ry, angle, color) {
    const g = this.g;
    g.fillStyle = color;
    g.beginPath();
    g.ellipse(x, y, rx, ry, angle, 0, Math.PI * 2);
    g.fill();
  }

  blood(x, y, angle, heavy) {
    this.blot(x, y, heavy ? 23 : 15, 11, angle, "#490d25dc");
    this.blot(x + Math.cos(angle) * 7, y + Math.sin(angle) * 7, 13, 8, angle, "#931932ce");
    this.blot(x - 2, y + 3, 5, 3, angle, "#ca3546b5");
    const count = this.reduced ? 7 : heavy ? 29 : 18;
    for (let i = 0; i < count; i++) {
      const direction = angle + (Math.random() - .5) * 1.65;
      const speed = 42 + Math.random() * (heavy ? 270 : 190);
      this.particles.push({
        x, y, dx: Math.cos(direction) * speed, dy: Math.sin(direction) * speed,
        life: .12 + Math.random() * .28, size: 1 + Math.random() * 3.2,
        color: i % 3 ? "#a81e38" : "#e2424b", blood: true, angle: direction,
      });
    }
    this.cap();
  }

  debris(x, y, angle, color, count = 9) {
    for (let i = 0; i < count; i++) {
      const direction = angle + (Math.random() - .5) * 2.4;
      const speed = 40 + Math.random() * 145;
      this.particles.push({
        x, y, dx: Math.cos(direction) * speed, dy: Math.sin(direction) * speed,
        life: .18 + Math.random() * .36, size: 1.5 + Math.random() * 3,
        color, blood: false, angle: direction,
      });
    }
    this.cap();
  }

  cap() {
    if (this.particles.length > 420) {
      for (const particle of this.particles.splice(0, this.particles.length - 420)) this.settle(particle);
    }
  }

  settle(particle) {
    const { x, y, size, angle, color, blood } = particle;
    if (blood) {
      this.blot(x, y, size * 1.7, size * .72, angle, color + "bd");
      return;
    }
    this.g.save();
    this.g.translate(x, y);
    this.g.rotate(angle);
    this.g.fillStyle = color;
    this.g.fillRect(-size / 2, -1, size, 2);
    this.g.restore();
  }

  casing(casing) {
    const g = this.g;
    g.save();
    g.translate(casing.x, casing.y);
    g.rotate(casing.angle);
    const length = casing.large ? 7 : 4;
    box(g, "#190f1c99", -1, 0, length + 2, 3);
    box(g, casing.large ? "#be4968" : "#b9985e", 0, -1, length, 2);
    box(g, "#ffe0a2", 0, -1, 2, 1);
    g.restore();
  }

  impact(x, y) {
    box(this.g, "#160e20cc", x - 3, y - 2, 6, 4);
    box(this.g, "#786172a6", x - 2, y - 1, 2, 1);
  }

  update(dt, solid) {
    const active = [];
    for (const particle of this.particles) {
      const x = particle.x + particle.dx * dt;
      const y = particle.y + particle.dy * dt;
      particle.life -= dt;
      if (solid(x, y, 1)) {
        // Stamp the impact against the wall itself.
        particle.x = x;
        particle.y = y;
        this.settle(particle);
      } else {
        particle.x = x;
        particle.y = y;
        particle.dx *= Math.exp(-4 * dt);
        particle.dy *= Math.exp(-4 * dt);
        if (particle.life <= 0) this.settle(particle);
        else active.push(particle);
      }
    }
    this.particles = active;
  }

  paintAir(g) {
    for (const particle of this.particles) {
      g.fillStyle = particle.color;
      g.fillRect(particle.x, particle.y, particle.size, particle.size);
    }
  }
}
