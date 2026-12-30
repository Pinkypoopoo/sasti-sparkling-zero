extends "res://tools/eyes_check.gd"

# Gate [49], from the phone test of 30 December.
#   first person  when a blow lands, the fist, elbow or foot that strikes is on the rival's skin and in the picture; looking down shows no cut-off shoulders (target_body.gd _before_the_eyes)
#   awakening     the flames and the shells that burst off him are drawn on their far side only and go along with him, so they never hide him (flame_p5_pvp.gd)
const NEAR_CM: float = 12.0                                  # farther from the skin than this, and the flash is a lie
const FAR_CM: Dictionary = {"spin": 26.0, "answer": 22.0}    # an elbow that whips through, and the hand that parries first
const SEEN: Array[String] = ["light1", "light2", "light3", "heavy", "spin", "sweep", "air", "air_down", "air_side", "answer"]
var fails: int = 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _main() -> void:
	opt["blow"] = ",".join(SEEN + ["look-45", "look-20"])
	await super()

func _end() -> void:
	var landed: Dictionary = {}
	var short: Array[String] = []
	var unseen: Array[String] = []
	var cut: Array[String] = []
	for row: Dictionary in rows:
		var blow: String = row["blow"]
		if row.has("shoulders"):
			for at: Vector2 in row["shoulders"]:
				if Rect2(0.0, 0.0, 1.0, 1.0).has_point(at):
					cut.append("%s %s" % [blow, at])
			continue
		landed[blow] = true
		if row["limb"] == "?" or float(row["gap"]) > float(FAR_CM.get(blow, NEAR_CM)):
			short.append("%s: %s %.0f cm" % [row["clip"], row["limb"], row["gap"]])
		if not Rect2(0.0, 0.0, 1.0, 1.0).has_point(row["at"]):
			unseen.append("%s: %s at %s" % [row["clip"], row["limb"], row["at"]])
	check(landed.size() == SEEN.size(), "first person: every blow lands (%d of %d)" % [landed.size(), SEEN.size()])
	check(short.is_empty(), "first person: what strikes is on his skin when it lands %s" % [short])
	check(unseen.is_empty(), "first person: ... and in the picture %s" % [unseen])
	check(rows.filter(func(r: Dictionary) -> bool: return r.has("shoulders")).size() == 2 and cut.is_empty(), "first person: looking down shows no cut-off shoulder %s" % [cut])
	await _awakens()
	print("EYES_TEST_PASS" if fails == 0 else "EYES_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)

func _awakens() -> void:
	var pvp: Node = studio.fp_mod
	if not pvp.is_flame_awakened:
		pvp.toggle_flame_awakening()
	pvp.trigger_flame_explosion(player.global_position)
	var over_him: Array[String] = []
	for part: MeshInstance3D in [pvp.flame_aura_mesh, pvp.dome_outer, pvp.dome_inner]:
		if not (part.material_override as ShaderMaterial).shader.code.contains("cull_front"):
			over_him.append(str(part.name))
	check(over_him.is_empty(), "awakening: flames and shells show only their far side, behind him %s" % [over_him])
	await _eyes(3)
	player.global_position += Vector3(1.5, 0.0, 0.0)
	await _eyes(2)
	var off: Vector3 = pvp.dome_outer.global_position - player.global_position
	check(pvp.dome_outer.visible and Vector2(off.x, off.z).length() < 0.4 and off.y < -0.5, "awakening: the burst stands on his floor and goes along with him %s" % off.snappedf(0.01))
	pvp.toggle_flame_awakening()
