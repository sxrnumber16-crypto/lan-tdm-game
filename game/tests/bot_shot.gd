extends Node3D
## বট-ছবি ড্রাইভার (শুধু ভিজ্যুয়াল যাচাইয়ের জন্য) — arena-তে একটা
## বট বসিয়ে স্থির পোজে ছবি তোলে।
##
## চালানো: godot --path game res://tests/bot_shot.tscn -- <out.png> <mode>
## mode: fps  = প্লেয়ারের চোখে রাইফেল + সামনে হাঁটতে থাকা বট + গাছ
##       walk = বটের কাছের ছবি, Jog_Fwd পোজে (মেয়ে বট, নীল দল)
##       aim  = বটের কাছের ছবি, Pistol_Shoot পোজে (হাতে বন্দুক যাচাই)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := "/tmp/bot_shot.png"
	var mode := "walk"
	if args.size() >= 1:
		out_path = args[0]
	if args.size() >= 2:
		mode = args[1]

	add_child(load("res://scenes/village_arena.tscn").instantiate())

	var bot_scene: PackedScene = load("res://scenes/bot.tscn")
	var bot: Node3D = bot_scene.instantiate()
	var spawn_index := 1 if mode != "fps" else 0
	if mode == "side":
		spawn_index = 1
	bot.set_meta("tdm_spawn_index", spawn_index)
	bot.name = "Bot_0_%d" % spawn_index
	add_child(bot)
	bot.set_physics_process(false)
	var cm := bot.get_node_or_null("Body/CharacterModel")
	if cm != null:
		if mode == "fps":
			cm.set_team_color(Color(1.0, 0.25, 0.3))
		else:
			cm.set_team_color(Color(0.2, 0.45, 1.0))

	var cam: Camera3D = null
	if mode == "fps":
		bot.position = Vector3(0.6, 0.0, 0.0)
		bot.rotation.y = PI
		var player: Node3D = load("res://scenes/player.tscn").instantiate()
		add_child(player)
		player.position = Vector3(0.0, 0.0, 4.2)
		player.set_physics_process(false)
		player.set_process(false)
	else:
		if mode != "side":
			bot.rotation.y = PI
		cam = Camera3D.new()
		add_child(cam)
		cam.current = true
		if mode == "aim":
			cam.position = Vector3(1.05, 1.5, 1.7)
			cam.look_at(Vector3(0.0, 1.2, 0.0), Vector3.UP)
		elif mode == "side":
			cam.position = Vector3(-2.3, 1.35, 0.0)
			cam.look_at(Vector3(0.0, 1.1, 0.0), Vector3.UP)
		else:
			cam.position = Vector3(1.6, 1.35, 2.6)
			cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)

	# মডেল তৈরি (deferred) হওয়ার সময় দেওয়া।
	await get_tree().create_timer(0.8).timeout

	var ap := _find_anim_player(bot)
	if ap != null:
		if mode == "aim" or mode == "side":
			ap.play("Pistol_Aim_Neutral")
			ap.seek(0.2, true)
		else:
			ap.play("Jog_Fwd")
			ap.seek(0.35, true)
		ap.speed_scale = 0.0

	if mode == "side":
		_print_calibration(bot)

	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(out_path)
	print("BOTSHOT saved=", out_path, " err=", err, " size=", img.get_size())
	get_tree().quit()


## হাতের হাড়ের global ভঙ্গি ছাপে — হাতে-বন্দুকের সঠিক ঘূর্ণন হিসেবের জন্য।
func _print_calibration(bot: Node) -> void:
	var skel := _find_skeleton(bot)
	if skel == null:
		print("CALIB no skeleton")
		return
	var idx := skel.find_bone("hand_r")
	var pose := skel.get_bone_global_pose(idx)
	var full := skel.global_transform.basis * pose.basis
	print("CALIB full_chain_basis x=", full.x, " y=", full.y, " z=", full.z)
	var inv := full.inverse()
	print("CALIB holder_basis_should_be x=", inv.x, " y=", inv.y, " z=", inv.z)
	print("CALIB holder_euler=", inv.get_euler())


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var p := _find_anim_player(c)
		if p != null:
			return p
	return null
