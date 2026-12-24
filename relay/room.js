// The rules of one online room, without any Cloudflare or Node code: worker.js runs them in a Durable Object, local.mjs in the
// test server. The game's own packets (P2PJOIN, P2PACCEPT, P2PDENY, P2PSYNC) pass through untouched and are never read or stored;
// the room password is checked by the host's phone, as on Wi-Fi. Messages that start with "!" belong to the relay.

export const LIMITS = {
	RATE: 30, // packets a second a player may send on average
	BURST: 10, // packets that arrive bunched together after a stall
	MAX_CHARS: 512, // the game refuses longer packets too
	GRACE_MS: 15000, // a player who drops keeps the seat this long
	WAIT_MS: 15 * 60 * 1000, // a host alone in a room
	CREATE_PER_MIN: 4, CREATE_PER_HOUR: 30, // rooms opened from one address
	JOIN_PER_MIN: 20, // joins (and guesses) from one address
};

export const CLOSE = {
	FULL: [4001, "ROOM FULL"], NO_ROOM: [4004, "NO ROOM"], BUSY: [4029, "TOO MANY"], TAKEN: [4009, "CODE TAKEN"],
	HOST_LEFT: [4010, "HOST LEFT"], WAITED: [4011, "WAITED TOO LONG"], REPLACED: [4000, "REPLACED"], BAD: [4002, "BAD REQUEST"],
};

const CODE = /^[A-Z0-9]{4,16}$/;
const ID = /^[a-f0-9]{16}$/;

// {code, role, id} from the request URL, or null: wss://<relay>/room/<CODE>?role=host|join&id=<16 hex>&v=1
export function parse(url) {
	const u = new URL(url, "http://relay");
	const m = u.pathname.match(/^\/room\/([^/]+)$/);
	const role = u.searchParams.get("role"), id = u.searchParams.get("id") || "";
	if (!m || !CODE.test(m[1]) || (role !== "host" && role !== "join") || !ID.test(id) || u.searchParams.get("v") !== "1") return null;
	return { code: m[1], role, id };
}

// One address's budget. `log` = [[kind, time]...]; returns true and notes the use when it is allowed.
export function allow(log, kind, now) {
	const since = (ms) => log.filter((e) => e[0] === kind && now - e[1] < ms).length;
	while (log.length && now - log[0][1] > 3600000) log.shift();
	const ok = kind === "host" ? since(60000) < LIMITS.CREATE_PER_MIN && since(3600000) < LIMITS.CREATE_PER_HOUR : since(60000) < LIMITS.JOIN_PER_MIN;
	if (ok) log.push([kind, now]);
	return ok;
}

// Sockets are anything with send(text) and close(code, reason).
export class RoomCore {
	constructor() {
		this.seats = { host: null, join: null }; // {id, sock | null, gone, since, tokens, at}
	}

	other(role) {
		return this.seats[role === "host" ? "join" : "host"];
	}

	tell(role, text) {
		const s = this.seats[role];
		if (s && s.sock) s.sock.send(text);
	}

	open(sock, role, id, now) {
		this.tick(now);
		const seat = this.seats[role];
		if (seat && seat.id !== id) return role === "host" ? CLOSE.TAKEN : CLOSE.FULL;
		if (role === "join" && !this.seats.host) return CLOSE.NO_ROOM;
		if (seat && seat.sock && seat.sock !== sock) seat.sock.close(...CLOSE.REPLACED);
		this.seats[role] = { id, sock, gone: 0, since: now, tokens: LIMITS.BURST, at: now };
		sock.send("!OK");
		if (this.other(role) && this.other(role).sock) {
			this.tell("host", "!PEER");
			this.tell("join", "!PEER");
		}
		return null;
	}

	message(sock, text, now) {
		const role = this.roleOf(sock);
		if (!role || typeof text !== "string" || text.length > LIMITS.MAX_CHARS) return false;
		const s = this.seats[role];
		if (text === "!BYE") {
			this.leave(role);
			return false;
		}
		if (text.startsWith("!")) return false;
		s.tokens = Math.min(LIMITS.BURST, s.tokens + ((now - s.at) * LIMITS.RATE) / 1000);
		s.at = now;
		if (s.tokens < 1) return false; // over the cap: this packet is dropped, the next SYNC repeats what it carried
		s.tokens -= 1;
		const o = this.other(role);
		if (!o || !o.sock) return false;
		o.sock.send(text);
		return true;
	}

	roleOf(sock) {
		return ["host", "join"].find((r) => this.seats[r] && this.seats[r].sock === sock) || null;
	}

	leave(role) {
		const s = this.seats[role];
		this.seats[role] = null;
		if (s && s.sock) s.sock.close(1000, "BYE");
		if (role === "host" && this.seats.join) {
			const j = this.seats.join;
			this.seats.join = null;
			if (j.sock) j.sock.close(...CLOSE.HOST_LEFT);
		} else if (role === "join") {
			this.tell("host", "!LEFT");
		}
	}

	// The connection broke without a goodbye: the seat waits for the same id.
	closed(sock, now) {
		const role = this.roleOf(sock);
		if (!role) return;
		this.seats[role].sock = null;
		this.seats[role].gone = now;
		this.tell(role === "host" ? "join" : "host", "!GONE");
	}

	// Empties seats nobody came back to. Returns when to look again (0 = the room is empty).
	tick(now) {
		for (const role of ["join", "host"]) {
			const s = this.seats[role];
			if (s && !s.sock && now - s.gone >= LIMITS.GRACE_MS) this.leave(role);
		}
		const h = this.seats.host;
		if (h && h.sock && !this.seats.join && now - h.since >= LIMITS.WAIT_MS) {
			this.seats.host = null;
			h.sock.close(...CLOSE.WAITED);
		}
		let next = 0;
		const sooner = (t) => { next = next === 0 ? t : Math.min(next, t); };
		for (const role of ["host", "join"]) {
			const s = this.seats[role];
			if (s && !s.sock) sooner(s.gone + LIMITS.GRACE_MS);
			else if (s && role === "host" && !this.seats.join) sooner(s.since + LIMITS.WAIT_MS);
		}
		return next;
	}
}
