extends SceneTree

# Plays the teaching fight (teach_fight.gd) with real touches: the shared half of its gate (teach_test.gd) and of its clip
# (tools/teach_clip.gd). A step is answered the way the line and the fingertip on the screen ask for it.

const LEFT: int = 1
const RIGHT: int = 2
var player: Node3D = null
var combat: Node = null
var studio: Control = null
var menu: Control = null
var teach: Control = null
var fingers: Dictionary = {} # index: where that finger is on the screen now (the clip paints them)

func find_parts() -> void:
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	studio = root.find_child("DevStudio", true, false)
	menu = studio.menu
	teach = studio.teach

# Seconds. A movie runs on its pictures, everything else on the clock.
func now_s() -> float:
	return float(Engine.get_process_frames()) / 60.0 if OS.has_feature("movie") else float(Time.get_ticks_msec()) / 1000.0

func rest(seconds: float) -> void:
	var end: float = now_s() + seconds
	while now_s() < end:
		await process_frame

func until(cond: Callable, seconds: float) -> bool:
	var end: float = now_s() + seconds
	while now_s() < end:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())

func touch(index: int, at: Vector2, down: bool, lost: bool = false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = root.get_final_transform() * at
	ev.pressed = down
	ev.canceled = lost
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	if down:
		fingers[index] = at
	else:
		fingers.erase(index)

func slide(index: int, at: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = root.get_final_transform() * at
	ev.relative = root.get_final_transform().basis_xform(at - (fingers.get(index, at) as Vector2))
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	fingers[index] = at

# Press, travel, lift.
func stroke(index: int, from: Vector2, to: Vector2, seconds: float) -> void:
	touch(index, from, true)
	var began: float = now_s()
	while now_s() - began < seconds:
		await process_frame
		slide(index, from.lerp(to, clampf((now_s() - began) / seconds, 0.0, 1.0)))
	slide(index, to)
	touch(index, to, false)

func press(index: int, at: Vector2, seconds: float) -> void:
	touch(index, at, true)
	await rest(seconds)
	touch(index, at, false)

func tap_menu(id: String) -> void:
	await rest(0.05)
	var r: Rect2 = menu.button_rect(id)
	await press(0, r.get_center(), 0.06)
	await rest(0.05)

func thumb() -> Vector2:
	return studio.touch.centre("thumb")

func still_at(id: String) -> bool:
	return teach.on and teach.id() == id and teach._done_ms == 0

# Does what the step asks for, as often as it takes. think = how long a person needs to read and react.
func answer(id: String, think: float) -> void:
	await until(func() -> bool: return still_at(id), 4.0)
	var atk: Vector2 = studio.touch.centre("atk")
	match id:
		"move":
			await rest(think)
			var from: Vector2 = thumb() + Vector2(0.0, 60.0)
			touch(LEFT, from, true)
			for i in range(12):
				await process_frame
				slide(LEFT, from + Vector2(0.0, -12.0 * float(i + 1)))
			await until(func() -> bool: return not still_at("move"), 12.0)
			touch(LEFT, fingers[LEFT], false)
		"string":
			await rest(think)
			while still_at("string"):
				for i in range(3):
					await press(RIGHT, atk, 0.07)
					await rest(0.14)
				await until(func() -> bool: return not still_at("string"), 1.2)
		"dodge":
			while still_at("dodge"):
				if await until(func() -> bool: return teach.hanging or not still_at("dodge"), 8.0) and still_at("dodge"):
					await rest(think * 0.6)
					await stroke(LEFT, thumb() + Vector2(-50.0, 0.0), thumb() + Vector2(70.0, 0.0), 0.1)
					await rest(0.5)
		"guard":
			await rest(think)
			while still_at("guard"):
				touch(RIGHT, atk, true)
				await until(func() -> bool: return not still_at("guard"), 6.0)
				await rest(0.25)
				touch(RIGHT, atk, false)
				await rest(0.3)
		"parry":
			while still_at("parry"):
				if await until(func() -> bool: return teach.hanging or not still_at("parry"), 8.0) and still_at("parry"):
					await rest(think * 0.6)
					await press(RIGHT, atk, 0.09)
					await rest(0.5)
		"spell":
			await rest(think)
			while still_at("spell"):
				await stroke(LEFT, studio.touch.centre("weave") + Vector2(0.0, 12.0), studio.touch.centre("weave") + Vector2(0.0, -110.0), 0.12)
				await until(func() -> bool: return not still_at("spell"), 1.5)
		"ko":
			await rest(think)
			while still_at("ko"):
				await stroke(RIGHT, atk + Vector2(-30.0, 0.0), atk + Vector2(150.0, -20.0), 0.14)
				await until(func() -> bool: return not still_at("ko"), 1.5)
