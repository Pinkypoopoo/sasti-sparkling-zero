// The room rules, checked over real sockets. node relay/test.mjs [ws:// or wss:// address]   (default: starts relay/local.mjs itself)
// Against another relay (npx wrangler dev) the slow rules (grace, rate limit) are skipped with --quick.
import { spawn } from "node:child_process";
import { LIMITS, RoomCore, allow, parse } from "./room.js";

const quick = process.argv.includes("--quick");
let base = process.argv.find((a) => /^wss?:/.test(a));
let child = null, failed = 0;
const check = (ok, label) => { console.log((ok ? "  ok   " : "  FAIL ") + label); if (!ok) failed++; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
if (!base) {
	const port = 8790;
	child = spawn(process.execPath, [new URL("./local.mjs", import.meta.url).pathname, "--port", String(port)]);
	await new Promise((r) => child.stdout.once("data", r));
	base = "ws://127.0.0.1:" + port;
}
const id = (n) => String(n).padStart(16, "0");
function dial(code, role, who) {
	const ws = new WebSocket(`${base}/room/${code}?role=${role}&id=${id(who)}&v=1`);
	const c = { ws, got: [], code: 0 };
	ws.onmessage = (e) => c.got.push(String(e.data));
	c.done = new Promise((r) => { ws.onclose = (e) => { c.code = e.code; r(); }; ws.onerror = () => {}; });
	c.until = async (f) => { for (let i = 0; i < 100 && !f(); i++) await sleep(20); return f(); };
	c.ready = c.until(() => c.got.includes("!OK") || c.code);
	return c;
}

const R = "T" + Math.floor(Math.random() * 1e8);
const lost = dial(R, "join", 9);
await lost.done;
check(lost.code === 4004, `a wrong code is refused (${lost.code})`);
const host = dial(R, "host", 1);
await host.ready;
const thief = dial(R, "host", 5);
await thief.done;
check(thief.code === 4009, `a code in use cannot be hosted twice (${thief.code})`);
const guest = dial(R, "join", 2);
await guest.ready;
check(await host.until(() => host.got.includes("!PEER")) && await guest.until(() => guest.got.includes("!PEER")), "both are told when the other is in");
const third = dial(R, "join", 3);
await third.done;
check(third.code === 4001, `a third player finds the room full (${third.code})`);
guest.ws.send("P2PJOIN:X:pw::4:sum");
check(await host.until(() => host.got.includes("P2PJOIN:X:pw::4:sum")), "a packet arrives unchanged");
guest.ws.send("x".repeat(600));
guest.ws.send("!PEER");
await sleep(200);
check(!host.got.some((t) => t.length > 512) && host.got.filter((t) => t === "!PEER").length === 1, "an oversized packet and a forged relay message go nowhere");
await sleep(600);
const before = host.got.length, t0 = Date.now();
for (let i = 0; i < 150; i++) { guest.ws.send("P2PSYNC:" + i); await sleep(8); }
const secs = (Date.now() - t0) / 1000;
await sleep(200);
const through = host.got.length - before;
check(through <= LIMITS.RATE * secs + LIMITS.BURST + 2 && through >= LIMITS.RATE * secs * 0.7, `flooding is cut to 30 a second (${through} of 150 in ${secs.toFixed(1)} s)`);
guest.ws.close();
await host.until(() => host.got.includes("!GONE"));
const stranger = dial(R, "join", 4);
await stranger.done;
check(host.got.includes("!GONE") && stranger.code === 4001, "a dropped player's seat is kept");
const back = dial(R, "join", 2);
await back.ready;
check(back.got.includes("!OK"), "and he gets it back");
host.ws.send("!BYE");
await back.done;
check(back.code === 4010, `the host leaving ends the room (${back.code})`);
const bad = new WebSocket(`${base}/room/a?role=host&id=1&v=1`);
check((await new Promise((r) => { bad.onclose = (e) => r(e.code); bad.onerror = () => {}; })) === 4002, "a malformed request is refused");
if (!quick) {
	let code = 0;
	for (let i = 0; i < 8 && code !== 4029; i++) { const c = dial(R + "Z" + i, "host", 20 + i); await c.ready; await sleep(60); code = c.code; }
	check(code === 4029, `opening rooms in a row is stopped (${code})`);
}
// Time, without waiting for it.
const mk = () => ({ out: [], code: 0, send(t) { this.out.push(t); }, close(c) { this.code = c; } });
const core = new RoomCore(), h = mk(), j = mk();
core.open(h, "host", id(1), 0);
core.open(j, "join", id(2), 0);
core.closed(h, 1000);
check(core.tick(1000 + LIMITS.GRACE_MS - 1) > 0 && core.seats.join, "a dropped host has 15 s to come back");
core.tick(1000 + LIMITS.GRACE_MS);
check(j.code === 4010 && !core.seats.host && !core.seats.join, "then the room ends for both");
const lone = new RoomCore(), l = mk();
lone.open(l, "host", id(1), 0);
lone.tick(LIMITS.WAIT_MS);
check(l.code === 4011, "a host nobody joins is sent home after 15 minutes");
const book = [];
let n = 0;
for (let i = 0; i < 100; i++) n += allow(book, "host", i * 60000 / 4) ? 1 : 0;
check(n <= LIMITS.CREATE_PER_HOUR + 1, `at most ${LIMITS.CREATE_PER_HOUR} rooms an hour from one address (${n} in 25 min)`);
check(parse("/room/ABCD?role=host&id=" + id(1) + "&v=2") === null && parse("/room/AB-D?role=host&id=" + id(1) + "&v=1") === null, "another protocol version or odd characters are refused");
if (child) child.kill();
console.log(failed ? `RELAY_TEST_FAIL ${failed}` : "RELAY_TEST_PASS");
process.exit(failed ? 1 : 0);
