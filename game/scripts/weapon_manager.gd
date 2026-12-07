class_name WeaponManager
extends Node3D
## অস্ত্র চালানো — প্লেয়ারের ক্যামেরার নিচে থাকে (scenes/player.tscn)।
##
## কাজ: গুলির হিসাব (ম্যাগাজিন/রিলোড), ক্যামেরার মাঝখান থেকে রে-কাস্ট করে
## আঘাত বের করা, লক্ষ্যের Health-এ ক্ষতি পৌঁছে দেওয়া, আর প্রতিক্রিয়ার
## ভিত্তি (ক্যামেরার ঝাঁকি, আঘাতের চিহ্ন, ট্রেসার রেখা, HUD-এর সিগন্যাল)।
##
## শব্দ: ShotSound/ReloadSound/EmptySound/HitSound নামে AudioStreamPlayer3D
## নোড রাখা আছে, কিন্তু এখন কোনো শব্দ বসানো নেই — আসল রেকর্ড করা শব্দ
## ধাপ ৪-এ বসবে (PRD-র নিয়ম: কোডে বানানো শব্দ নয়)। নোডে stream থাকলেই
## বাজবে, না থাকলে চুপ — তাই এখন _play() ডাকাগুলো নিরাপদ।

signal weapon_changed(display_name: String)
signal ammo_changed(magazine: int, magazine_size: int)
signal reload_started
signal reload_finished
signal fired
signal hit_dealt(killed: bool)
signal empty_clicked

## রে-কাস্ট যেসব স্তরে আঘাত খুঁজবে: 1=World, 2=Player, 3=Target (project.godot)।
const HIT_MASK := 1 | 2 | 4

var _weapons: Array[WeaponData] = []
var _current_index := 0
var _magazine := 0
var _cooldown := 0.0
var _reload_left := 0.0
var _reloading := false
var _trigger_held := false

var _owner_player: Node3D
var _camera: Camera3D
var _muzzle: Node3D
## ক্যামেরার নিচের WeaponView নোড — তার সন্তানরা (Gun_rifle ইত্যাদি)
## আসল বন্দুকের মডেল; কোনটা দেখা যাবে তা এখান থেকে বদলানো হয়।
var _weapon_view: Node3D
var _view_prepared := false

@onready var shot_sound: AudioStreamPlayer3D = $ShotSound
@onready var reload_sound: AudioStreamPlayer3D = $ReloadSound
@onready var empty_sound: AudioStreamPlayer3D = $EmptySound
@onready var hit_sound: AudioStreamPlayer3D = $HitSound


## প্লেয়ার কন্ট্রোলার _ready()-তে ডাকে।
func setup(owner_player: Node3D, camera: Camera3D, muzzle: Node3D) -> void:
	_owner_player = owner_player
	_camera = camera
	_muzzle = muzzle
	_weapons = WeaponDatabase.get_all()
	_current_index = 0
	_magazine = current_weapon().magazine_size
	weapon_changed.emit(current_weapon().display_name)
	ammo_changed.emit(_magazine, current_weapon().magazine_size)
	_update_weapon_view()


func current_weapon() -> WeaponData:
	return _weapons[_current_index]


func get_weapon_name() -> String:
	if _weapons.is_empty():
		return ""
	return current_weapon().display_name


func get_magazine() -> int:
	return _magazine


func get_magazine_size() -> int:
	if _weapons.is_empty():
		return 0
	return current_weapon().magazine_size


func is_reloading() -> bool:
	return _reloading


## এখন কোন অস্ত্র হাতে (নম্বর) — ল্যানে দূরের ফোনকে জানাতে লাগে।
func get_weapon_index() -> int:
	return _current_index


## গুলি বোতাম থেকে (প্লেয়ার কন্ট্রোলার হয়ে আসে)।
func set_trigger_pressed(pressed: bool) -> void:
	var was_held := _trigger_held
	_trigger_held = pressed
	# আধা-স্বয়ংক্রিয় অস্ত্র (শটগান/স্নাইপার) শুধু চাপের মুহূর্তে একবার গুলি করে।
	if pressed and not was_held and not _weapons.is_empty() and not current_weapon().automatic:
		_try_fire()


func start_reload() -> void:
	if _weapons.is_empty() or _reloading:
		return
	if _magazine >= current_weapon().magazine_size:
		return
	_reloading = true
	_reload_left = current_weapon().reload_time
	reload_started.emit()
	_play(reload_sound)


## নির্দিষ্ট নম্বরের অস্ত্র বেছে নেওয়া — বটেরা জন্মের সময় এটা ডাকে,
## চক্রাকার বদলও এটাই ব্যবহার করে।
func select_weapon(index: int) -> void:
	if _weapons.is_empty():
		return
	_reloading = false
	_reload_left = 0.0
	_current_index = clampi(index, 0, _weapons.size() - 1)
	_magazine = current_weapon().magazine_size
	_cooldown = 0.25
	weapon_changed.emit(current_weapon().display_name)
	ammo_changed.emit(_magazine, current_weapon().magazine_size)
	_update_weapon_view()


## পরের অস্ত্রে যাওয়া (চক্রাকারে)। রিলোড চললে তা বাতিল হয়।
func cycle_weapon() -> void:
	if _weapons.size() < 2:
		return
	select_weapon((_current_index + 1) % _weapons.size())


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)

	if _reloading:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_reloading = false
			_magazine = current_weapon().magazine_size
			ammo_changed.emit(_magazine, current_weapon().magazine_size)
			reload_finished.emit()
		return

	# স্বয়ংক্রিয় অস্ত্র বোতাম চেপে ধরলেই চলতে থাকে।
	if _trigger_held and not _weapons.is_empty() and current_weapon().automatic:
		_try_fire()


func _try_fire() -> void:
	if _reloading or _cooldown > 0.0 or _camera == null:
		return
	if _magazine <= 0:
		_cooldown = 0.3
		empty_clicked.emit()
		_play(empty_sound)
		start_reload()
		return

	var weapon := current_weapon()
	_magazine -= 1
	_cooldown = weapon.shot_interval()
	ammo_changed.emit(_magazine, weapon.magazine_size)
	fired.emit()
	_play(shot_sound)

	if _owner_player != null and _owner_player.has_method("add_recoil"):
		_owner_player.add_recoil(weapon.recoil_degrees)

	var tracer_end := Vector3.ZERO
	var any_hit := false
	for i in weapon.pellets:
		var result := _shoot_one_pellet(weapon)
		if not result.is_empty():
			any_hit = true
			tracer_end = result.get("position", Vector3.ZERO)
	if not any_hit:
		var dir := _pellet_direction(weapon)
		tracer_end = _camera.global_position + dir * weapon.range_meters

	_spawn_tracer(tracer_end)

	if _magazine == 0:
		start_reload()


## একটা গুলি/ছিটার রে-কাস্ট। আঘাত পেলে ফলাফলের অভিধান ফেরত দেয়।
func _shoot_one_pellet(weapon: WeaponData) -> Dictionary:
	var origin := _camera.global_position
	var direction := _pellet_direction(weapon)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * weapon.range_meters)
	query.collision_mask = HIT_MASK
	if _owner_player is CollisionObject3D:
		query.exclude = [_owner_player.get_rid()]

	var space := get_world_3d().direct_space_state
	var result := space.intersect_ray(query)
	if result.is_empty():
		return result

	var hit_position: Vector3 = result["position"]
	_spawn_impact(hit_position)

	var collider: Object = result["collider"]
	var health := _find_health(collider)
	if health != null:
		# একই দলের সদস্যের গায়ে গুলি লাগলে ক্ষতি হয় না — ঝলকটা
		# দেখা যায়, কিন্তু আঘাতের চিহ্ন বা স্কোর কিছুই হয় না।
		if _is_friendly(collider):
			return result
		var distance := origin.distance_to(hit_position)
		var damage := weapon.damage_at(distance)
		if LanManager.is_lan():
			# ল্যানে: নিজের কপিতে এখনই ক্ষতি বসে (গুলি লাগার চিহ্ন/
			# স্কোরের হিসাব সাথে সাথে ঠিক থাকে), আর বাকি ফোনগুলোকে
			# একই ক্ষতি RPC-তে পাঠানো হয় — ওরা নিজেদের কপিতে বসায়।
			health.take_damage(damage, _owner_player)
			health.rpc("apply_damage", damage, _owner_player.get_path())
		else:
			health.take_damage(damage, _owner_player)
		var killed := not health.is_alive()
		hit_dealt.emit(killed)
		_play(hit_sound)
	return result


## ক্যামেরার সামনের দিক থেকে ছড়িয়ে-পড়া মেশানো দিক।
func _pellet_direction(weapon: WeaponData) -> Vector3:
	if weapon.spread_degrees <= 0.0:
		return -_camera.global_transform.basis.z
	var spread_rad := deg_to_rad(weapon.spread_degrees)
	var offset := Vector3(
		randf_range(-spread_rad, spread_rad),
		randf_range(-spread_rad, spread_rad),
		0.0
	)
	# ক্যামেরার নিজের অক্ষে ছোট ঘূর্ণন = শঙ্কুর ভেতরে এলোমেলো দিক।
	var basis := _camera.global_transform.basis
	var dir := (basis * Vector3(offset.x, offset.y, -1.0)).normalized()
	return dir


## আঘাত পাওয়া বস্তুটি গুলি চালানো যোদ্ধার নিজের দলের কিনা। দল না
## থাকলে (যেমন প্র্যাকটিসের টার্গেট) কখনোই বন্ধু নয় — গুলি লাগে।
func _is_friendly(collider: Object) -> bool:
	if _owner_player == null:
		return false
	var my_team := _team_id_of(_owner_player)
	if my_team < 0:
		return false
	var victim_team := _team_id_of(collider)
	return victim_team >= 0 and victim_team == my_team


## নোডটি (অথবা তার বাবা-মায়ের দিকে উঠে) কোন দলের — Team নোড
## না পেলে -1। গুলির আঘাত পাওয়া CollisionShape থেকে যোদ্ধার
## মূল নোড পর্যন্ত উঠে দল বের করা যায়।
func _team_id_of(node: Object) -> int:
	var current := node as Node
	while current != null:
		var team := current.get_node_or_null("Team") as TeamIdentity
		if team != null:
			return team.team_id
		current = current.get_parent()
	return -1


## আঘাত পাওয়া বস্তুর Health খোঁজা: বস্তুটি নিজে, তার "Health" নামের
## সন্তান, অথবা বাবা-মায়ের দিকে এক ধাপ — এই নিয়মেই প্লেয়ার/বট/টার্গেট
## সবার গায়ে Health বসানো থাকবে।
func _find_health(collider: Object) -> Health:
	if collider is Health:
		return collider
	if collider is Node:
		var node := collider as Node
		if node.has_node("Health"):
			var h := node.get_node("Health")
			if h is Health:
				return h
		var parent := node.get_parent()
		if parent != null and parent.has_node("Health"):
			var ph := parent.get_node("Health")
			if ph is Health:
				return ph
	return null


## আঘাতের জায়গায় ছোট্ট ঝলক — পরে আসল কণা/ধোঁয়ার জায়গা নেবে।
func _spawn_impact(at_position: Vector3) -> void:
	var spark := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.05
	sphere.height = 0.1
	spark.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.75, 0.25)
	spark.material_override = mat
	spark.global_position = at_position
	get_tree().current_scene.add_child(spark)
	get_tree().create_timer(0.12).timeout.connect(spark.queue_free)


## নল থেকে আঘাতের জায়গা পর্যন্ত পাতলা রেখা (এক গুলিতে একটা)।
func _spawn_tracer(to_position: Vector3) -> void:
	if _muzzle == null:
		return
	var from_position := _muzzle.global_position
	var line := MeshInstance3D.new()
	var immediate := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.4, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	immediate.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	immediate.surface_add_vertex(from_position)
	immediate.surface_add_vertex(to_position)
	immediate.surface_end()
	line.mesh = immediate
	get_tree().current_scene.add_child(line)
	get_tree().create_timer(0.05).timeout.connect(line.queue_free)


## হাতে থাকা অস্ত্রের মডেলটাই শুধু দেখানো — বাকিগুলো লুকানো।
## মডেলগুলো WeaponView-র সন্তান, নাম "Gun_" + weapon_id (scenes-এ বসানো)।
func _update_weapon_view() -> void:
	if _weapon_view == null:
		_weapon_view = get_parent().get_node_or_null("WeaponView") as Node3D
	if _weapon_view == null or _weapons.is_empty():
		return
	if not _view_prepared:
		_view_prepared = true
		_prepare_view_models(_weapon_view)
	var current_node := "Gun_" + current_weapon().weapon_id
	for child in _weapon_view.get_children():
		(child as Node3D).visible = child.name == current_node


## বন্দুকের মডেল (Quaternius Ultimate Gun Pack-এর OBJ, CC0) Blender
## থেকে আসা — ওদের MTL রংগুলো linear মান, Godot সরাসরি নিলে প্রায়
## কালো দেখায়। তাই প্রতিটা মডেল-অংশের প্রতিটা সারফেসের রং একবার
## sRGB-তে বদলে ওভাররাইড হিসেবে বসানো হয়।
func _prepare_view_models(view: Node3D) -> void:
	var stack: Array[Node] = []
	for c in view.get_children():
		stack.append(c)
	while not stack.is_empty():
		var node := stack.pop_back() as Node
		for c in node.get_children():
			stack.append(c)
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var m := mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var dm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				dm.albedo_color = dm.albedo_color.linear_to_srgb()
				mi.set_surface_override_material(i, dm)


func _play(player: AudioStreamPlayer3D) -> void:
	# stream বসানো না থাকলে চুপ থাকা — শব্দ ধাপ ৪-এ আসবে।
	if player != null and player.stream != null:
		player.play()
