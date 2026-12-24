// The relay on this machine, for the gate: the same rules (room.js) on a plain Node WebSocket server, plus a bad network.
//   node relay/local.mjs [--port 8787] [--delay 100] [--jitter 40] [--drop-join-after 0]
// delay / jitter = ms added to every packet, in order. drop-join-after = ms after both are in, the joiner's line is cut once.
// GET /stats = counters as JSON. No packages needed.
import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { CLOSE, RoomCore, allow, parse } from "./room.js";

const opt = (name, def) => { const i = process.argv.indexOf("--" + name); return i < 0 ? def : Number(process.argv[i + 1]); };
const PORT = opt("port", 8787), DELAY = opt("delay", 0), JITTER = opt("jitter", 0);
let cutAfter = opt("drop-join-after", 0);
const rooms = new Map(), log = [];
const stats = { forwarded: 0, dropped: 0, cuts: 0, peakPerSecond: 0, opened: 0 };

class Sock {
	constructor(raw) { this.raw = raw; this.due = 0; this.buf = Buffer.alloc(0); this.parts = []; this.times = []; this.open = true; }
	frame(op, body) {
		if (this.raw.destroyed) return;
		const n = body.length;
		const head = n < 126 ? Buffer.from([0x80 | op, n]) : Buffer.from([0x80 | op, 126, n >> 8, n & 255]);
		this.raw.write(Buffer.concat([head, body]));
	}
	later(fn) { // in order: a WebSocket never overtakes itself
		if (DELAY + JITTER === 0) return fn();
		this.due = Math.max(this.due, Date.now() + DELAY + (Math.random() * 2 - 1) * JITTER);
		setTimeout(fn, this.due - Date.now());
	}
	send(text) { this.later(() => this.frame(1, Buffer.from(text))); }
	close(code, reason) {
		this.later(() => { this.frame(8, Buffer.concat([Buffer.from([code >> 8, code & 255]), Buffer.from(reason)])); this.raw.end(); });
	}
}

function read(sock, chunk, onText, onClose) {
	sock.buf = Buffer.concat([sock.buf, chunk]);
	for (;;) {
		const b = sock.buf;
		if (b.length < 2) return;
		let n = b[1] & 127, at = 2;
		if (n === 126) { if (b.length < 4) return; n = b.readUInt16BE(2); at = 4; }
		else if (n === 127) { sock.raw.destroy(); return; }
		const mask = b[1] & 128 ? b.subarray(at, at + 4) : null;
		if (mask) at += 4;
		if (b.length < at + n) return;
		const body = Buffer.from(b.subarray(at, at + n));
		if (mask) for (let i = 0; i < n; i++) body[i] ^= mask[i & 3];
		const op = b[0] & 15;
		sock.buf = b.subarray(at + n);
		if (op === 8) { onClose(); sock.frame(8, body); sock.raw.end(); return; }
		if (op === 9) sock.frame(10, body);
		else if (op <= 2) {
			sock.parts.push(body);
			if (b[0] & 128) { const t = Buffer.concat(sock.parts).toString(); sock.parts = []; onText(t); }
		}
	}
}

const server = createServer((req, res) => { res.end(req.url === "/stats" ? JSON.stringify(stats) : "relay\n"); });
server.on("upgrade", (req, raw) => {
	raw.setNoDelay(true);
	raw.on("error", () => {});
	raw.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: "
		+ createHash("sha1").update(req.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64") + "\r\n\r\n");
	const sock = new Sock(raw), want = parse(req.url);
	if (!want) return sock.close(...CLOSE.BAD);
	if (!allow(log, want.role, Date.now())) return sock.close(...CLOSE.BUSY);
	if (!rooms.has(want.code)) rooms.set(want.code, new RoomCore());
	const core = rooms.get(want.code);
	const no = core.open(sock, want.role, want.id, Date.now());
	if (no) return sock.close(...no);
	stats.opened++;
	if (cutAfter > 0 && core.seats.host?.sock && core.seats.join?.sock) {
		setTimeout(() => { const s = core.seats.join?.sock; if (s) { stats.cuts++; s.raw.destroy(); } }, cutAfter);
		cutAfter = 0;
	}
	raw.on("data", (c) => read(sock, c, (text) => {
		const now = Date.now();
		if (!text.startsWith("!")) {
			sock.times = sock.times.filter((t) => now - t < 1000);
			sock.times.push(now);
			stats.peakPerSecond = Math.max(stats.peakPerSecond, sock.times.length);
		}
		if (core.message(sock, text, now)) stats.forwarded++; else if (!text.startsWith("!")) stats.dropped++;
	}, () => core.closed(sock, Date.now())));
	raw.on("close", () => core.closed(sock, Date.now()));
});
setInterval(() => { for (const [code, core] of rooms) if (core.tick(Date.now()) === 0 && !core.seats.host) rooms.delete(code); }, 500).unref();
server.listen(PORT, "127.0.0.1", () => console.log("RELAY_READY " + PORT));
