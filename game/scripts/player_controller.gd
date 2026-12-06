class_name PlayerController
extends CharacterBody3D
## প্লেয়ারের প্রাথমিক কন্ট্রোলার (ধাপ ১-এর ভিত্তি) — সম্পূর্ণ টাচ-ভিত্তিক।
##
## এই স্ক্রিপ্ট নিজে কোনো কিবোর্ড/মাউস/ইনপুট ম্যাপ পড়ে না।
## সব ইনপুট আসে টাচ কন্ট্রোল স্তর থেকে (scripts/touch_controls.gd):
## - ভার্চুয়াল জয়স্টিক  -> set_move_input()
## - ডান দিকে টাচ টানা   -> apply_look()
## - টাচ বোতামগুলো       -> request_jump(), set_shoot_pressed(),
##                          request_reload(), request_switch_weapon()
##
## এখন যা হয়: হাঁটা, দৌড় (জয়স্টিক পুরোপুরি ঠেললে), লাফ, ক্যামেরা ঘোরা,
## আর ক্যামেরার নিচে থাকা WeaponManager দিয়ে সত্যিকারের গুলি/রিলোড/
## অস্ত্র-বদল। সিগন্যালগুলো এখনো পাঠানো হয় (পরে স্কোর/শব্দের জন্য)।
## প্রাণের হিসাব Health নোডে (scripts/health.gd); প্রাণ শেষ হলে প্লেয়ার
## থামে ও died সিগন্যাল যায় — রিস্পনের আসল নিয়ম টিডিএম ধাপে আসবে,
## এখানে respawn() দিয়ে ভিত্তি রাখা হলো।
##
## ল্যান (ধাপ ৩): প্রতিটা ফোনে প্রতিটা খেলোয়াড়ের একই নোড থাকে
## (নাম "Player_<পিয়ার আইডি>")। নিজের খেলোয়াড় শুধু নিজের ফোনে
## চলে (authority = নিজের পিয়ার আইডি) আর ~১৫ বার/সেকেন্ডে নিজের
## অবস্থা RPC-তে পাঠায়; অন্যের খেলোয়াড় দূরের ফোনে শুধু সেই অবস্থা
## দেখে নড়ে — টাচ ইনপুট বা নিজের ফিজিক্স সেখানে চলে না। দূরের
## খেলোয়াড়ের ক্যামেরা বন্ধ থাকে, পর্দায় শুধু নিজের ক্যামেরাই দেখায়।
##
## সিনের কাঠামো যেমন আশা করা হয় (scenes/player.tscn):
##   Player (CharacterBody3D, এই স্ক্রিপ্ট)
##   ├── Body (MeshInstance3D)          — জায়গা-ধরা শরীর
##   ├── Collision (CollisionShape3D)   — ক্যাপসুল
##   ├── Health (Node)                  — প্রাণের হিসাব
##   └── Head (Node3D)                  — ওপরে-নিচে তাকানো এখানে ঘোরে
##       └── Camera3D
##           ├── WeaponManager (Node3D) — অস্ত্র চালানো
##           ├── WeaponView (MeshInstance3D) — জায়গা-ধরা বন্দুক
##           └── MuzzlePoint (Marker3D)

signal shoot_requested
signal reload_requested
signal switch_weapon_requested
signal died

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 4.8
@export var acceleration := 12.0
## জয়স্টিক এই পরিমাণের বেশি ঠেললে দৌড় শুরু হবে (০–১ এর মধ্যে)।
@export var sprint_threshold := 0.92
## টাচ টানায় ক্যামেরা কতটা ঘুরবে (রেডিয়ান প্রতি পিক্সেল)।
@export var look_sensitivity := 0.004
## ক্যামেরা ওপরে/নিচে সর্বোচ্চ কত ডিগ্রি তাকাবে।
@export var pitch_limit_degrees := 80.0
## ল্যানে নিজের অবস্থা কত ঘন ঘন পাঠানো হবে (সেকেন্ড)।
@export var net_sync_interval := 0.066

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

## জয়স্টিকের বর্তমান মান: x = ডানে/বামে, y = সামনে(-)/পেছনে(+)। দৈর্ঘ্য সর্বোচ্চ ১।
var move_input := Vector2.ZERO

var _pitch := 0.0
var _shoot_pressed := false
var _jump_buffer := 0.0
var _is_dead := false
## ম্যাচ শেষ হলে টিডিএমের নিয়ম এটা বন্ধ করে — হাঁটা/গুলি সব থামে।
var _controls_disabled := false
## ল্যানে দূরের খেলোয়াড়ের শেষ পাওয়া অবস্থা (নড়াচড়া এদিকে মেলানো হয়)।
var _net_position := Vector3.ZERO
var _net_yaw := 0.0
var _net_pitch := 0.0
var _net_weapon_index := 0
var _sync_timer := 0.0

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
	if _is_remote_player():
		# দূরের খেলোয়াড়ের ক্যামেরা পর্দায় আসবে না — শুধু শরীর দেখা যাবে।
		camera.current = false
		_net_position = global_position
		_net_yaw = rotation.y


## এই খেলোয়াড় কি অন্য ফোনের (এই ফোনে শুধু দেখা যায়)?
func _is_remote_player() -> bool:
	return LanManager.is_lan() and multiplayer.get_unique_id() != get_multiplayer_authority()


## অন্য স্ক্রিপ্টের (অস্ত্রের রে-কাস্ট, HUD) জন্য।
func get_health() -> Health:
	return health


func is_dead() -> bool:
	return _is_dead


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
	_shoot_pressed = false
	weapon_manager.set_trigger_pressed(false)
	died.emit()


## নির্দিষ্ট জায়গায় পূর্ণ প্রাণে ফিরে আসা — টিডিএমের রিস্পন পরে এটাই ডাকবে।
func respawn(at_position: Vector3) -> void:
	global_position = at_position
	velocity = Vector3.ZERO
	health.reset_health()
	_is_dead = false
	if _is_remote_player():
		_net_position = at_position


## টাচ নিয়ন্ত্রণ বন্ধ/চালু — ম্যাচ শেষ হলে টিডিএমের নিয়ম বন্ধ করে দেয়।
func set_controls_enabled(enabled: bool) -> void:
	_controls_disabled = not enabled
	if _controls_disabled:
		_shoot_pressed = false
		weapon_manager.set_trigger_pressed(false)


## ক্যামেরার তাকানো শূন্যে ফেরানো — জন্মের জায়গায় ফিরলে টিডিএমের নিয়ম ডাকে।
func reset_aim() -> void:
	_pitch = 0.0
	head.rotation.x = 0.0


## টাচ জয়স্টিক থেকে ডাকা হয়।
func set_move_input(value: Vector2) -> void:
	if _is_remote_player():
		return
	move_input = value.limit_length(1.0)


## ডান দিকের টাচ টানা থেকে ডাকা হয় (relative = কত পিক্সেল টানা হলো)।
func apply_look(relative: Vector2) -> void:
	if _is_remote_player():
		return
	rotate_y(-relative.x * look_sensitivity)
	_pitch = clampf(
		_pitch - relative.y * look_sensitivity,
		deg_to_rad(-pitch_limit_degrees),
		deg_to_rad(pitch_limit_degrees)
	)
	head.rotation.x = _pitch


## লাফ বোতাম থেকে ডাকা হয়। মাটিতে না থাকলে অল্প সময় অপেক্ষা করে,
## মাটি ছুঁলেই লাফ হয় (বোতাম চাপার অনুভূতি যেন হারিয়ে না যায়)।
func request_jump() -> void:
	if _is_remote_player():
		return
	if _is_dead or _controls_disabled:
		return
	_jump_buffer = 0.15


## গুলি বোতাম চেপে ধরলে true, ছাড়লে false (বোতামের button_down/button_up)।
## চাপটা WeaponManager-এর কাছেও যায় — সেখানেই আসল গুলি হয়।
func set_shoot_pressed(pressed: bool) -> void:
	if _is_remote_player():
		return
	if _is_dead or _controls_disabled:
		pressed = false
	if pressed and not _shoot_pressed:
		shoot_requested.emit()
	_shoot_pressed = pressed
	weapon_manager.set_trigger_pressed(pressed)


func is_shoot_pressed() -> bool:
	return _shoot_pressed


## রিলোড বোতাম থেকে ডাকা হয়।
func request_reload() -> void:
	if _is_remote_player():
		return
	if _is_dead:
		return
	reload_requested.emit()
	weapon_manager.start_reload()


## অস্ত্র-বদল বোতাম থেকে ডাকা হয়।
func request_switch_weapon() -> void:
	if _is_remote_player():
		return
	if _is_dead:
		return
	switch_weapon_requested.emit()
	weapon_manager.cycle_weapon()


## ল্যানে দূরের ফোন থেকে আসা অবস্থা — এই ফোনে শুধু দেখার জন্য রাখা হয়।
@rpc("any_peer", "call_remote", "unreliable")
func receive_state(pos: Vector3, yaw: float, pitch: float, weapon_index: int) -> void:
	_net_position = pos
	_net_yaw = yaw
	_net_pitch = pitch
	_net_weapon_index = weapon_index


func _physics_process(delta: float) -> void:
	# দূরের খেলোয়াড়: নিজে কিছু করে না — পাওয়া অবস্থার দিকে মসৃণভাবে যায়।
	if _is_remote_player():
		_apply_remote_state(delta)
		return
	# মৃত প্লেয়ার থেমে থাকে — মাধ্যাকর্ষণ চালানো হয় না, কারণ
	# রিস্পনের সময় টিডিএমের নিয়ম কলিশন বন্ধ রাখে; মাধ্যাকর্ষণ
	# চালালে মৃত শরীর মাটির নিচে পড়ে যেত।
	if _is_dead:
		velocity = Vector3.ZERO
		_send_state(delta)
		return
	# ম্যাচ-শেষের প্লেয়ার নড়ে না — শুধু মাটিতে থেমে থাকে।
	if _controls_disabled:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		_send_state(delta)
		return

	# মাধ্যাকর্ষণ।
	if not is_on_floor():
		velocity.y -= gravity * delta

	# লাফ (বোতাম থেকে আসা অনুরোধ)।
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	if _jump_buffer > 0.0 and is_on_floor():
		velocity.y = jump_velocity
		_jump_buffer = 0.0

	# চলাচল — প্লেয়ার যেদিকে মুখ করে আছে সেই অনুযায়ী।
	# জয়স্টিক ওপরে ঠেলা = move_input.y ঋণাত্মক = সামনে (-Z)।
	var direction := (transform.basis * Vector3(move_input.x, 0.0, move_input.y))
	direction.y = 0.0
	direction = direction.normalized()

	var strength := move_input.length()
	var speed := walk_speed * strength
	if strength >= sprint_threshold:
		speed = sprint_speed

	if direction != Vector3.ZERO:
		velocity.x = move_toward(velocity.x, direction.x * speed, acceleration * sprint_speed * delta)
		velocity.z = move_toward(velocity.z, direction.z * speed, acceleration * sprint_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * sprint_speed * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * sprint_speed * delta)

	move_and_slide()
	_send_state(delta)


## দূরের খেলোয়াড়ের নড়াচড়া: পাওয়া অবস্থার দিকে মেলানো; অনেক
## দূরে হলে (রিস্পন) সরাসরি বসানো। অস্ত্র বদলালেও এখানে মিলিয়ে নেওয়া হয়।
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


## ল্যানে নিজের অবস্থা বাকি ফোনগুলোকে পাঠানো — নির্দিষ্ট সময় পর পর।
func _send_state(delta: float) -> void:
	if not LanManager.is_lan():
		return
	_sync_timer += delta
	if _sync_timer < net_sync_interval:
		return
	_sync_timer = 0.0
	rpc("receive_state", global_position, rotation.y, _pitch, weapon_manager.get_weapon_index())
