"use strict";

const GUARD_STATE = Object.freeze({
  PATROL: "Patrol", INVESTIGATE: "Investigate", CHASE: "Alert/Chase",
  ATTACK: "Attack", COVER: "Take Cover",
});

const GuardAI = (() => {
  const { dist, turn, direction, clamp, lineIntersects, radius: RADIUS, cells: CELLS } =
    typeof module !== "undefined" && module.exports ? require("./world-geometry") : NeonGeometry;
  return class GuardAI {
    constructor(world) {
      this.world = world;
      this.geometry = world.geometry;
      this.flows = new Map();
    }

    initialize(guard) {
      guard.state = GUARD_STATE.PATROL;
      guard.lastKnown = null;
      guard.reaction = 0;
      guard.stunned = 0;
      guard.patrolStep = 0;
      guard.patrolWait = .4 + guard.index % 3 * .32;
      guard.memory = 0;
      guard.cover = null;
    }

    change(guard, state) {
      guard.state = state;
      guard.alert = state !== GUARD_STATE.PATROL;
    }

    investigate(guard, point) {
      guard.lastKnown = { x: point.x, y: point.y };
      guard.memory = 5;
      this.change(guard, GUARD_STATE.INVESTIGATE);
      guard.reaction = .24 + guard.index % 3 * .07;
    }

    hear(source, radius) {
      for (const guard of this.world.guards) {
        if (guard.off || guard === source || guard.stunned > 0) continue;
        if (guard.state !== GUARD_STATE.PATROL && guard.state !== GUARD_STATE.INVESTIGATE) continue;
        const gap = dist(guard, source);
        if (gap > radius) continue;
        const barriers = this.geometry.obstaclesAlong(guard, source).filter((rect) => lineIntersects(guard, source, rect));
        const transmission = barriers.reduce((power, rect) => power * (this.geometry.byRect.has(rect) ? .86 : .74), 1);
        if (gap < radius * Math.max(.22, transmission)) this.investigate(guard, source);
      }
    }

    stun(guard, point) {
      this.investigate(guard, point);
      guard.stunned = 1.15;
      guard.charge = 0;
      guard.burstLeft = 0;
      guard.cooldown = .65;
    }

    perceive(guard) {
      const active = guard.state !== GUARD_STATE.PATROL;
      const extent = active ? 335 : 265;
      const cone = active ? 1.4 : 1.08;
      let target = null;
      for (const actor of this.world.players) {
        if (actor.down || actor.fellAt !== undefined || actor.invulnerable > 0) continue;
        const gap = dist(guard, actor);
        if (gap > extent || (target && gap >= dist(guard, target))) continue;
        if (gap > 48 && Math.abs(turn(guard.angle, direction(guard, actor))) > cone) continue;
        if (this.geometry.canSee(guard, actor)) target = actor;
      }
      return target;
    }

    face(guard, heading, dt) {
      if (Math.abs(turn(guard.angle, heading)) > .65) guard.stepUntil = this.world.clock;
      guard.angle += clamp(turn(guard.angle, heading), -dt * 10, dt * 10);
    }

    walk(guard, target, dt, speed) {
      const heading = direction(guard, target);
      this.face(guard, heading, dt);
      // Pivot before walking. Never animate a backward step during a turn.
      if (Math.abs(turn(guard.angle, heading)) > .38) return;
      this.world.openForGuard(guard, target);
      const distance = Math.min(speed * dt, dist(guard, target));
      const x = guard.x;
      const y = guard.y;
      this.geometry.move(guard, Math.cos(heading) * distance, Math.sin(heading) * distance, this.world.clock);
      if (Math.hypot(guard.x - x, guard.y - y) > .05) {
        // Wall sliding can alter the actual vector. Keep the body facing forward.
        if (Math.abs(turn(guard.angle, guard.stepAngle)) > .65) guard.angle = guard.stepAngle;
        else this.face(guard, guard.stepAngle, dt);
      }
    }

    flow(target) {
      const { open, links } = this.geometry.navigation;
      let root = this.geometry.cellOf(target);
      if (!open[root]) root = links[root]?.[0];
      if (root === undefined) return null;
      if (this.flows.has(root)) return this.flows.get(root);
      const next = new Int32Array(CELLS).fill(-1);
      const queue = new Int32Array(CELLS);
      next[root] = root;
      queue[0] = root;
      let tail = 1;
      for (let head = 0; head < tail; head++) {
        const cell = queue[head];
        for (const near of links[cell]) {
          if (next[near] !== -1) continue;
          next[near] = cell;
          queue[tail++] = near;
        }
      }
      if (this.flows.size >= 24) this.flows.delete(this.flows.keys().next().value);
      this.flows.set(root, next);
      return next;
    }

    follow(guard, target, dt, speed) {
      if (!target || dist(guard, target) < 3) return;
      if (this.geometry.canMoveDirect(guard, target)) {
        this.walk(guard, target, dt, speed);
        return;
      }
      const flow = this.flow(target);
      if (!flow) return;
      const current = this.geometry.cellOf(guard);
      let step = flow[current];
      if (step < 0) step = this.geometry.navigation.links[current]?.find((cell) => flow[cell] >= 0);
      if (step === undefined || step < 0) return;
      if (step === current) {
        this.walk(guard, target, dt, speed);
        return;
      }
      const waypoint = this.geometry.cellPoint(step);
      const center = this.geometry.cellPoint(current);
      if (this.geometry.navigation.open[current] && dist(guard, center) > 3 && !this.geometry.canMoveDirect(guard, waypoint)) this.walk(guard, center, dt, speed);
      else this.walk(guard, waypoint, dt, speed);
    }

    patrol(guard, dt) {
      if (guard.patrolWait > 0) {
        guard.patrolWait -= dt;
        this.face(guard, guard.patrolHeading ?? guard.angle + guard.dodge * .8, dt * .34);
        return;
      }
      if (!guard.patrolPoint || dist(guard, guard.patrolPoint) < 5) {
        guard.patrolStep++;
        guard.patrolWait = .65 + guard.index % 4 * .2;
        const heading = guard.originAngle + guard.patrolStep * Math.PI / 2 * guard.dodge;
        guard.patrolHeading = heading;
        const distance = guard.weapon ? 38 : 57;
        const point = { x: guard.origin.x + Math.cos(heading) * distance, y: guard.origin.y + Math.sin(heading) * distance };
        guard.patrolPoint = this.geometry.isSolid(point.x, point.y, RADIUS, true) ? guard.origin : point;
        return;
      }
      this.follow(guard, guard.patrolPoint, dt, guard.weapon ? 34 : 43);
    }

    findCover(guard, target) {
      const away = direction(target, guard);
      // Pick a traversable concealed spot slightly off the direct attack line.
      for (const radius of [68, 105, 145]) {
        for (const offset of [guard.dodge * 1.05, -guard.dodge * 1.05, 0, guard.dodge * 1.8]) {
          const heading = away + offset;
          const point = { x: guard.x + Math.cos(heading) * radius, y: guard.y + Math.sin(heading) * radius };
          if (this.geometry.isSolid(point.x, point.y, RADIUS) || this.geometry.canSee(target, point) || !this.geometry.canMoveDirect(guard, point)) continue;
          return point;
        }
      }
      return null;
    }

    flank(guard, target) {
      if (guard.index % 3 !== 1 || !guard.weapon) return target;
      const heading = direction(target, guard) + guard.dodge * 1.15;
      const point = { x: target.x + Math.cos(heading) * 112, y: target.y + Math.sin(heading) * 112 };
      if (this.geometry.isSolid(point.x, point.y, RADIUS, true) || !this.geometry.canSee(point, target) || dist(guard, point) < 28) return target;
      return point;
    }

    update(guard, dt) {
      if (guard.off) return;
      guard.recoil = Math.max(0, (guard.recoil ?? 0) - dt);
      guard.cooldown -= dt;
      if (guard.stunned > 0) {
        guard.stunned -= dt;
        return;
      }
      const seen = this.perceive(guard);
      if (seen) {
        guard.lastKnown = { x: seen.x, y: seen.y };
        guard.memory = 6;
        if (guard.state === GUARD_STATE.PATROL || guard.state === GUARD_STATE.INVESTIGATE) {
          this.change(guard, GUARD_STATE.CHASE);
          guard.reaction = Math.max(guard.reaction, .25 + guard.index % 4 * .075 - this.world.stage * .025);
        }
      } else {
        guard.memory = Math.max(0, guard.memory - dt);
      }
      if (guard.state === GUARD_STATE.PATROL) {
        this.patrol(guard, dt);
        return;
      }
      if (guard.reaction > 0) {
        guard.reaction -= dt;
        if (guard.lastKnown) this.face(guard, direction(guard, guard.lastKnown), dt);
        return;
      }
      if (guard.state === GUARD_STATE.ATTACK) {
        this.attack(guard, dt, seen);
        return;
      }
      if (guard.state === GUARD_STATE.COVER) {
        if (guard.cover && dist(guard, guard.cover) > 5 && guard.coverTime > 0) {
          this.follow(guard, guard.cover, dt, guard.role.pathSpeed);
        } else if (guard.lastKnown) this.face(guard, direction(guard, guard.lastKnown), dt);
        guard.coverTime -= dt;
        if (guard.coverTime <= 0) this.change(guard, GUARD_STATE.CHASE);
        return;
      }
      if (!seen && (!guard.lastKnown || guard.memory <= 0 || dist(guard, guard.lastKnown) < 13)) {
        this.face(guard, guard.angle + guard.dodge * .7, dt * .35);
        if (guard.memory <= 0 || !guard.lastKnown) {
          guard.patrolPoint = guard.origin;
          this.change(guard, GUARD_STATE.PATROL);
        } else this.change(guard, GUARD_STATE.INVESTIGATE);
        return;
      }
      const role = guard.role;
      const gap = seen ? dist(guard, seen) : Infinity;
      if (seen && guard.weapon && gap <= role.range && guard.cooldown <= 0 && this.geometry.clearShot(guard, seen)) {
        this.face(guard, direction(guard, seen), dt);
        if (Math.abs(turn(guard.angle, direction(guard, seen))) < .12) {
          guard.aim = direction(guard, seen);
          guard.charge = role.windup;
          this.change(guard, GUARD_STATE.ATTACK);
        }
        return;
      }
      if (seen && !guard.weapon && gap < 18 && guard.cooldown <= 0) {
        this.face(guard, direction(guard, seen), dt);
        guard.aim = direction(guard, seen);
        guard.charge = .17;
        this.change(guard, GUARD_STATE.ATTACK);
        return;
      }
      const goal = seen ? this.flank(guard, seen) : guard.lastKnown;
      const speed = seen ? role.speed : role.pathSpeed;
      if (!seen || gap > role.range || !this.geometry.clearShot(guard, seen) || goal !== seen) {
        this.follow(guard, goal, dt, speed + (guard.weapon ? 0 : this.world.stage * 6));
      } else this.face(guard, direction(guard, seen), dt);
    }

    attack(guard, dt, seen) {
      if (guard.charge > 0) {
        guard.charge -= dt;
        if (guard.charge > 0) return;
        if (guard.weapon) {
          guard.burstLeft = guard.role.volley - 1;
          guard.burstDelay = .115;
          this.world.shootGuard(guard);
        } else if (seen && dist(guard, seen) < 22 && Math.abs(turn(guard.aim, direction(guard, seen))) < .8) {
          this.world.damagePlayer(seen, guard, guard.aim, true);
        }
      } else if (guard.burstLeft > 0) {
        guard.burstDelay -= dt;
        if (guard.burstDelay > 0) return;
        guard.burstLeft--;
        guard.burstDelay = .115;
        this.world.shootGuard(guard);
      }
      if (guard.burstLeft > 0) return;
      guard.cooldown = (guard.role.recovery ?? .65) - Math.min(this.world.stage, 4) * .06;
      const cover = guard.weapon && seen && guard.index % 3 !== 0 ? this.findCover(guard, seen) : null;
      if (cover) {
        guard.cover = cover;
        guard.coverTime = dist(guard, cover) / guard.role.pathSpeed + .65;
        this.change(guard, GUARD_STATE.COVER);
      } else this.change(guard, GUARD_STATE.CHASE);
    }
  };
})();

if (typeof module !== "undefined" && module.exports) module.exports = { GuardAI, GUARD_STATE };
