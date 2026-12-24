// The online relay on Cloudflare: one Durable Object per room code (rules in room.js), one per address for the rate limit.
// Nothing secret lives here or in the game: a room code is all a player needs, and nothing is logged or kept after the match.
import { DurableObject } from "cloudflare:workers";
import { CLOSE, RoomCore, allow, parse } from "./room.js";

function refuse([code, reason]) {
	// Accepted, then closed with a code: a game cannot read the status of a refused WebSocket handshake.
	const [client, server] = Object.values(new WebSocketPair());
	server.accept();
	server.close(code, reason);
	return new Response(null, { status: 101, webSocket: client });
}

export default {
	async fetch(request, env) {
		if (request.headers.get("Upgrade") !== "websocket") return new Response("Sasti Sparkling Zero relay\n", { status: 200 });
		const want = parse(request.url);
		if (!want) return refuse(CLOSE.BAD);
		// The address is only used as a hash, to count.
		const raw = new TextEncoder().encode(request.headers.get("CF-Connecting-IP") || "?");
		const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", raw)), (b) => b.toString(16).padStart(2, "0")).join("");
		const gate = env.GATE.get(env.GATE.idFromName(hash));
		if (!(await gate.take(want.role))) return refuse(CLOSE.BUSY);
		return env.ROOM.get(env.ROOM.idFromName(want.code)).fetch(request);
	},
};

export class Gate extends DurableObject {
	log = [];
	async take(kind) {
		return allow(this.log, kind, Date.now()); // in memory: a gate nobody uses for a while forgets, which is fine
	}
}

export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.core = new RoomCore();
		// Back from hibernation: the sockets are still open, their seats are written on them; an empty seat is in storage.
		ctx.blockConcurrencyWhile(async () => {
			const gone = (await ctx.storage.get("gone")) || {};
			for (const role of ["host", "join"]) if (gone[role]) this.core.seats[role] = { ...gone[role], sock: null, tokens: 0, at: 0 };
			for (const ws of ctx.getWebSockets()) {
				const a = ws.deserializeAttachment();
				if (a) this.core.seats[a.role] = { id: a.id, sock: ws, gone: 0, since: a.since, tokens: 1, at: Date.now() };
			}
		});
	}

	async fetch(request) {
		const { role, id } = parse(request.url);
		const [client, server] = Object.values(new WebSocketPair());
		this.ctx.acceptWebSocket(server);
		const no = this.core.open(server, role, id, Date.now());
		if (no) server.close(...no);
		else server.serializeAttachment({ role, id, since: Date.now() });
		await this.keep();
		return new Response(null, { status: 101, webSocket: client });
	}

	async webSocketMessage(ws, text) {
		this.core.message(ws, text, Date.now());
		if (text === "!BYE") await this.keep();
	}

	async webSocketClose(ws) {
		this.core.closed(ws, Date.now());
		await this.keep();
	}

	async webSocketError(ws) {
		await this.webSocketClose(ws);
	}

	async alarm() {
		await this.keep();
	}

	async keep() {
		const next = this.core.tick(Date.now());
		const gone = {};
		for (const role of ["host", "join"]) {
			const s = this.core.seats[role];
			if (s && !s.sock) gone[role] = { id: s.id, gone: s.gone, since: s.since };
		}
		if (next === 0 && !this.core.seats.host && !this.core.seats.join) {
			await this.ctx.storage.deleteAlarm();
			await this.ctx.storage.deleteAll();
			return;
		}
		await this.ctx.storage.put("gone", gone);
		if (next > 0) await this.ctx.storage.setAlarm(next);
		else await this.ctx.storage.deleteAlarm();
	}
}
