extends RefCounted

# Online rooms: the same PvP packets over an outbound WebSocket to the relay (relay/worker.js) instead of UDP on the Wi-Fi.
# It answers to the calls flame_p5_pvp.gd makes on its UDP socket (put_packet, get_packet...), so the room, the handshake, the
# stats checksum and the repeated blows are the ones of a LAN match. The relay's own messages start with "!".

const SEND_PER_S: int = 30             # never more than this many packets a second leave the phone
const CONNECT_TIMEOUT_S: float = 6.0
const RETRY_S: Array[float] = [0.3, 0.7, 1.5, 2.0] # waits between tries; the last one repeats
const GIVE_UP_S: float = 14.0          # the relay keeps a dropped player's seat for 15 s
const PEER_IP: String = "relay"        # what the module sees as the other player's address
const MAX_QUEUE: int = 128

const CLOSE_TEXT: Dictionary = {
	4001: "ROOM FULL. Two players are already in it.",
	4002: "The relay did not understand this room code. Use 4 to 16 letters and numbers.",
	4004: "WRONG CODE. No open room has this code. Check it with the host.",
	4009: "This code is in use. Pick another one.",
	4010: "THE HOST CLOSED THE ROOM.",
	4011: "Nobody joined for 15 minutes, so the room closed. Create it again.",
	4029: "Too many rooms or tries in a short time. Wait a minute.",
}

var ws: WebSocketPeer = null
var url: String = ""
var is_open: bool = false      # the relay let us in
var peer_here: bool = false    # the other player's line stands
var peer_left: bool = false    # the other player said goodbye (read once by the module)
var dead: bool = false         # finished: `text` says why
var text: String = ""
var reconnects: int = 0
var sent: int = 0
var over_cap: int = 0

var _inbox: Array[PackedByteArray] = []
var _clock: float = 0.0
var _went: PackedFloat32Array = PackedFloat32Array() # when the packets of the last second left
var _was_open: bool = false
var _tries: int = 0
var _wait: float = 0.0
var _connecting_for: float = 0.0
var _down_for: float = 0.0

# Letters and digits that cannot be mistaken for each other when read aloud.
static func new_code() -> String:
	var letters: String = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
	var raw: PackedByteArray = Crypto.new().generate_random_bytes(6)
	var out: String = ""
	for b in raw:
		out += letters[b % letters.length()]
	return out

static func clean_code(raw: String) -> String:
	var out: String = ""
	for ch in raw.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out.left(16)

# Only an encrypted address, or this machine (the gate).
static func good_address(base: String) -> bool:
	return base.begins_with("wss://") or base.begins_with("ws://127.0.0.1:")

func open(base: String, code: String, host: bool) -> void:
	var id: String = Crypto.new().generate_random_bytes(8).hex_encode() # names the seat, so a dropped line gets it back
	url = "%s/room/%s?role=%s&id=%s&v=1" % [base.trim_suffix("/"), code, "host" if host else "join", id]
	_dial()

func _dial() -> void:
	ws = WebSocketPeer.new()
	ws.heartbeat_interval = 3.0 # a line that died without a word is noticed
	_connecting_for = 0.0
	if ws.connect_to_url(url) != OK:
		ws = null
		_retry()

func _retry() -> void:
	is_open = false
	peer_here = false
	_wait = RETRY_S[mini(_tries, RETRY_S.size() - 1)]
	_tries += 1

func _finish(why: String) -> void:
	dead = true
	is_open = false
	peer_here = false
	text = why
	ws = null

func poll(dt: float) -> void:
	if dead:
		return
	_clock += dt
	while not _went.is_empty() and _clock - _went[0] >= 1.0:
		_went.remove_at(0)
	if not is_open:
		_down_for += dt
		if _down_for >= GIVE_UP_S:
			_finish("LINE LOST. Could not get back to the relay." if _was_open else "The relay cannot be reached. Check the internet connection.")
			return
	if ws == null:
		_wait -= dt
		if _wait <= 0.0:
			_dial()
		return
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_connecting_for += dt
			if _connecting_for >= CONNECT_TIMEOUT_S:
				ws = null
				_retry()
		WebSocketPeer.STATE_OPEN:
			_read()
		WebSocketPeer.STATE_CLOSED:
			_read()
			var code: int = ws.get_close_code()
			if CLOSE_TEXT.has(code):
				_finish(str(CLOSE_TEXT[code]))
			else:
				ws = null
				_retry()

func _read() -> void:
	while ws != null and ws.get_available_packet_count() > 0:
		var raw: PackedByteArray = ws.get_packet()
		if raw.is_empty() or raw[0] != 33: # "!"
			if _inbox.size() < MAX_QUEUE:
				_inbox.append(raw)
			continue
		match raw.get_string_from_utf8():
			"!OK":
				if _was_open:
					reconnects += 1
				_was_open = true
				is_open = true
				_tries = 0
				_down_for = 0.0
				ws.set_no_delay(true)
			"!PEER":
				peer_here = true
			"!GONE":
				peer_here = false
			"!LEFT":
				peer_here = false
				peer_left = true

func leave() -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text("!BYE")
		ws.poll()
		ws.close(1000, "BYE")
	ws = null
	dead = true
	is_open = false
	peer_here = false

# --- The calls the module makes on a PacketPeerUDP ------------------------------------------------------------------

func set_dest_address(_ip: String, _port: int) -> int:
	return OK # a room has one other seat

# Nothing is queued: what cannot go now is old by the time it could, and the next SYNC repeats every blow.
func put_packet(raw: PackedByteArray) -> int:
	if ws == null or not is_open or not peer_here or ws.get_current_outbound_buffered_amount() > 4096:
		return ERR_BUSY
	if _went.size() >= SEND_PER_S:
		over_cap += 1
		return ERR_BUSY
	_went.append(_clock)
	sent += 1
	return ws.send(raw, WebSocketPeer.WRITE_MODE_TEXT)

func get_available_packet_count() -> int:
	return _inbox.size()

func get_packet() -> PackedByteArray:
	return _inbox.pop_front()

func get_packet_ip() -> String:
	return PEER_IP

func get_packet_port() -> int:
	return 0
