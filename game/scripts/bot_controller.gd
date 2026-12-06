class_name BotController
extends CharacterBody3D
## বট যোদ্ধা — টিডিএমে খালি জায়গা ভরে (PRD: ৪ বনাম ৪, খালি জায়গায় বট)।
##
## প্লেয়ারের মতোই গঠন (scenes/bot.tscn): একই Health, একই WeaponManager
## (ক্যামেরার রে-কাস্টে গুলি), একই অস্ত্রের তালিকা। পার্থক্য শুধু
## নিয়ন্ত্রণে — টাচের বদলে সহজ AI: সবচেয়ে কাছের শত্রুর দিকে হাঁটা,
## লক্ষ্য করে গুলি, আড়াল দেখলে গুলি থামানো (লাইন-অফ-সাইট রে-কাস্ট)।
## প্রতিক্রিয়ার দেরি ও লক্ষ্যে ছোট ভুল ইচ্ছা করে রাখা — বট যেন
## নিখুঁত নিশানাবাজ না হয়।
##
## সীমা (সত্যি কথা): চলাচলে কোনো পথ-খোঁজা (navigation) নেই — বট
## সরাসরি শত্রুর দিকে হাঁটে, দেয়ালে আটকালে পাশ কাটায়; ম্যাপের
## জটিল আড়ালে কখনো আটকে যেতে পারে। ল্যানে আসল খেলোয়াড় এলে বট
## সেই জায়গা ছেড়ে দেবে (ধাপ ৩)।

signal died

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 4.8
@export var acceleration := 12.0
## ক্যামেরা ওপরে/নিচে সর্বোচ্চ কত ডিগ্রি তাকাবে।
@export var pitch_limit_degrees := 80.0
## কত দূরে থাকলে বট থেমে গুলি করে (এর চেয়ে কাছে এলে পেছায়, দূরে এলে এগোয়)।
@export var preferred_range := 14.0
## নিশানায় ভুলের পরিমাণ (রেডিয়ান) — বড় হলে বট বেশি মিস করে।
@export var aim_error := 0.05

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var rules: TdmRules = null

var _pitch := 0.0
var _is_dead := false
var _target: Node3D = null
var _has_line_of_sight := false
var _target_seen_since := 0.0
var _reaction_delay := 0.6
var _aim_offset := Vector2.ZERO
var _aim_offset_timer := 0.0
var _strafe_dir := 1.0
var _strafe_timer := 0.0
var _semi_pulse_timer := 0.0
## ল্যানে হোস্ট থেকে পাওয়া অবস্থা (ক্লায়েন্টের ফোনে বট এদিকে যায়)।
var _net_position := Vector3.ZERO
var _net_yaw := 0.0
var _net_pitch := 0.0
var _net_weapon_index := 0
var _sync_timer := 0.0
## ল্যানে অবস্থা পাঠানোর বিরতি (সেকেন্ড) — player_controller-এর মতোই।
var net_sync_interval := 0.066

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var health: Health = $Health
@onready var weapon_manager: WeaponManager = $Head/Camera3D/WeaponManager
@onready var muzzle_point: Marker3D = $Head/Camera3D/MuzzlePoint


func _ready() -> void:
	# ফিজিক্স লেয়ার: 2 = Player (project.godot-এর layer_names দেখো)।
	collision_layer = 2
	collision_mask = 1
	add_to_group("damageable")
	weapon_manager.setup(self, camera, muzzle_point)
	health.died.connect(_on_died)
	if _is_remote_bot():
		_net_position = global_position
		_net_yaw = rotation.y


## এই বট কি অন্য ফোনের (এই ফোনে শুধু দেখা যায়)? বটের authority
## সবসময় হোস্ট (পিয়ার ১) — ক্লায়েন্টের ফোনে তাই দূরের বট।
func _is_remote_bot() -> bool:
	return LanManager.is_lan() and not LanManager.is_host()


## টিডিএমের নিয়ম জন্মের সময় এটা ডাকে।
func set_rules(value: TdmRules) -> void:
	rules = value


func get_health() -> Health:
	return health


func is_dead() -> bool:
	return _is_dead


func get_team_id() -> int:
	var team := get_node_or_null("Team") as TeamIdentity
	if team == null:
		return TeamIdentity.TEAM_A
	return team.team_id


func get_display_name() -> String:
	var team := get_node_or_null("Team") as TeamIdentity
	if team == null or team.display_name == "":
		return L10n.t("bot_fallback")
	return team.display_name


## গুলির ঝাঁকি — WeaponManager প্রতিটা গুলিতে ডাকে। ক্যামেরা ওপরে ওঠে।
func add_recoil(amount_degrees: float) -> void:
	_pitch = clampf(
		_pitch + deg_to_rad(amount_degrees),
		deg_to_rad(-pitch_limit_degrees),
		deg_to_rad(pitch_limit_degrees)
	)
	head.rotation.x = _pitch


func _on_died() -> void:
	_is_dead = true
	weapon_manager.set_trigger_pressed(false)
	_target = null
	died.emit()


## নির্দিষ্ট জায়গায় পূর্ণ প্রাণে ফিরে আসা — টিডিএমের রিস্পন এটাই ডাকে।
func respawn(at_position: Vector3) -> void:
	global_position = at_position
	velocity = Vector3.ZERO
	health.reset_health()
	_is_dead = false
	_target = null
	_pitch = 0.0
	head.rotation.x = 0.0
	if _is_remote_bot():
		_net_position = at_position


## ল্যানে হোস্ট থেকে আসা বটের অবস্থা — ক্লায়েন্টের ফোনে শুধু দেখার জন্য।
@rpc("any_peer", "call_remote", "unreliable")
func receive_state(pos: Vector3, yaw: float, pitch: float, weapon_index: int) -> void:
	_net_position = pos
	_net_yaw = yaw
	_net_pitch = pitch
	_net_weapon_index = weapon_index


## ক্যামেরার তাকানো শূন্যে ফেরানো — জন্মের জায়গায় ফিরলে টিডিএমের নিয়ম ডাকে।
func reset_aim() -> void:
	_pitch = 0.0
	head.rotation.x = 0.0


func _physics_process(delta: float) -> void:
	# ক্লায়েন্টের ফোনে বট নিজে কিছু করে না — হোস্টের পাঠানো অবস্থার
	# দিকে মসৃণভাবে যায় (গুলি/চলাচল সব হোস্টেই হিসাব হয়)।
	if _is_remote_bot():
		_apply_remote_state(delta)
		return
	# মৃত বট থেমে থাকে — মাধ্যাকর্ষণ চালানো হয় না, কারণ রিস্পনের
	# সময় টিডিএমের নিয়ম কলিশন বন্ধ রাখে; মাধ্যাকর্ষণ চালালে মৃত
	# শরীর মাটির নিচে পড়ে যেত।
	if _is_dead:
		velocity = Vector3.ZERO
		return
	if rules == null or rules.is_match_over():
		weapon_manager.set_trigger_pressed(false)
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	_update_target(delta)
	_aim_at_target(delta)
	_update_fire(delta)
	_update_movement(delta)
	move_and_slide()
	_send_state(delta)


## দূরের বটের নড়াচড়া: পাওয়া অবস্থার দিকে মেলানো; অনেক দূরে হলে
## (রিস্পন) সরাসরি বসানো। অস্ত্র বদলালেও এখানে মিলিয়ে নেওয়া হয়।
func _apply_remote_state(delta: float) -> void:
	var diff := _net_position - global_position
	if diff.length() > 4.0:
		global_position = _net_position
	else:
		global_position = global_position.lerp(_net_position, clampf(delta * 12.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(delta * 12.0, 0.0, 1.0))
	_pitch = _net_pitch
	head.rotation.x = _pitch
	if weapon_manager != null and weapon_manager.get_weapon_index() != _net_weapon_index:
		weapon_manager.select_weapon(_net_weapon_index)


## ল্যানে হোস্ট নিজের বটের অবস্থা বাকি ফোনগুলোকে পাঠায়।
func _send_state(delta: float) -> void:
	if not LanManager.is_lan():
		return
	_sync_timer += delta
	if _sync_timer < net_sync_interval:
		return
	_sync_timer = 0.0
	rpc("receive_state", global_position, rotation.y, _pitch, weapon_manager.get_weapon_index())


## সবচেয়ে কাছের জীবিত শত্রু বাছা; নতুন শত্রু পেলে প্রতিক্রিয়ার
## ঘড়ি আবার শুরু হয় (বট সাথে সাথে গুলি করে না)।
func _update_target(delta: float) -> void:
	var enemy := rules.get_nearest_enemy(self)
	if enemy != _target:
		_target = enemy
		_target_seen_since = 0.0
		_reaction_delay = randf_range(0.4, 0.9)
	if _target != null:
		_target_seen_since += delta
		_has_line_of_sight = _check_line_of_sight(_target)
	else:
		_has_line_of_sight = false
	_aim_offset_timer -= delta
	if _aim_offset_timer <= 0.0:
		_aim_offset = Vector2(
			randf_range(-aim_error, aim_error),
			randf_range(-aim_error, aim_error)
		)
		_aim_offset_timer = 0.5


## ক্যামেরা থেকে শত্রুর বুক পর্যন্ত রে-কাস্ট — মাঝে দেয়াল/ঘর
## থাকলে গুলি চলে না (আড়ালের পেছনে অন্ধভাবে গুলি নয়)।
func _check_line_of_sight(target: Node3D) -> bool:
	var from := camera.global_position
	var to: Vector3 = target.global_position + Vector3(0.0, 1.2, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1 | 2
	if self is CollisionObject3D:
		query.exclude = [get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return false
	var node := result["collider"] as Node
	while node != null:
		if node == target:
			return true
		node = node.get_parent()
	return false


## শরীর ও ক্যামেরা শত্রুর দিকে ঘোরানো — ছোট ভুলসহ, যেন বট
## মানুষের মতো মাঝে মাঝে মিস করে।
func _aim_at_target(delta: float) -> void:
	if _target == null:
		return
	var target_point: Vector3 = _target.global_position + Vector3(0.0, 1.2, 0.0)
	var to_target := target_point - camera.global_position
	var desired_yaw := atan2(-to_target.x, -to_target.z)
	var horizontal := Vector2(to_target.x, to_target.z).length()
	var desired_pitch := atan2(to_target.y, horizontal)
	desired_yaw += _aim_offset.x
	desired_pitch += _aim_offset.y
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * 8.0, 0.0, 1.0))
	_pitch = lerpf(
		_pitch,
		clampf(desired_pitch, deg_to_rad(-pitch_limit_degrees), deg_to_rad(pitch_limit_degrees)),
		clampf(delta * 8.0, 0.0, 1.0)
	)
	head.rotation.x = _pitch


## গুলি চালানো: শত্রু দেখা যাচ্ছে + প্রতিক্রিয়ার সময় পেরিয়েছে +
## পাল্লার ভেতরে + নিশানা মোটামুটি মিলেছে — তবেই ট্রিগার।
func _update_fire(delta: float) -> void:
	var want_fire := false
	if _target != null and _has_line_of_sight and _target_seen_since >= _reaction_delay:
		var distance := global_position.distance_to(_target.global_position)
		if distance <= weapon_manager.current_weapon().range_meters:
			var to_target: Vector3 = (
				_target.global_position + Vector3(0.0, 1.2, 0.0)
				- camera.global_position
			).normalized()
			var forward := -camera.global_transform.basis.z
			if forward.dot(to_target) > 0.995:
				want_fire = true
	if not want_fire:
		weapon_manager.set_trigger_pressed(false)
		_semi_pulse_timer = 0.0
		return
	if weapon_manager.current_weapon().automatic:
		weapon_manager.set_trigger_pressed(true)
	else:
		# আধা-স্বয়ংক্রিয় অস্ত্র (শটগান/স্নাইপার): চাপ দিয়ে ছেড়ে
		# দেওয়া — প্রতি চাপে এক গুলি।
		_semi_pulse_timer -= delta
		if _semi_pulse_timer <= 0.0:
			weapon_manager.set_trigger_pressed(true)
			_semi_pulse_timer = weapon_manager.current_weapon().shot_interval() + 0.4
		else:
			weapon_manager.set_trigger_pressed(false)


## চলাচল: দূরে থাকলে এগোনো (অনেক দূরে দৌড়), কাছে এলে পেছানো,
## গুলির পাল্লায় থাকলে পাশে সরে সরে গুলি করা। দেয়ালে আটকালে পাশ কাটানো।
func _update_movement(delta: float) -> void:
	var move_dir := Vector3.ZERO
	var speed := walk_speed
	if _target == null:
		var to_center := Vector3.ZERO - global_position
		to_center.y = 0.0
		if to_center.length() > 2.0:
			move_dir = to_center.normalized()
	else:
		var to_target: Vector3 = _target.global_position - global_position
		to_target.y = 0.0
		var distance := to_target.length()
		var forward := -global_transform.basis.z
		var right := global_transform.basis.x
		if distance > preferred_range + 4.0:
			move_dir = to_target.normalized()
			speed = sprint_speed
		elif distance < preferred_range - 6.0:
			move_dir = -forward
		else:
			_strafe_timer -= delta
			if _strafe_timer <= 0.0:
				_strafe_dir = -_strafe_dir
				_strafe_timer = randf_range(0.8, 1.6)
			move_dir = right * _strafe_dir
	if is_on_wall():
		var right := global_transform.basis.x
		move_dir = (move_dir + right * _strafe_dir).normalized()
	move_dir.y = 0.0
	if move_dir != Vector3.ZERO:
		move_dir = move_dir.normalized()
		velocity.x = move_toward(velocity.x, move_dir.x * speed, acceleration * sprint_speed * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * speed, acceleration * sprint_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * sprint_speed * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * sprint_speed * delta)
