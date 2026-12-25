"use strict";

const http = require("node:http");
const fs = require("node:fs/promises");
const path = require("node:path");
const crypto = require("node:crypto");
const { Peer, acceptUpgrade } = require("./websocket");
const { GameWorld, profileOf, maxPlayers } = require("../game-world");
const { ZONES } = require("../expanded-zones");

const ROOT = path.resolve(__dirname, "..");
const PUBLIC = new Set([
  "index.html", "style.css", "zones.js", "expanded-zones.js", "level-features.js", "weapons.js",
  "world-geometry.js", "game-world.js", "guard-ai.js", "network-manager.js", "game.js",
  "renderer.js", "game-audio.js",
  "characters.js", "combat-effects.js", "gun-effects.js", "prop-sprites.js", "location-art.js", "music.js",
  "assets/recordings.js", "assets/night-courier.jpg", "assets/motel-spectrum.jpg", "assets/tram-depot.jpg",
]);
const MIME = { ".html": "text/html; charset=utf-8", ".css": "text/css; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".jpg": "image/jpeg" };
const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

function roomCode(rooms) {
  let code;
  do {
    code = Array.from({ length: 6 }, () => ALPHABET[crypto.randomInt(ALPHABET.length)]).join("");
  } while (rooms.has(code));
  return code;
}

function createServer() {
  const rooms = new Map();
  const clients = new Set();
  const server = http.createServer(async (req, res) => {
    if (!["GET", "HEAD"].includes(req.method)) {
      res.writeHead(405).end();
      return;
    }
    let file;
    try { file = new URL(req.url, "http://localhost").pathname.replace(/^\//, "") || "index.html"; }
    catch { return res.writeHead(400).end(); }
    if (!PUBLIC.has(file)) {
      res.writeHead(404).end("Not found");
      return;
    }
    try {
      const data = await fs.readFile(path.join(ROOT, file));
      res.writeHead(200, {
        "Content-Type": MIME[path.extname(file)], "Content-Length": data.length,
        "Cache-Control": "no-cache", "X-Content-Type-Options": "nosniff",
      });
      res.end(req.method === "HEAD" ? undefined : data);
    } catch { res.writeHead(404).end("Not found"); }
  });

  function error(client, message) {
    client.peer.send({ type: "error", message });
  }

  function broadcast(room, message) {
    const data = JSON.stringify(message);
    for (const client of room.members.values()) client.peer.send(data);
  }

  function lobby(room, notice = "") {
    const members = [...room.members.values()].map((client) => client.profile);
    for (const client of room.members.values()) {
      client.peer.send({
        type: "room", code: room.code, kind: room.kind, selfId: client.profile.id, hostId: room.hostId,
        members, playing: Boolean(room.world), round: room.round, notice,
      });
    }
  }

  function snapshot(room) {
    const world = room.world;
    if (!world) return;
    broadcast(room, { type: "snapshot", round: room.round, state: world.snapshot(), events: world.drainEvents() });
  }

  function leave(client) {
    const room = client.room;
    if (!room) return;
    const id = client.profile.id;
    room.members.delete(id);
    room.world?.removePlayer(id);
    client.room = null;
    client.profile = null;
    if (!room.members.size) {
      rooms.delete(room.code);
      return;
    }
    if (room.hostId === id) room.hostId = room.members.keys().next().value;
    if (room.world && room.members.size < 2) {
      room.world = null;
      lobby(room, "Игрок вышел. Пригласите нового участника.");
    } else lobby(room, "Игрок покинул комнату.");
  }

  function join(client, room, message) {
    if (room.world) return error(client, "Матч уже идёт. Дождитесь новой комнаты.");
    if (room.members.size >= maxPlayers) return error(client, "Комната заполнена.");
    leave(client);
    const id = room.nextId++;
    client.room = room;
    client.lastSeq = -1;
    client.profile = profileOf({ id, name: message.name, skin: message.skin, weapon: message.weapon }, room.members.size);
    room.members.set(id, client);
    if (!room.hostId) room.hostId = id;
    lobby(room);
  }

  function start(client, message) {
    const room = client.room;
    if (!room || client.profile.id !== room.hostId) return error(client, "Только хозяин комнаты может начать матч.");
    if (room.members.size < 2) return error(client, "Нужно не менее двух игроков.");
    if (room.world?.mode === "play") return;
    if (room.world) room.world.restart();
    else {
      const stage = Number.isInteger(message.stage) ? Math.min(ZONES.length - 1, Math.max(0, message.stage)) : 0;
      room.world = new GameWorld(room.kind, [...room.members.values()].map((member) => member.profile), stage);
    }
    room.round++;
    for (const member of room.members.values()) member.lastSeq = -1;
    lobby(room);
    snapshot(room);
  }

  function receive(client, raw) {
    const now = Date.now();
    if (now - client.windowStart >= 1000) {
      client.windowStart = now;
      client.messageCount = 0;
    }
    if (++client.messageCount > 100) return client.peer.close(1008, "Message rate exceeded");
    let message;
    try { message = JSON.parse(raw); }
    catch { return error(client, "Некорректное сообщение."); }
    if (!message || typeof message !== "object" || Array.isArray(message)) return;
    if (message.type === "create") {
      if (!["coop", "ffa"].includes(message.kind)) return error(client, "Выберите сетевой режим.");
      if (rooms.size >= 100) return error(client, "Сервер заполнен.");
      if (client.room) leave(client);
      const code = roomCode(rooms);
      const room = { code, kind: message.kind, hostId: null, members: new Map(), world: null, round: 0, nextId: 1 };
      rooms.set(code, room);
      join(client, room, message);
    } else if (message.type === "join") {
      const code = typeof message.code === "string" ? message.code.trim().toUpperCase() : "";
      const room = rooms.get(code);
      if (!room) return error(client, "Комната не найдена. Проверьте код.");
      if (client.room === room) return lobby(room);
      join(client, room, message);
    } else if (message.type === "leave") leave(client);
    else if (message.type === "start") start(client, message);
    else if (message.type === "profile" && client.room && !client.room.world) {
      client.profile = profileOf({ ...client.profile, skin: message.skin, weapon: message.weapon, name: message.name ?? client.profile.name });
      lobby(client.room);
    } else if (message.type === "input" && client.room?.world && message.round === client.room.round) {
      const seq = message.seq;
      if (!Number.isSafeInteger(seq) || seq <= client.lastSeq) return;
      client.lastSeq = seq;
      client.room.world.setInput(client.profile.id, message);
    }
  }

  server.on("upgrade", (req, socket, head) => {
    if (!["/", "/ws"].includes(req.url) || clients.size >= 400) {
      socket.end("HTTP/1.1 503 Service Unavailable\r\nConnection: close\r\n\r\n");
      return;
    }
    acceptUpgrade(req, socket, head, (connection) => {
      const client = { peer: null, room: null, profile: null, lastSeq: -1, windowStart: Date.now(), messageCount: 0 };
      client.peer = new Peer(connection, (raw) => receive(client, raw), () => {
        clients.delete(client);
        leave(client);
      });
      clients.add(client);
      client.peer.send({ type: "welcome", version: 1 });
      return client.peer;
    });
  });

  let previous = performance.now();
  let accumulator = 0;
  let tick = 0;
  const loop = setInterval(() => {
    const now = performance.now();
    accumulator = Math.min(100, accumulator + now - previous);
    previous = now;
    while (accumulator >= 1000 / 60) {
      for (const room of rooms.values()) if (room.world) room.world.tick(1 / 60);
      if (++tick % 2 === 0) for (const room of rooms.values()) if (room.world) snapshot(room);
      accumulator -= 1000 / 60;
    }
  }, 8);
  const heartbeat = setInterval(() => {
    for (const client of clients) {
      if (Date.now() - client.peer.lastPong > 45000) client.peer.close(1001, "Connection lost");
      else client.peer.ping();
    }
  }, 20000);
  loop.unref();
  heartbeat.unref();
  server.on("close", () => {
    clearInterval(loop);
    clearInterval(heartbeat);
  });
  server.stop = () => {
    for (const client of clients) client.peer.close(1001, "Server stopped");
    return new Promise((resolve) => server.close(resolve));
  };
  return server;
}

if (require.main === module) {
  const port = Number(process.env.PORT ?? 8765);
  const host = process.env.HOST ?? "0.0.0.0";
  const server = createServer();
  server.listen(port, host, () => {
    console.log(`Neon Shift · http://localhost:${port} · WebSocket /ws · listening on ${host}`);
  });
  process.on("SIGINT", () => server.stop().then(() => process.exit(0)));
  process.on("SIGTERM", () => server.stop().then(() => process.exit(0)));
}

module.exports = { createServer };
