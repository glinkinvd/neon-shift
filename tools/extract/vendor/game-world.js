"use strict";

const NeonWorld = (() => {
  const node = typeof module !== "undefined" && module.exports;
  const maps = node ? require("./expanded-zones").ZONES : ZONES;
  const arena = node ? require("./level-features").ARENA_ZONE : ARENA_ZONE;
  const { WEAPONS: weapons, WEAPON_IDS: weaponIds } = node ? require("./weapons") : { WEAPONS, WEAPON_IDS };
  const { Geometry, radius, clamp, dist, turn, direction, point, circleHits, lineIntersects } = node
    ? require("./world-geometry") : NeonGeometry;
  const AI = node ? require("./guard-ai").GuardAI : GuardAI;
  const skins = ["courier", "ember", "frost", "ultraviolet"];
  const modes = { single: "Обезвредь охрану и доберись до выхода.", coop: "Зачистите секторы и спасайте напарников по сети.", ffa: "Сетевой бой · первый до пяти побед." };
  const killLimit = 5;
  const maxPlayers = 4;
  const roles = {
    patrol: { weapon: null, range: 16, speed: 131, pathSpeed: 119 },
    shooter: { weapon: "glock", range: 205, speed: 87, pathSpeed: 91, windup: .31, recovery: 1.28, speedShot: 270, spread: [0], volley: 1, signal: "#ff629f" },
    breacher: { weapon: "mossberg", range: 132, speed: 104, pathSpeed: 105, windup: .52, recovery: 1.65, speedShot: 328, spread: [-.19, -.095, 0, .095, .19], volley: 1, signal: "#ffb06e" },
    gunner: { weapon: "p90", range: 196, speed: 80, pathSpeed: 91, windup: .40, recovery: 1.82, speedShot: 298, spread: [0], volley: 3, signal: "#7ceaff" },
  };
  const neutralInput = () => ({ x: 0, y: 0, aim: null, fireHeld: false, revive: false, assist: false });

  function profileOf(profile, index = 0) {
    return {
      id: profile.id,
      name: typeof profile.name === "string" && profile.name.trim() ? profile.name.trim().slice(0, 20) : `Игрок ${index + 1}`,
      skin: skins.includes(profile.skin) ? profile.skin : skins[index % skins.length],
      weapon: Object.hasOwn(weapons, profile.weapon) ? profile.weapon : "glock",
    };
  }

  function courier(position, profile, ffa) {
    return {
      ...position, ...profile, type: "courier", angle: -Math.PI / 2, steps: 0, stepAngle: 0, stepUntil: 0,
      weapon: ffa ? "glock" : profile.weapon,
      inventory: Object.fromEntries(weaponIds.map((id) => [id, {
        loaded: ffa && id !== "glock" ? 0 : weapons[id].loaded,
        reserve: ffa && id !== "glock" ? 0 : weapons[id].reserve,
      }])),
      health: 1, down: false, kills: 0, invulnerable: 0, reviveProgress: 0, respawnTime: 0,
      reloadTime: 0, recoil: 0, cooldown: 0, dodge: 0, dashTime: 0, dx: 0, dy: 0, slash: 0,
      input: neutralInput(), actions: [], inputAt: 0, inputSeq: 0,
    };
  }

  function publicActor(actor) {
    const result = {
      id: actor.id, x: actor.x, y: actor.y, angle: actor.angle, steps: actor.steps,
      stepAngle: actor.stepAngle, stepUntil: actor.stepUntil, type: actor.type,
      weapon: actor.weapon, recoil: actor.recoil ?? 0, slash: actor.slash ?? 0,
    };
    if (actor.fellAt !== undefined) result.fellAt = actor.fellAt;
    if (actor.type === "courier") Object.assign(result, {
      name: actor.name, skin: actor.skin, inventory: actor.inventory, health: actor.health,
      down: actor.down, kills: actor.kills, invulnerable: actor.invulnerable, dashTime: actor.dashTime,
      reloadTime: actor.reloadTime, reviveProgress: actor.reviveProgress, respawnTime: actor.respawnTime,
      inputSeq: actor.inputSeq,
    });
    else Object.assign(result, { index: actor.index, alert: actor.alert, off: actor.off,
      charge: actor.charge, aim: actor.aim, burstLeft: actor.burstLeft, state: actor.state, stunned: actor.stunned });
    return result;
  }

  class GameWorld {
    constructor(kind = "single", profiles = [{ id: 1, skin: "courier", weapon: "glock" }], stage = 0) {
      this.kind = Object.hasOwn(modes, kind) ? kind : "single";
      this.profiles = profiles.slice(0, maxPlayers).map(profileOf);
      this.clock = 0;
      this.epoch = 0;
      this.shotId = 0;
      this.events = [];
      this.score = 0;
      this.checkpoint = 0;
      this.entryStage = stage;
      this.startStage(stage);
    }

    startStage(index) {
      this.epoch++;
      this.stage = this.kind === "ffa" ? 0 : clamp(Math.floor(index), 0, maps.length - 1);
      this.zone = this.kind === "ffa" ? arena : maps[this.stage];
      this.geometry = new Geometry(this.zone, this.kind !== "ffa");
      this.exit = point(this.zone.exit);
      this.players = [];
      const positions = arena.playerSpawns.map(point);
      for (const [index, profile] of this.profiles.entries()) {
        const start = this.kind === "ffa" ? positions[index] : index === 0 ? point(this.zone.start) : this.safeNear(this.players[0]);
        const actor = courier(start, profile, this.kind === "ffa");
        if (this.kind === "ffa") actor.angle = direction(start, { x: arena.viewWidth / 2, y: arena.viewHeight / 2 });
        this.players.push(actor);
      }
      this.guards = this.zone.guards.map(([x, y, type, angle], index) => ({
        id: `g${index}`, x, y, type, angle, index, origin: { x, y }, originAngle: angle, steps: 0,
        role: roles[type], weapon: roles[type].weapon, alert: false, off: false, cooldown: 0,
        charge: 0, aim: angle, dodge: index % 2 ? 1 : -1, burstLeft: 0, burstDelay: 0,
      }));
      this.ai = new AI(this);
      for (const guard of this.guards) this.ai.initialize(guard);
      this.pickups = this.zone.supplies.map((position) => ({ ...point(position), count: 4 }));
      this.spawns = (this.zone.weaponSpawns ?? []).map(([x, y, id]) => ({ x, y, id, timer: 0 }));
      this.shots = [];
      this.remaining = this.guards.length;
      this.combo = 0;
      this.comboClock = 0;
      this.hitStop = 0;
      this.winner = null;
      this.mode = "play";
      this.events = [];
      this.emit("stage", { stage: this.stage });
    }

    restart() {
      if (this.mode === "dead") {
        this.score = this.checkpoint;
        this.startStage(this.stage);
      } else {
        this.score = this.checkpoint = 0;
        this.startStage(this.entryStage);
      }
    }

    safeNear(actor) {
      for (const distance of [38, 56, 76, 100, 125]) {
        for (let step = 0; step < 12; step++) {
          const angle = step * Math.PI / 6;
          const candidate = { x: actor.x + Math.cos(angle) * distance, y: actor.y + Math.sin(angle) * distance };
          if (!this.geometry.isSolid(candidate.x, candidate.y) && this.geometry.canMoveDirect(actor, candidate)
            && this.players.every((other) => other.down || dist(candidate, other) > 24)) return candidate;
        }
      }
      return point(this.zone.start);
    }

    removePlayer(id) {
      this.profiles = this.profiles.filter((profile) => profile.id !== id);
      this.players = this.players.filter((actor) => actor.id !== id);
      this.shots = this.shots.filter((shot) => shot.owner.id !== id);
      if (this.kind === "coop" && this.players.length && this.players.every((actor) => actor.down)) this.mode = "dead";
    }

    emit(type, data = {}) {
      this.events.push({ type, ...data });
      if (this.events.length > 500) this.events.shift();
    }

    drainEvents() {
      const events = this.events;
      this.events = [];
      return events;
    }

    setInput(id, input) {
      const actor = this.players.find((player) => player.id === id);
      if (!actor || this.mode !== "play") return;
      const x = Number.isFinite(input.x) ? clamp(input.x, -1, 1) : 0;
      const y = Number.isFinite(input.y) ? clamp(input.y, -1, 1) : 0;
      const scale = Math.max(1, Math.hypot(x, y));
      actor.input = {
        x: x / scale, y: y / scale, aim: Number.isFinite(input.aim) ? turn(0, input.aim) : null,
        fireHeld: input.fireHeld === true, revive: input.revive === true, assist: input.assist === true,
      };
      actor.inputAt = this.clock;
      actor.inputSeq = Number.isSafeInteger(input.seq) ? input.seq : actor.inputSeq;
      for (const action of Array.isArray(input.actions) ? input.actions.slice(0, 10) : []) {
        if (!action || typeof action !== "object" || actor.actions.length >= 16) continue;
        if (["fire", "strike", "dash", "reload"].includes(action.type)) actor.actions.push({ type: action.type });
        else if (action.type === "equip" && Object.hasOwn(weapons, action.weapon)) actor.actions.push({ type: "equip", weapon: action.weapon });
        else if (this.kind === "single" && action.type === "skin" && skins.includes(action.skin)) actor.actions.push({ type: "skin", skin: action.skin });
      }
    }

    targets(actor) {
      return this.kind === "ffa" ? this.players.filter((other) => other !== actor && !other.down) : this.guards.filter((guard) => !guard.off);
    }

    aim(actor, range = 420) {
      if (actor.input.assist) {
        let nearest = null;
        for (const target of this.targets(actor)) {
          const gap = dist(actor, target);
          if (gap > range || !this.geometry.canSee(actor, target)) continue;
          if (!nearest || gap < dist(actor, nearest)) nearest = target;
        }
        if (nearest) return direction(actor, nearest);
      }
      return actor.input.aim ?? actor.angle;
    }

    equip(actor, id) {
      if (actor.down || actor.weapon === id || !Object.hasOwn(weapons, id)) return;
      const stock = actor.inventory[id];
      if (this.kind === "ffa" && !stock.loaded && !stock.reserve) return;
      actor.weapon = id;
      actor.reloadTime = 0;
      actor.cooldown = Math.max(actor.cooldown, .14);
      actor.recoil = 0;
      if (this.kind !== "ffa") this.profiles.find((profile) => profile.id === actor.id).weapon = id;
      this.emit("sound", { name: "equip", id: actor.id });
    }

    reload(actor) {
      const stock = actor.inventory[actor.weapon];
      const weapon = weapons[actor.weapon];
      if (actor.down || actor.reloadTime > 0 || !stock.reserve || stock.loaded >= weapon.capacity) return;
      actor.reloadTime = weapon.reload;
      this.emit("sound", { name: "equip", id: actor.id });
    }

    finishReload(actor) {
      const stock = actor.inventory[actor.weapon];
      const count = Math.min(weapons[actor.weapon].capacity - stock.loaded, stock.reserve);
      stock.loaded += count;
      stock.reserve -= count;
      this.emit("sound", { name: "reload", id: actor.id });
    }

    launch(actor, angle, speed, friendly, color, life) {
      this.shots.push({ id: ++this.shotId, x: actor.x, y: actor.y, dx: Math.cos(angle) * speed,
        dy: Math.sin(angle) * speed, life, friendly, color, owner: actor, heavy: actor.weapon === "mossberg" });
    }

    fire(actor) {
      if (actor.down || actor.cooldown > 0 || actor.reloadTime > 0) return;
      const weapon = weapons[actor.weapon];
      const stock = actor.inventory[actor.weapon];
      if (!stock.loaded) {
        actor.cooldown = .23;
        this.emit("sound", { name: "empty", id: actor.id });
        if (stock.reserve) this.reload(actor);
        else this.emit("notice", { id: actor.id, message: "НЕТ ПАТРОНОВ · СМЕНИ ОРУЖИЕ" });
        return;
      }
      stock.loaded--;
      actor.cooldown = weapon.interval;
      actor.angle = this.aim(actor);
      const sway = weapon.spread ? (Math.random() - .5) * weapon.spread : 0;
      for (const offset of weapon.offsets) this.launch(actor, actor.angle + offset + sway, weapon.speed, true, weapon.color, weapon.life);
      actor.recoil = .12;
      this.emit("fire", { id: actor.id, x: actor.x, y: actor.y, angle: actor.angle, weapon: actor.weapon });
      this.ai.hear(actor, actor.weapon === "mossberg" ? 530 : 440);
    }

    strike(actor) {
      if (actor.down || actor.cooldown > 0) return;
      actor.angle = this.aim(actor, 61);
      actor.reloadTime = 0;
      actor.cooldown = .25;
      actor.slash = .17;
      this.emit("sound", { name: "dash", id: actor.id });
      this.kick(actor, actor.angle, 66);
      for (const target of this.targets(actor)) {
        if (dist(actor, target) > 61 || !this.geometry.clearShot(actor, target)) continue;
        if (Math.abs(turn(actor.angle, direction(actor, target))) >= 1.16) continue;
        if (this.kind === "ffa") this.damagePlayer(target, actor, actor.angle, true);
        else this.knockOutGuard(target, actor.angle, true);
      }
    }

    dash(actor) {
      if (actor.down || actor.dodge > 0) return;
      const { x, y } = actor.input;
      const angle = x || y ? Math.atan2(y, x) : actor.input.aim ?? actor.angle;
      actor.dx = Math.cos(angle);
      actor.dy = Math.sin(angle);
      actor.dashTime = .14;
      actor.dodge = .65;
      this.emit("dash", { id: actor.id, x: actor.x, y: actor.y, skin: actor.skin });
    }

    hitFixture(fixture, angle, force, silent = false) {
      if (!fixture || fixture.broken) return false;
      if (!silent && --fixture.health > 0 && !force) {
        this.emit("sound", { name: "hit" });
        return false;
      }
      fixture.broken = true;
      this.geometry.refresh();
      if (silent) return true;
      this.emit("fixture", { id: fixture.id, x: fixture.x, y: fixture.y, kind: fixture.kind, angle, force });
      this.ai.hear(fixture, fixture.kind === "glass" ? 245 : 330);
      if (fixture.kind === "door" && force) {
        this.hitStop = Math.max(this.hitStop, .045);
        for (const guard of this.guards) {
          if (!guard.off && dist(fixture, guard) < 70 && this.geometry.canSee(fixture, guard)) this.ai.stun(guard, fixture);
        }
      }
      return true;
    }

    kick(actor, angle, reach) {
      const end = { x: actor.x + Math.cos(angle) * reach, y: actor.y + Math.sin(angle) * reach };
      for (const fixture of this.geometry.fixtures) {
        if (!fixture.broken && lineIntersects(actor, end, fixture.rect) && this.geometry.canSee(actor, fixture, fixture.rect)) this.hitFixture(fixture, angle, true);
      }
    }

    openForGuard(guard, target) {
      for (const fixture of this.geometry.fixtures) {
        if (!fixture.broken && circleHits(guard.x, guard.y, 23, fixture.rect) && lineIntersects(guard, target, fixture.rect)) {
          this.hitFixture(fixture, direction(guard, target), true, fixture.kind === "door");
        }
      }
    }

    knockOutGuard(guard, angle, heavy = false) {
      if (guard.off) return;
      guard.off = true;
      guard.fellAt = this.clock;
      this.remaining--;
      this.combo++;
      this.comboClock = 3.2;
      const reward = 100 * this.combo;
      this.score += reward;
      this.emit("guardDown", { x: guard.x, y: guard.y, angle, heavy, reward });
      if (guard.weapon) this.pickups.push({ x: guard.x, y: guard.y, count: 2 });
      this.hitStop = Math.max(this.hitStop, heavy ? .075 : .035);
      if (this.remaining === 0) {
        for (const shot of this.shots) if (!shot.friendly) shot.life = 0;
        this.emit("notice", { message: "ШЛЮЗ ОТКРЫТ" });
        this.emit("sound", { name: "clear" });
      }
    }

    damagePlayer(actor, source, angle, heavy = false) {
      if (actor.down || actor.dashTime > 0 || actor.invulnerable > 0 || this.mode !== "play") return;
      actor.down = true;
      actor.health = 0;
      actor.fellAt = this.clock;
      actor.respawnTime = this.kind === "ffa" ? 2 : 9;
      actor.reviveProgress = 0;
      actor.dashTime = actor.slash = actor.reloadTime = 0;
      actor.actions = [];
      this.hitStop = Math.max(this.hitStop, .065);
      this.emit("playerDown", { id: actor.id, x: actor.x, y: actor.y, angle, heavy, source: source?.id });
      if (this.kind === "single" || this.kind === "coop" && this.players.every((player) => player.down)) {
        this.mode = "dead";
      } else if (this.kind === "ffa") {
        if (source && source !== actor && this.players.includes(source)) source.kills++;
        if (source?.kills >= killLimit) {
          this.winner = source.id;
          this.mode = "done";
          this.emit("sound", { name: "clear" });
        }
      }
    }

    revive(actor, at, resetKit) {
      if (resetKit) {
        const kills = actor.kills;
        const profile = this.profiles.find((item) => item.id === actor.id);
        Object.assign(actor, courier(at, profile, true));
        actor.kills = kills;
      } else Object.assign(actor, at);
      delete actor.fellAt;
      actor.health = 1;
      actor.down = false;
      actor.respawnTime = actor.reviveProgress = 0;
      actor.invulnerable = 1.4;
      actor.cooldown = .2;
      this.emit("revive", { id: actor.id, x: actor.x, y: actor.y });
    }

    updateRespawns(dt) {
      for (const actor of this.players) {
        actor.invulnerable = Math.max(0, actor.invulnerable - dt);
        if (!actor.down) continue;
        actor.respawnTime -= dt;
        if (this.kind === "coop") {
          const living = this.players.filter((player) => !player.down);
          const rescuer = living.find((player) => player.input.revive && dist(actor, player) < 52 && this.geometry.clearShot(actor, player));
          actor.reviveProgress = rescuer ? actor.reviveProgress + dt : 0;
          if (actor.reviveProgress >= 1.1) this.revive(actor, { x: actor.x, y: actor.y }, false);
          else if (actor.respawnTime <= 0 && living.length) this.revive(actor, this.safeNear(living[0]), false);
        } else if (this.kind === "ffa" && actor.respawnTime <= 0) {
          const spawns = arena.playerSpawns.map(point);
          const opponents = this.players.filter((other) => other !== actor && !other.down);
          const distance = (spawn) => Math.min(...opponents.map((other) => dist(spawn, other)));
          this.revive(actor, spawns.reduce((best, candidate) => distance(candidate) > distance(best) ? candidate : best), true);
        }
      }
    }

    updatePickups(dt) {
      for (const spawn of this.spawns) {
        spawn.timer = Math.max(0, spawn.timer - dt);
        if (spawn.timer > 0) continue;
        const actor = this.players.find((player) => !player.down && dist(player, spawn) < 23);
        if (!actor) continue;
        const weapon = weapons[spawn.id];
        actor.inventory[spawn.id] = { loaded: weapon.capacity, reserve: weapon.reserve };
        actor.weapon = spawn.id;
        actor.reloadTime = 0;
        actor.cooldown = Math.max(actor.cooldown, .14);
        spawn.timer = 7;
        this.emit("pickup", { id: actor.id, x: spawn.x, y: spawn.y, color: weapon.color });
      }
      this.pickups = this.pickups.filter((pickup) => {
        const actor = this.players.find((player) => !player.down && dist(player, pickup) <= 20
          && player.inventory[player.weapon].reserve < weapons[player.weapon].capacity * 2);
        if (!actor) return true;
        const weapon = weapons[actor.weapon];
        const stock = actor.inventory[actor.weapon];
        stock.reserve = Math.min(weapon.capacity * 2, stock.reserve + Math.ceil(weapon.crate * pickup.count / 4));
        this.emit("pickup", { id: actor.id, x: pickup.x, y: pickup.y, color: "#74e9ff" });
        return false;
      });
    }

    shootGuard(guard) {
      const role = guard.role;
      const variation = ((role.volley - 1) / 2 - guard.burstLeft) * .046;
      for (const offset of role.spread) {
        this.launch(guard, guard.aim + offset + variation, role.speedShot + Math.min(this.stage, 3) * 13, false, role.signal, guard.type === "breacher" ? .53 : .92);
      }
      guard.recoil = .12;
      this.emit("fire", { id: guard.id, x: guard.x, y: guard.y, angle: guard.aim, weapon: guard.weapon });
      this.ai.hear(guard, guard.weapon === "mossberg" ? 440 : 340);
    }

    updateShots(dt) {
      for (const shot of this.shots) {
        if (shot.life <= 0) continue;
        const segments = Math.max(1, Math.ceil(Math.hypot(shot.dx, shot.dy) * dt / 4));
        const segment = dt / segments;
        const angle = Math.atan2(shot.dy, shot.dx);
        for (let i = 0; i < segments; i++) {
          shot.x += shot.dx * segment;
          shot.y += shot.dy * segment;
          if (this.geometry.isSolid(shot.x, shot.y, 1)) {
            const fixture = this.geometry.fixtures.find((item) => !item.broken && circleHits(shot.x, shot.y, 1, item.rect));
            if (fixture) {
              this.hitFixture(fixture, angle, false);
              if (fixture.kind === "glass" && fixture.broken && !this.geometry.isSolid(shot.x, shot.y, 1)) continue;
            }
            this.emit("impact", { x: shot.x, y: shot.y, angle, color: shot.color });
            shot.life = 0;
            break;
          }
          if (shot.friendly && this.kind !== "ffa") {
            const hit = this.guards.find((guard) => !guard.off && dist(guard, shot) < 13);
            if (hit) {
              this.knockOutGuard(hit, angle, shot.heavy);
              shot.life = 0;
              break;
            }
          } else {
            const hit = this.players.find((actor) => actor !== shot.owner && !actor.down && actor.dashTime <= 0 && actor.invulnerable <= 0 && dist(actor, shot) < radius);
            if (hit) {
              shot.life = 0;
              this.damagePlayer(hit, shot.owner, angle, shot.heavy);
              if (this.mode !== "play") return;
              break;
            }
          }
        }
        shot.life -= dt;
      }
      this.shots = this.shots.filter((shot) => shot.life > 0);
    }

    updateActor(actor, dt) {
      if (actor.down) {
        actor.actions = [];
        return;
      }
      if (this.clock - actor.inputAt > .5) actor.input = neutralInput();
      actor.cooldown = Math.max(0, actor.cooldown - dt);
      if (actor.reloadTime > 0) {
        actor.reloadTime = Math.max(0, actor.reloadTime - dt);
        if (actor.reloadTime === 0) this.finishReload(actor);
      }
      actor.recoil = Math.max(0, actor.recoil - dt);
      actor.dodge = Math.max(0, actor.dodge - dt);
      actor.slash = Math.max(0, actor.slash - dt);
      for (const action of actor.actions.splice(0)) {
        if (this.mode !== "play") break;
        if (action.type === "equip") this.equip(actor, action.weapon);
        else if (action.type === "skin") {
          actor.skin = action.skin;
          this.profiles.find((profile) => profile.id === actor.id).skin = action.skin;
        }
        else if (action.type === "reload") this.reload(actor);
        else if (action.type === "dash") this.dash(actor);
        else if (action.type === "fire") this.fire(actor);
        else if (action.type === "strike") this.strike(actor);
      }
      if (actor.dashTime > 0) {
        actor.dashTime = Math.max(0, actor.dashTime - dt);
        this.kick(actor, Math.atan2(actor.dy, actor.dx), 18 + 600 * dt);
        this.geometry.move(actor, actor.dx * 600 * dt, actor.dy * 600 * dt, this.clock);
      } else {
        const { x, y, aim } = actor.input;
        this.geometry.move(actor, x * 214 * dt, y * 214 * dt, this.clock);
        if (actor.slash <= 0 && aim === null && (x || y)) actor.angle = Math.atan2(y, x);
      }
      if (actor.slash <= 0 && actor.input.aim !== null) actor.angle = actor.input.aim;
      if (actor.input.fireHeld && weapons[actor.weapon].automatic) this.fire(actor);
    }

    tick(dt) {
      this.clock += dt;
      if (this.mode !== "play") return;
      if (this.hitStop > 0) {
        this.hitStop = Math.max(0, this.hitStop - dt);
        return;
      }
      if (this.comboClock > 0 && (this.comboClock -= dt) <= 0) this.combo = 0;
      this.updateRespawns(dt);
      for (const actor of this.players) {
        this.updateActor(actor, dt);
        if (this.mode !== "play") return;
      }
      for (const guard of this.guards) {
        this.ai.update(guard, dt);
        if (this.mode !== "play") return;
      }
      this.updateShots(dt);
      if (this.mode !== "play") return;
      this.updatePickups(dt);
      if (this.kind !== "ffa" && this.remaining === 0 && this.players.length
        && this.players.every((actor) => !actor.down && dist(actor, this.exit) < (this.kind === "coop" ? 52 : 25))) {
        this.score += 500;
        this.checkpoint = this.score;
        if (this.stage === maps.length - 1) {
          this.mode = "done";
          this.emit("sound", { name: "clear" });
        } else this.startStage(this.stage + 1);
      }
    }

    snapshot() {
      return {
        kind: this.kind, epoch: this.epoch, clock: this.clock, stage: this.stage, mode: this.mode,
        score: this.score, combo: this.combo, remaining: this.remaining, winner: this.winner,
        players: this.players.map(publicActor), guards: this.guards.map(publicActor),
        pickups: this.pickups, spawns: this.spawns,
        fixtures: this.geometry.fixtures.map(({ id, broken, health }) => ({ id, broken, health })),
        shots: this.shots.filter((shot) => shot.life > 0).map(({ id, x, y, dx, dy, life, friendly, color }) =>
          ({ id, x, y, dx, dy, life, friendly, color })),
      };
    }
  }

  return { GameWorld, modes, roles, skins, weaponIds, killLimit, maxPlayers, profileOf };
})();

if (typeof module !== "undefined" && module.exports) module.exports = NeonWorld;
