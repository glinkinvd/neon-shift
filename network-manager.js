"use strict";

class SnapshotInterpolator {
  constructor() {
    this.reset();
  }

  reset() {
    this.samples = [];
    this.offset = null;
  }

  push(state, now = performance.now()) {
    const last = this.samples.at(-1);
    if (last && (last.epoch !== state.epoch || last.kind !== state.kind || state.clock < last.clock)) this.reset();
    const offset = state.clock - now / 1000;
    this.offset = this.offset === null ? offset : this.offset * .9 + offset * .1;
    if (this.samples.at(-1)?.clock === state.clock) this.samples.pop();
    this.samples.push(state);
    if (this.samples.length > 12) this.samples.shift();
  }

  sample(now = performance.now()) {
    const latest = this.samples.at(-1);
    if (!latest || this.samples.length < 2) return latest;
    const target = Math.max(this.samples[0].clock, Math.min(latest.clock, now / 1000 + this.offset - .065));
    const right = Math.max(1, this.samples.findIndex((state) => state.clock >= target));
    const before = this.samples[right - 1];
    const after = this.samples[right];
    const amount = Math.max(0, Math.min(1, (target - before.clock) / Math.max(.001, after.clock - before.clock)));
    const interpolate = (previous, next, current, angular = false) => {
      if (!Number.isFinite(previous) || !Number.isFinite(next)) return current;
      const difference = angular ? Math.atan2(Math.sin(next - previous), Math.cos(next - previous)) : next - previous;
      return previous + difference * amount;
    };
    const positions = (key) => {
      const older = new Map(before[key].map((entity) => [entity.id, entity]));
      const newer = new Map(after[key].map((entity) => [entity.id, entity]));
      return latest[key].map((entity) => {
        const a = older.get(entity.id);
        const b = newer.get(entity.id);
        if (!a || !b || a.down !== b.down || b.down !== entity.down || a.off !== b.off || b.off !== entity.off
          || Math.hypot(a.x - b.x, a.y - b.y) > 140 || Math.hypot(b.x - entity.x, b.y - entity.y) > 140) return entity;
        const result = {
          ...entity, x: a.x + (b.x - a.x) * amount, y: a.y + (b.y - a.y) * amount,
        };
        if (key !== "shots") {
          result.angle = interpolate(a.angle, b.angle, entity.angle, true);
          result.steps = interpolate(a.steps, b.steps, entity.steps, true);
        }
        return result;
      });
    };
    return { ...latest, clock: Math.max(before.clock, target), players: positions("players"), guards: positions("guards"), shots: positions("shots") };
  }
}

class NetworkManager {
  constructor(callbacks) {
    this.callbacks = callbacks;
    this.interpolator = new SnapshotInterpolator();
    this.socket = null;
    this.room = null;
    this.url = "";
    this.sequence = 0;
    this.lastInput = 0;
    this.lastSnapshot = 0;
  }

  static defaultURL() {
    const protocol = location.protocol === "https:" ? "wss:" : "ws:";
    return location.host ? `${protocol}//${location.host}/ws` : "ws://localhost:8765/ws";
  }

  static normalizeURL(value) {
    const raw = value.trim() || NetworkManager.defaultURL();
    const url = new URL(raw.includes("://") ? raw : `ws://${raw}`);
    if (url.protocol === "http:") url.protocol = "ws:";
    if (url.protocol === "https:") url.protocol = "wss:";
    if (!["ws:", "wss:"].includes(url.protocol)) throw new Error("Укажите адрес WebSocket.");
    if (url.pathname === "/") url.pathname = "/ws";
    return url.href;
  }

  get connected() {
    return this.socket?.readyState === WebSocket.OPEN;
  }

  get host() {
    return Boolean(this.room && this.room.selfId === this.room.hostId);
  }

  open(value, request) {
    let url;
    try { url = NetworkManager.normalizeURL(value); }
    catch {
      this.callbacks.error("Некорректный адрес сервера.");
      return;
    }
    if (this.connected && this.url === url) {
      this.send(request);
      return;
    }
    this.disconnect();
    this.url = url;
    this.callbacks.status("ПОДКЛЮЧЕНИЕ…", "pending");
    let socket;
    try { socket = new WebSocket(url); }
    catch {
      this.callbacks.error("Не удалось открыть соединение.");
      return;
    }
    this.socket = socket;
    const timeout = setTimeout(() => {
      if (this.socket === socket && socket.readyState === WebSocket.CONNECTING) {
        this.disconnect();
        this.callbacks.error("Сервер не ответил. Проверьте адрес и запуск сервера.");
      }
    }, 5000);
    socket.addEventListener("open", () => {
      clearTimeout(timeout);
      if (this.socket !== socket) return;
      this.callbacks.status("СЕРВЕР НА СВЯЗИ", "connected");
      this.send(request);
    });
    socket.addEventListener("message", (event) => {
      if (this.socket !== socket) return;
      let message;
      try { message = JSON.parse(event.data); }
      catch { return; }
      this.receive(message);
    });
    socket.addEventListener("error", () => {
      if (this.socket === socket) this.callbacks.error("Сервер недоступен. Проверьте адрес и запуск сервера.");
    });
    socket.addEventListener("close", () => {
      clearTimeout(timeout);
      if (this.socket !== socket) return;
      this.socket = null;
      this.room = null;
      this.interpolator.reset();
      this.callbacks.disconnected();
    });
  }

  receive(message) {
    if (message.type === "error") this.callbacks.error(message.message);
    else if (message.type === "room") {
      if (!this.room || message.round !== this.room.round || message.code !== this.room.code || !message.playing) {
        this.interpolator.reset();
        this.lastInput = 0;
      }
      this.room = message;
      this.callbacks.room(message);
    } else if (message.type === "snapshot" && this.room?.playing && message.round === this.room.round) {
      this.lastSnapshot = performance.now();
      this.interpolator.push(message.state, this.lastSnapshot);
      this.callbacks.snapshot(message.state, message.events ?? []);
    }
  }

  send(message) {
    if (!this.connected || this.socket.bufferedAmount > 128 * 1024) return false;
    this.socket.send(JSON.stringify(message));
    return true;
  }

  create(url, kind, profile) {
    this.open(url, { type: "create", kind, ...profile });
  }

  join(url, code, profile) {
    this.open(url, { type: "join", code, ...profile });
  }

  start(stage) {
    return this.send({ type: "start", stage });
  }

  profile(profile) {
    if (this.room && !this.room.playing) this.send({ type: "profile", ...profile });
  }

  input(input, actions, force = false) {
    if (!this.room?.playing || !this.connected) return false;
    const now = performance.now();
    if (!force && !actions.length && now - this.lastInput < 1000 / 30) return false;
    if (!this.send({ type: "input", round: this.room.round, seq: ++this.sequence, ...input, actions })) return false;
    this.lastInput = now;
    return true;
  }

  sample() {
    return this.interpolator.sample();
  }

  disconnect() {
    const socket = this.socket;
    this.socket = null;
    this.room = null;
    this.interpolator.reset();
    if (socket?.readyState === WebSocket.OPEN || socket?.readyState === WebSocket.CONNECTING) socket.close();
  }
}

if (typeof module !== "undefined" && module.exports) module.exports = { NetworkManager, SnapshotInterpolator };
