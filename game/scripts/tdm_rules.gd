class_name TdmRules
extends Node3D
## টিম ডেথম্যাচের নিয়ম (PRD ধাপ ২) — scenes/tdm.tscn-এ "TdmRules" নামে বসে।
##
## নিয়ম: ৪ বনাম ৪, প্রথমে ৩০ কিল অথবা ১০ মিনিট — যেটা আগে হয়।
## মরলে ৩ সেকেন্ড পর নিজের দলের জন্মের জায়গায় ফিরে আসা। অফলাইনে
## খালি জায়গায় বট (এখন: প্লেয়ার + ৩ বট বনাম ৪ বট)।
##
## ল্যান (PRD ধাপ ৩): একই নিয়ম, কিন্তু আসল খেলোয়াড় এলে বট সেই
## জায়গা ছাড়ে। হোস্টের ফোনই সব হিসাবের মালিক (authority): সময়,
## স্কোর, বটের AI, আর কে কোন দলে — ক্লায়েন্টের ফোন শুধু হোস্টের
## পাঠানো অবস্থা দেখায়। ক্ষতি (গুলি লাগা) প্রতিটা ফোনে আলাদা করে
## হিসাব হয় (Health.apply_damage RPC), তাই স্কোর শুধু হোস্টের
## কপিতেই বাড়ে; লুকানো/রিস্পন প্রতিটা ফোনে নিজে নিজে হয়।
## দেরিতে যোগ দেওয়া খেলোয়াড় হোস্টের কাছে পুরো দলের তালিকা চায়
## (_request_roster) — মাঝম্যাচেও যোগ দেওয়া যায়।
##
## স্কোরের হিসাব: কার গুলিতে কে মরল, সেটা Health-এর last_damage_source
## থেকে বের করা হয় — মারলে তার দল ১ পয়েন্ট পায়। একই দলের সদস্যের
## গায়ে গুলি লাগে না (WeaponManager-এ বন্ধুত্বের যাচাই আছে)।

signal score_changed(score_a: int, score_b: int)
signal time_changed(time_left: float)
signal kill_scored(killer_name: String, victim_name: String, killer_team: int)
signal match_ended(winner_team: int)

const TARGET_SCORE := 30
const MATCH_DURATION := 600.0
const RESPAWN_DELAY := 3.0
const BOTS_PER_TEAM := 3
const BOT_SCENE_PATH := "res://scenes/bot.tscn"
const PLAYER_SCENE_PATH := "res://scenes/player.tscn"
const ARENA_SPAWN_ROOT := "SpawnPoints"

@export var player_path: NodePath
@export var arena_path: NodePath
@export var touch_path: NodePath
@export var hud_path: NodePath

var score_a := 0
var score_b := 0
var time_left := MATCH_DURATION

var _fighters: Array = []
var _spawn_points: Dictionary = {}
var _match_over := false
var _match_started := false
var _last_whole_second := -1
var _winner_team := -1
## ল্যানে কোন পিয়ার কোন দলে (পিয়ার আইডি -> দলের নম্বর)।
var _humans: Dictionary = {}
var _local_player: Node3D = null


func _ready() -> void:
	var arena := get_node_or_null(arena_path)
	if arena == null:
		push_error("TdmRules: arena_path-তে ম্যাপ পাওয়া যায়নি (%s)" % arena_path)
		return
	_collect_spawn_points(arena)
	if LanManager.is_lan():
		_ready_lan()
		return
	var player = get_node_or_null(player_path)
	if player == null:
		push_error("TdmRules: player_path-তে প্লেয়ার পাওয়া যায়নি (%s)" % player_path)
		return
	_register_fighter(player, TeamIdentity.TEAM_A, L10n.t("name_you"), 0)
	player.set_meta("tdm_spawn_index", 0)
	_spawn_bots()
	_start_match()


## ল্যানে হোস্ট নাকি ক্লায়েন্ট — নাকি অফলাইন — সেই অনুযায়ী শুরু।
func _ready_lan() -> void:
	# ম্যাপের সিনে বসানো একা খেলার প্লেয়ার ল্যানে লাগে না — আসল
	# খেলোয়াড়রা "Player_<পিয়ার আইডি>" নামে আলাদা করে জন্মায়।
	var static_player = get_node_or_null(player_path)
	if static_player != null:
		static_player.queue_free()
	if LanManager.is_host():
		LanManager.player_connected.connect(_on_lan_peer_connected)
		LanManager.player_disconnected.connect(_on_lan_peer_disconnected)
		_spawn_lan_host_player()
		_spawn_bots()
		_start_match()
		# হোস্ট মেনুতে থাকতেই কেউ যুক্ত হয়ে থাকলে তাদের এখন দলে বসানো।
		for peer_id in LanManager.connected_peers:
			if peer_id != multiplayer.get_unique_id():
				_on_lan_peer_connected(peer_id)
	else:
		LanManager.server_disconnected.connect(_on_server_left)
		rpc_id(1, "_request_roster")


## হোস্টের নিজের খেলোয়াড় — নীল দলের ০ নম্বর জন্মের জায়গায়।
func _spawn_lan_host_player() -> void:
	var peer_id := multiplayer.get_unique_id()
	var fighter := _spawn_network_player(peer_id, TeamIdentity.TEAM_A, L10n.t("name_host"), 0, 0)
	_bind_local_player(fighter)


## হোস্টের হিসাব (সময়/স্কোর/বট) নাকি অফলাইন — দুটোতেই এই ফোনই মালিক।
func _is_authority() -> bool:
	return LanManager.mode == LanManager.Mode.OFFLINE or LanManager.is_host()


func is_match_over() -> bool:
	return _match_over


func get_score(team_id: int) -> int:
	if team_id == TeamIdentity.TEAM_B:
		return score_b
	return score_a


## এই যোদ্ধার সবচেয়ে কাছের জীবিত শত্রু — বটেরা এটা ডাকে (বট শুধু হোস্টে চলে)।
func get_nearest_enemy(fighter) -> Node3D:
	var my_team := _team_of(fighter)
	var best: Node3D = null
	var best_distance := INF
	for other in _fighters:
		if other == fighter or _team_of(other) == my_team:
			continue
		if other.is_dead():
			continue
		var distance: float = fighter.global_position.distance_to(other.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


func _process(delta: float) -> void:
	if not _match_started or _match_over:
		return
	# সময়ের হিসাব শুধু মালিকের ফোনে — ক্লায়েন্ট হোস্টের পাঠানো সময় দেখে।
	if not _is_authority():
		return
	time_left = maxf(time_left - delta, 0.0)
	var whole_second := int(ceil(time_left))
	if whole_second != _last_whole_second:
		_last_whole_second = whole_second
		time_changed.emit(time_left)
		if LanManager.is_lan():
			rpc("_apply_time", time_left)
	if time_left <= 0.0:
		var winner := -1
		if score_a > score_b:
			winner = TeamIdentity.TEAM_A
		elif score_b > score_a:
			winner = TeamIdentity.TEAM_B
		_end_match(winner)


func _collect_spawn_points(arena: Node) -> void:
	var root := arena.get_node_or_null(ARENA_SPAWN_ROOT)
	if root == null:
		push_error("TdmRules: ম্যাপে SpawnPoints পাওয়া যায়নি")
		return
	for team_id in [TeamIdentity.TEAM_A, TeamIdentity.TEAM_B]:
		_spawn_points[team_id] = []
		var team_name := "TeamA" if team_id == TeamIdentity.TEAM_A else "TeamB"
		var team_node := root.get_node_or_null(team_name)
		if team_node == null:
			continue
		for child in team_node.get_children():
			if child is Marker3D:
				_spawn_points[team_id].append(child)


func _register_fighter(fighter, team_id: int, display_name: String, weapon_index: int) -> void:
	var team := fighter.get_node_or_null("Team") as TeamIdentity
	if team != null:
		team.team_id = team_id
		team.display_name = display_name
	_paint_team_color(fighter, team_id)
	var weapons := fighter.get_node_or_null("Head/Camera3D/WeaponManager") as WeaponManager
	if weapons != null:
		weapons.select_weapon(weapon_index)
	var health = fighter.get_health()
	if health != null:
		health.died.connect(_on_fighter_died.bind(fighter))
	_fighters.append(fighter)


func _spawn_bots() -> void:
	var bot_scene := load(BOT_SCENE_PATH) as PackedScene
	if bot_scene == null:
		push_error("TdmRules: bot সিন লোড হয়নি (%s)" % BOT_SCENE_PATH)
		return
	var bot_names_a: Array[String] = []
	var bot_names_b: Array[String] = []
	for i in 3:
		bot_names_a.append(L10n.t("bot_a") % (i + 1))
	for i in 4:
		bot_names_b.append(L10n.t("bot_b") % (i + 1))
	for i in BOTS_PER_TEAM:
		_spawn_one_bot(bot_scene, TeamIdentity.TEAM_A, bot_names_a[i], i + 1, (i + 1) % 4)
	for i in 4:
		_spawn_one_bot(bot_scene, TeamIdentity.TEAM_B, bot_names_b[i], i, i % 4)


func _spawn_one_bot(bot_scene: PackedScene, team_id: int, display_name: String, spawn_index: int, weapon_index: int) -> void:
	var bot = bot_scene.instantiate()
	if bot == null:
		return
	# নাম সব ফোনে একই রাখা — RPC-তে বট চেনা যায় এই নামেই।
	bot.name = "Bot_%d_%d" % [team_id, spawn_index]
	# বটের authority সবসময় হোস্ট (পিয়ার ১) — AI শুধু হোস্টেই চলে।
	bot.set_multiplayer_authority(1)
	add_child(bot)
	bot.set_rules(self)
	bot.set_meta("tdm_spawn_index", spawn_index)
	_register_fighter(bot, team_id, display_name, weapon_index)
	_place_at_spawn(bot, team_id, spawn_index)
	# হোস্ট বট জন্মালে বাকি ফোনগুলোতেও একই বট জন্মাতে RPC যায়।
	if LanManager.is_lan() and LanManager.is_host():
		rpc("_spawn_bot_rpc", team_id, display_name, spawn_index, weapon_index, bot.name)


func _start_match() -> void:
	var player = get_node_or_null(player_path)
	if player != null and LanManager.mode == LanManager.Mode.OFFLINE:
		_place_at_spawn(player, TeamIdentity.TEAM_A, 0)
	_match_started = true
	score_changed.emit(score_a, score_b)
	time_changed.emit(time_left)


## যোদ্ধার শরীরের রং দলের রং করা — দূর থেকে কে কোন দলের, বোঝা যায়।
## চরিত্র-মডেল থাকলে তার torso-তে দলের রঙের জার্সি বসে; নইলে আগের
## মতো পুরো Body-র ম্যাটেরিয়ালে রং (শুধু দেখানোর দিকের বদল)।
func _paint_team_color(fighter, team_id: int) -> void:
	var model: Node = fighter.get_node_or_null("Body/CharacterModel")
	if model != null and model.has_method("set_team_color"):
		model.set_team_color(TeamIdentity.team_color(team_id))
	var body := fighter.get_node_or_null("Body") as MeshInstance3D
	if body == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TeamIdentity.team_color(team_id)
	body.material_override = mat


func _place_at_spawn(fighter, team_id: int, spawn_index: int) -> void:
	var points: Array = _spawn_points.get(team_id, [])
	if points.is_empty():
		return
	var marker := points[clampi(spawn_index, 0, points.size() - 1)] as Marker3D
	fighter.global_position = marker.global_position
	_face_center(fighter)


## ম্যাপের মাঝখানের দিকে মুখ করা।
func _face_center(fighter) -> void:
	var to_center: Vector3 = Vector3.ZERO - fighter.global_position
	to_center.y = 0.0
	if to_center.length() < 0.1:
		return
	fighter.rotation.y = atan2(-to_center.x, -to_center.z)
	if fighter.has_method("reset_aim"):
		fighter.reset_aim()


func _on_fighter_died(fighter) -> void:
	if _match_over or not _match_started:
		return
	# মৃত যোদ্ধাকে লুকানো — গুলি আর লাগবে না (কলিশন বন্ধ), দেখাও যাবে না।
	# এটা প্রতিটা ফোনে নিজে নিজে হয় (ক্ষতির RPC সব ফোনেই died ডাকে)।
	_hide_fighter(fighter)
	var killer = null
	var health = fighter.get_health()
	if health != null:
		killer = health.last_damage_source
	# স্কোর শুধু মালিকের ফোনে বাড়ে — ক্লায়েন্ট হোস্টের পাঠানো স্কোর দেখে।
	if _is_authority() and killer != null and killer != fighter and _fighters.has(killer):
		var killer_team := _team_of(killer)
		if killer_team == TeamIdentity.TEAM_A:
			score_a += 1
		else:
			score_b += 1
		var killer_name := _display_name_of(killer)
		var victim_name := _display_name_of(fighter)
		score_changed.emit(score_a, score_b)
		kill_scored.emit(killer_name, victim_name, killer_team)
		if LanManager.is_lan():
			rpc("_apply_score", score_a, score_b, killer_name, victim_name, killer_team)
		if score_a >= TARGET_SCORE or score_b >= TARGET_SCORE:
			var winner := TeamIdentity.TEAM_A if score_a >= TARGET_SCORE else TeamIdentity.TEAM_B
			_end_match(winner)
			return
	if not _match_over:
		get_tree().create_timer(RESPAWN_DELAY).timeout.connect(_respawn_fighter.bind(fighter))


func _hide_fighter(fighter) -> void:
	var body := fighter.get_node_or_null("Body") as MeshInstance3D
	if body != null:
		body.visible = false
	var weapon_view := fighter.get_node_or_null("Head/Camera3D/WeaponView") as MeshInstance3D
	if weapon_view != null:
		weapon_view.visible = false
	var collision := fighter.get_node_or_null("Collision") as CollisionShape3D
	if collision != null:
		collision.set_deferred("disabled", true)


func _respawn_fighter(fighter) -> void:
	if _match_over or not is_inside_tree():
		return
	if not _fighters.has(fighter):
		return
	var body := fighter.get_node_or_null("Body") as MeshInstance3D
	if body != null:
		body.visible = true
	var weapon_view := fighter.get_node_or_null("Head/Camera3D/WeaponView") as MeshInstance3D
	if weapon_view != null:
		weapon_view.visible = true
	var collision := fighter.get_node_or_null("Collision") as CollisionShape3D
	if collision != null:
		collision.set_deferred("disabled", false)
	var team_id := _team_of(fighter)
	var spawn_index := int(fighter.get_meta("tdm_spawn_index", 0))
	_place_at_spawn(fighter, team_id, spawn_index)
	fighter.respawn(fighter.global_position)


func _end_match(winner_team: int) -> void:
	if _match_over:
		return
	_match_over = true
	_winner_team = winner_team
	var player = _local_player if _local_player != null else get_node_or_null(player_path)
	if player != null and player.has_method("set_controls_enabled"):
		player.set_controls_enabled(false)
	match_ended.emit(winner_team)
	if LanManager.is_lan() and LanManager.is_host():
		rpc("_apply_match_end", winner_team)


func _team_of(fighter) -> int:
	var team := fighter.get_node_or_null("Team") as TeamIdentity
	if team == null:
		return TeamIdentity.TEAM_A
	return team.team_id


func _display_name_of(fighter) -> String:
	var team := fighter.get_node_or_null("Team") as TeamIdentity
	if team == null or team.display_name == "":
		return "?"
	return team.display_name


# ---------------------------------------------------------------- ল্যান ---

## নেটওয়ার্কের খেলোয়াড় জন্মানো — সব ফোনে একই "Player_<আইডি>" নামে,
## authority ওই খেলোয়াড়ের নিজের ফোনের হাতে থাকে।
func _spawn_network_player(peer_id: int, team_id: int, display_name: String, spawn_index: int, weapon_index: int) -> Node3D:
	var player_scene := load(PLAYER_SCENE_PATH) as PackedScene
	var fighter = player_scene.instantiate() as Node3D
	fighter.name = "Player_%d" % peer_id
	fighter.set_multiplayer_authority(peer_id)
	add_child(fighter)
	fighter.set_meta("tdm_spawn_index", spawn_index)
	_register_fighter(fighter, team_id, display_name, weapon_index)
	_place_at_spawn(fighter, team_id, spawn_index)
	_humans[peer_id] = team_id
	return fighter


## নিজের খেলোয়াড় জন্মালে টাচ কন্ট্রোল আর HUD ওই খেলোয়াড়ের সাথে বাঁধা।
func _bind_local_player(fighter: Node3D) -> void:
	_local_player = fighter
	var touch = get_node_or_null(touch_path)
	if touch != null and touch.has_method("bind_player"):
		touch.bind_player(fighter)
	var hud = get_node_or_null(hud_path)
	if hud != null and hud.has_method("bind_player"):
		hud.bind_player(fighter)


## নতুন খেলোয়াড় যুক্ত হলো (হোস্টের কাজ): কম লোকের দলে বসানো,
## সেই দলের একটা বট সরানো, আর সব ফোনকে জানানো।
func _on_lan_peer_connected(peer_id: int) -> void:
	if not LanManager.is_host():
		return
	if _humans.has(peer_id):
		return
	_assign_and_spawn_player(peer_id)


func _assign_and_spawn_player(peer_id: int) -> void:
	var count_a := _human_count(TeamIdentity.TEAM_A)
	var count_b := _human_count(TeamIdentity.TEAM_B)
	var team_id := TeamIdentity.TEAM_A if count_a <= count_b else TeamIdentity.TEAM_B
	var spawn_index := _human_count(team_id)
	var display_name := L10n.t("name_player") % peer_id
	_spawn_network_player(peer_id, team_id, display_name, spawn_index, 0)
	# নতুন খেলোয়াড় ঠিক যে জন্মের জায়গাটা নিল, সেই জায়গার বটটাই সরে।
	var removed_bot := _remove_one_bot(team_id, spawn_index)
	rpc("_spawn_player_rpc", peer_id, team_id, display_name, spawn_index, 0)
	if not removed_bot.is_empty():
		rpc("_remove_bot_rpc", removed_bot["name"])


func _human_count(team_id: int) -> int:
	var count := 0
	for peer_id in _humans:
		if int(_humans[peer_id]) == team_id:
			count += 1
	return count


## খেলোয়াড় চলে গেলে (হোস্টের কাজ): তার জায়গায় আবার বট বসানো।
func _on_lan_peer_disconnected(peer_id: int) -> void:
	if not LanManager.is_host():
		return
	if not _humans.has(peer_id):
		return
	var team_id := int(_humans[peer_id])
	_humans.erase(peer_id)
	var fighter := get_node_or_null("Player_%d" % peer_id)
	var freed_index := 0
	if fighter != null:
		freed_index = int(fighter.get_meta("tdm_spawn_index", 0))
		_despawn_fighter(fighter)
	rpc("_remove_player_rpc", peer_id)
	# চলে যাওয়া খেলোয়াড়ের জন্মের জায়গায় আবার বট বসে।
	var bot_scene := load(BOT_SCENE_PATH) as PackedScene
	if bot_scene != null:
		var bot_name := L10n.t("bot_a") % (freed_index + 1) if team_id == TeamIdentity.TEAM_A else L10n.t("bot_b") % (freed_index + 1)
		_spawn_one_bot(bot_scene, team_id, bot_name, freed_index, 0)


## ওই দলের ওই জন্মের জায়গার বটটা সরানো (আসল খেলোয়াড় তার জায়গা নিল)।
## ফেরত: সরানো বটের তথ্য (নামসহ) — বাকি ফোনগুলোকে জানাতে লাগে।
func _remove_one_bot(team_id: int, spawn_index: int) -> Dictionary:
	var best: Node3D = null
	for fighter in _fighters:
		if fighter is BotController and _team_of(fighter) == team_id:
			if int(fighter.get_meta("tdm_spawn_index", 0)) == spawn_index:
				best = fighter
				break
	if best == null:
		# ওই জায়গায় বট না থাকলে (আগেই সরে গেছে) দলের শেষ বটটা সরানো।
		var best_index := -1
		for fighter in _fighters:
			if fighter is BotController and _team_of(fighter) == team_id:
				var index := int(fighter.get_meta("tdm_spawn_index", 0))
				if index > best_index:
					best_index = index
					best = fighter
	if best == null:
		return {}
	var info := {"name": best.name, "spawn_index": int(best.get_meta("tdm_spawn_index", 0))}
	_despawn_fighter(best)
	return info


func _despawn_fighter(fighter: Node) -> void:
	_fighters.erase(fighter)
	fighter.queue_free()


## হোস্টের ফোন বন্ধ হলে ক্লায়েন্ট মেনুতে ফিরে যায় (ম্যাচ হোস্টেই চলে)।
func _on_server_left() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


## দেরিতে যোগ দেওয়া খেলোয়াড়ের অনুরোধ (হোস্টের কাজ): এখনকার সব
## যোদ্ধা + স্কোর + সময় শুধু ওই খেলোয়াড়কে পাঠানো।
@rpc("any_peer", "call_remote", "reliable")
func _request_roster() -> void:
	if not LanManager.is_host():
		return
	var requester := multiplayer.get_remote_sender_id()
	for fighter in _fighters:
		if fighter is PlayerController:
			rpc_id(requester, "_spawn_player_rpc",
				fighter.get_multiplayer_authority(),
				_team_of(fighter),
				_display_name_of(fighter),
				int(fighter.get_meta("tdm_spawn_index", 0)), 0)
		elif fighter is BotController:
			rpc_id(requester, "_spawn_bot_rpc",
				_team_of(fighter),
				_display_name_of(fighter),
				int(fighter.get_meta("tdm_spawn_index", 0)), 0,
				fighter.name)
	rpc_id(requester, "_apply_score", score_a, score_b, "", "", -1)
	rpc_id(requester, "_apply_time", time_left)
	if _match_over:
		rpc_id(requester, "_apply_match_end", _winner_team)


## হোস্টের পাঠানো খেলোয়াড় জন্মানো — নামে আগেই থাকলে (আবার পাঠালে) বাদ।
@rpc("any_peer", "call_remote", "reliable")
func _spawn_player_rpc(peer_id: int, team_id: int, display_name: String, spawn_index: int, weapon_index: int) -> void:
	if get_node_or_null("Player_%d" % peer_id) != null:
		return
	var fighter := _spawn_network_player(peer_id, team_id, display_name, spawn_index, weapon_index)
	if peer_id == multiplayer.get_unique_id():
		_bind_local_player(fighter)
	_match_started = true


## হোস্টের পাঠানো বট জন্মানো — নামে আগেই থাকলে বাদ।
@rpc("any_peer", "call_remote", "reliable")
func _spawn_bot_rpc(team_id: int, display_name: String, spawn_index: int, weapon_index: int, bot_name: String) -> void:
	if get_node_or_null(bot_name) != null:
		return
	var bot_scene := load(BOT_SCENE_PATH) as PackedScene
	if bot_scene == null:
		return
	var bot = bot_scene.instantiate()
	bot.name = bot_name
	bot.set_multiplayer_authority(1)
	add_child(bot)
	bot.set_rules(self)
	bot.set_meta("tdm_spawn_index", spawn_index)
	_register_fighter(bot, team_id, display_name, weapon_index)
	_place_at_spawn(bot, team_id, spawn_index)
	_match_started = true


## হোস্টের পাঠানো বট-সরানো।
@rpc("any_peer", "call_remote", "reliable")
func _remove_bot_rpc(bot_name: String) -> void:
	var bot := get_node_or_null(bot_name)
	if bot != null:
		_despawn_fighter(bot)


## হোস্টের পাঠানো খেলোয়াড়-সরানো।
@rpc("any_peer", "call_remote", "reliable")
func _remove_player_rpc(peer_id: int) -> void:
	_humans.erase(peer_id)
	var fighter := get_node_or_null("Player_%d" % peer_id)
	if fighter != null:
		_despawn_fighter(fighter)


## হোস্টের পাঠানো স্কোর/কিল ফিড — HUD একই সিগন্যাল শুনে দেখায়।
@rpc("any_peer", "call_remote", "reliable")
func _apply_score(new_a: int, new_b: int, killer_name: String, victim_name: String, killer_team: int) -> void:
	score_a = new_a
	score_b = new_b
	_match_started = true
	score_changed.emit(score_a, score_b)
	if killer_name != "":
		kill_scored.emit(killer_name, victim_name, killer_team)


## হোস্টের পাঠানো ম্যাচের সময়।
@rpc("any_peer", "call_remote", "reliable")
func _apply_time(new_time_left: float) -> void:
	time_left = new_time_left
	_match_started = true
	time_changed.emit(time_left)


## হোস্টের পাঠানো ম্যাচ-শেষ।
@rpc("any_peer", "call_remote", "reliable")
func _apply_match_end(winner_team: int) -> void:
	if _match_over:
		return
	_match_over = true
	_winner_team = winner_team
	if _local_player != null and _local_player.has_method("set_controls_enabled"):
		_local_player.set_controls_enabled(false)
	match_ended.emit(winner_team)
