"use strict";

const { createHash } = require("node:crypto");
const { TextDecoder } = require("node:util");
const GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
const MAX_MESSAGE = 64 * 1024;
const utf8 = new TextDecoder("utf-8", { fatal: true });

function frame(opcode, payload) {
  const data = Buffer.isBuffer(payload) ? payload : Buffer.from(payload);
  let header;
  if (data.length < 126) {
    header = Buffer.from([0x80 | opcode, data.length]);
  } else if (data.length <= 65535) {
    header = Buffer.alloc(4);
    header[0] = 0x80 | opcode;
    header[1] = 126;
    header.writeUInt16BE(data.length, 2);
  } else {
    header = Buffer.alloc(10);
    header[0] = 0x80 | opcode;
    header[1] = 127;
    header.writeBigUInt64BE(BigInt(data.length), 2);
  }
  return Buffer.concat([header, data]);
}

class Peer {
  constructor(socket, onMessage, onClose) {
    this.socket = socket;
    this.onMessage = onMessage;
    this.onClose = onClose;
    this.buffer = Buffer.alloc(0);
    this.fragments = [];
    this.total = 0;
    this.closed = false;
    this.lastPong = Date.now();
    socket.setNoDelay(true);
    socket.on("data", (chunk) => this.receive(chunk));
    socket.on("error", () => this.finish());
    socket.on("end", () => this.finish());
    socket.on("close", () => this.finish());
  }

  send(message) {
    if (this.closed || !this.socket.writable) return;
    if (this.socket.writableLength > 512 * 1024) {
      this.close(1013, "Connection too slow");
      return;
    }
    this.socket.write(frame(1, typeof message === "string" ? message : JSON.stringify(message)));
  }

  ping() {
    if (!this.closed) this.socket.write(frame(9, Buffer.alloc(0)));
  }

  close(code = 1000, reason = "") {
    if (this.closed) return;
    const text = Buffer.from(reason).subarray(0, 123);
    const payload = Buffer.alloc(2 + text.length);
    payload.writeUInt16BE(code);
    text.copy(payload, 2);
    this.socket.end(frame(8, payload));
    this.finish();
  }

  finish() {
    if (this.closed) return;
    this.closed = true;
    this.onClose();
  }

  receive(chunk) {
    if (this.closed) return;
    this.buffer = Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 2 && !this.closed) {
      const first = this.buffer[0];
      const second = this.buffer[1];
      const final = Boolean(first & 0x80);
      const opcode = first & 0x0f;
      if ((first & 0x70) || !(second & 0x80) || ![0, 1, 2, 8, 9, 10].includes(opcode)) return this.close(1002, "Invalid frame");
      let length = second & 0x7f;
      let offset = 2;
      if (length === 126) {
        if (this.buffer.length < 4) return;
        length = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (length === 127) {
        if (this.buffer.length < 10) return;
        const size = this.buffer.readBigUInt64BE(2);
        if (size > BigInt(MAX_MESSAGE)) return this.close(1009, "Message too large");
        length = Number(size);
        offset = 10;
      }
      if (opcode >= 8 && (!final || length > 125)) return this.close(1002, "Invalid control frame");
      if (length > MAX_MESSAGE) return this.close(1009, "Message too large");
      if (this.buffer.length < offset + 4 + length) return;
      const mask = this.buffer.subarray(offset, offset + 4);
      const data = Buffer.allocUnsafe(length);
      for (let i = 0; i < length; i++) data[i] = this.buffer[offset + 4 + i] ^ mask[i % 4];
      this.buffer = this.buffer.subarray(offset + 4 + length);
      if (opcode === 8) {
        if (length === 1) return this.close(1002, "Invalid close frame");
        this.socket.end(frame(8, data));
        this.finish();
      } else if (opcode === 9) this.socket.write(frame(10, data));
      else if (opcode === 10) this.lastPong = Date.now();
      else if (opcode === 2) return this.close(1003, "Text messages only");
      else this.messagePart(opcode, final, data);
    }
  }

  messagePart(opcode, final, data) {
    if ((opcode === 0 && !this.fragments.length) || (opcode === 1 && this.fragments.length)) return this.close(1002, "Invalid continuation");
    this.fragments.push(data);
    this.total += data.length;
    if (this.total > MAX_MESSAGE) return this.close(1009, "Message too large");
    if (!final) return;
    const complete = Buffer.concat(this.fragments, this.total);
    this.fragments = [];
    this.total = 0;
    let message;
    try { message = utf8.decode(complete); }
    catch { return this.close(1007, "Invalid text"); }
    this.onMessage(message);
  }
}

function acceptUpgrade(request, socket, head, onConnect) {
  const key = request.headers["sec-websocket-key"];
  const valid = request.method === "GET" && request.headers.upgrade?.toLowerCase() === "websocket"
    && request.headers.connection?.toLowerCase().split(/\s*,\s*/).includes("upgrade")
    && request.headers["sec-websocket-version"] === "13" && typeof key === "string"
    && /^[A-Za-z0-9+/]{22}==$/.test(key);
  if (!valid) {
    socket.end("HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n");
    return;
  }
  const accept = createHash("sha1").update(key + GUID).digest("base64");
  socket.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
    + `Sec-WebSocket-Accept: ${accept}\r\n\r\n`);
  const connection = onConnect(socket);
  if (head.length) connection.receive(head);
}

module.exports = { Peer, acceptUpgrade };
