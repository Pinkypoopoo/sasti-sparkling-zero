extends SceneTree

# Pictures of the switch from the playable scene, for looking at (needs a screen, also a software one):
#   godot --path . --resolution 960x540 --fixed-fps 60 -s res://camera_lab/film.gd -- to=/tmp/film mode=4 tier=4 before=4 after=34 every=2 [old=1] [turn=1]
# It waits for the given switch (turn=0 the way in, 1 the way out ...), with the drawing off, and then saves every n-th picture.
var opt: Dictionary = {"to": "/tmp/film", "mode": "4", "tier": "4", "after": "34", "every": "2", "old": "0", "turn": "0", "wait": "1.5", "from": "", "help": "0", "seed": "7"}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	seed(int(opt["seed"]))
	_main.call_deferred()

func _main() -> void:
	var began: int = Time.get_ticks_msec()
	var play: Node = (load("res://camera_lab/play.tscn") as PackedScene).instantiate()
	root.add_child(play)
	while not play.ready_now:
		await process_frame
	print("FILM ready %d ms" % (Time.get_ticks_msec() - began))
	play.help = opt["help"] == "1"
	if opt["old"] == "1":
		play.switch_way(true)
	play.begin(int(opt["mode"]) - 1)
	play.hud._say_s = 0.0
	if opt.get("clean", "0") == "1" and play.lab.studio.has_method("toggle_trailer_hud"):
		play.lab.studio.toggle_trailer_hud()
	DirAccess.make_dir_recursive_absolute(opt["to"])
	var player: CharacterBody3D = play.player
	RenderingServer.render_loop_enabled = false # only now: the game's start waits for drawn pictures. Needs --fixed-fps.
	var was: bool = false
	var left: int = int(opt["turn"])
	var t: int = 0
	while t < 60 * 40:
		await process_frame
		t += 1
		if opt["from"] != "" and t >= int(opt["from"]):
			break
		var now: bool = player.brain.fpp if play.old_way == false else player.fpp_blend > 0.0 and player.fpp_view_active
		if now != was:
			was = now
			if left == 0 and opt["from"] == "":
				break
			left -= 1
	print("FILM from %d" % t)
	RenderingServer.render_loop_enabled = true
	for i in range(int(opt["after"])):
		if i % int(opt["every"]) == 0:
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			img.save_jpg("%s/%03d.jpg" % [opt["to"], i], 0.92)
			print("FILM %d w %.2f clock %d" % [i, player.path.w, Time.get_ticks_msec()])
			RenderingServer.render_loop_enabled = int(opt["every"]) == 1
		await process_frame
		if (i + 2) % int(opt["every"]) == 0:
			RenderingServer.render_loop_enabled = true
	quit()
