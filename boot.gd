extends Control
# First scene of the game. In a debug build on a phone it mounts the active OTA patch, asks GitHub whether a newer patch for
# this APK exists, and then starts the real main scene. Nothing from the game is loaded before the pack is mounted, so a
# patch replaces scripts and scenes cleanly. In every other case it switches scene on the first frame.

const Ota := preload("res://ota.gd")
const OtaClient := preload("res://ota_client.gd")

var title: Label = null
var detail: Label = null
var bar: ProgressBar = null
var buttons: HBoxContainer = null
var fetched: Dictionary = {}

func _ready() -> void:
	Ota.remember_apk_build()
	if not Ota.enabled():
		print("OTA_BOOT check: disabled (not a debug build on a phone, or SSZ_OTA=0)")
		_start_game.call_deferred()
		return
	_build_ui()
	_run.call_deferred()

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.custom_minimum_size = Vector2(760.0, 0.0)
	col.position = Vector2(-380.0, -150.0)
	col.add_theme_constant_override("separation", 18)
	add_child(col)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	detail = Label.new()
	detail.add_theme_font_size_override("font_size", 22)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(detail)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(0.0, 28.0)
	bar.visible = false
	col.add_child(bar)
	buttons = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	col.add_child(buttons)

func _button(text: String, handler: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300.0, 84.0)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(handler)
	buttons.add_child(b)

func _clear_buttons() -> void:
	for c in buttons.get_children():
		c.queue_free()

func _run() -> void:
	var state: Dictionary = Ota.load_state()
	var gone: PackedStringArray = Ota.drop_stale(state, Ota.apk_build())
	if not gone.is_empty():
		print("OTA_BOOT dropped patch %s: apk %s is newer" % [", ".join(gone), Ota.apk_id(Ota.apk_build())])
	if Ota.boot_guard(state):
		title.text = "Update rolled back"
		detail.text = "The last patch did not start twice, so the bundled build runs."
		await get_tree().create_timer(1.6).timeout
	if Ota.auto_update(state):
		title.text = ""
		detail.text = Ota.build_label(Ota.apk_build(), state)
	else:
		title.text = "Checking for updates"
		detail.text = Ota.build_label(Ota.apk_build(), state)
	var client: Node = OtaClient.new()
	add_child(client)
	fetched = await client.fetch_manifest()
	var verdict: String = "current"
	if bool(fetched.get("ok", false)):
		verdict = Ota.decide(fetched["manifest"] as Dictionary, Ota.apk_build(), state)
	print(Ota.check_summary(fetched, verdict, Ota.apk_build(), state))
	match verdict:
		"update":
			if Ota.auto_update(state):
				await _auto_download(client, state)
				return
			var m: Dictionary = fetched["manifest"]
			title.text = "Update %s (%s)" % [str(m["commit"]).left(7), Ota.megabytes(int(m["size"]))]
			detail.text = "%s\n%s" % [str(fetched["release"].get("name", "")), str(m.get("subject", ""))]
			_clear_buttons()
			_button("UPDATE", _download.bind(client, state))
			_button("LATER", _finish.bind(state))
			if OS.get_environment("SSZ_OTA_AUTO") == "1": # rehearsal / test hook: press UPDATE
				_download(client, state)
			return
		"new_apk":
			var url: String = Ota.apk_page(fetched["manifest"] as Dictionary)
			title.text = "New APK needed"
			detail.text = "The latest patch is made for a newer APK. Install it once from here (your save stays):\n%s" % url
			_clear_buttons()
			_button("OPEN RELEASE", OS.shell_open.bind(url))
			_button("CONTINUE", _finish.bind(state))
			return
	_finish(state)

# OTA-2: no prompt. A slim "Updating... X%" bar, then straight into the game; any failure boots the current build silently.
func _auto_download(client: Node, state: Dictionary) -> void:
	title.text = ""
	detail.text = "Updating... 0%"
	bar.custom_minimum_size = Vector2(0.0, 8.0)
	bar.show_percentage = false
	bar.visible = true
	client.progress.connect(func(done: int, total: int):
		bar.max_value = maxf(1.0, float(total))
		bar.value = float(done)
		detail.text = "Updating... %d%%" % int(100.0 * float(done) / maxf(1.0, float(total))))
	var res: Dictionary = await client.download_pack(fetched)
	if bool(res.get("ok", false)):
		Ota.stage(state, fetched["manifest"] as Dictionary)
		Ota.save_state(state)
	else:
		print("OTA_BOOT auto update failed: ", str(res.get("error", "?")))
	_finish(state)

func _download(client: Node, state: Dictionary) -> void:
	_clear_buttons()
	title.text = "Downloading"
	bar.visible = true
	client.progress.connect(func(done: int, total: int):
		bar.max_value = maxf(1.0, float(total))
		bar.value = float(done)
		detail.text = "%s / %s" % [Ota.megabytes(done), Ota.megabytes(total)])
	var res: Dictionary = await client.download_pack(fetched)
	bar.visible = false
	if not bool(res.get("ok", false)):
		title.text = "Update failed"
		detail.text = "%s. Starting the current build." % str(res.get("error", "?"))
		await get_tree().create_timer(2.0).timeout
		_finish(state)
		return
	Ota.stage(state, fetched["manifest"] as Dictionary)
	Ota.save_state(state)
	title.text = "Update installed"
	detail.text = "Starting " + str((fetched["manifest"] as Dictionary)["commit"]).left(7)
	await get_tree().create_timer(0.6).timeout
	_finish(state)

func _finish(state: Dictionary) -> void:
	var mounted: bool = Ota.mount_active(state)
	print("OTA_BOOT mounted=%s %s build=%s" % [mounted, Ota.build_label(Ota.apk_build(), state), str(Ota.read_build(Ota.BUILD_PATH).get("hash", ""))])
	_start_game()

func _start_game() -> void:
	# Confirms the patch once the game has really run for a few seconds (a crash before that counts against it).
	var confirm := Timer.new()
	confirm.name = "OtaConfirm"
	confirm.one_shot = true
	confirm.wait_time = Ota.CONFIRM_AFTER_S
	confirm.timeout.connect(func():
		Ota.confirm()
		confirm.queue_free())
	get_tree().root.add_child(confirm)
	confirm.start()
	get_tree().change_scene_to_file(Ota.MAIN_SCENE)
