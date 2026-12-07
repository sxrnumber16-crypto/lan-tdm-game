extends Node3D
## যোদ্ধার চরিত্র-মডেলের মোড়ক — প্লেয়ার/বটের "Body"-র নিচে বসে
## (scenes/player.tscn, scenes/bot.tscn)। মডেল: Quaternius Universal
## Base Characters (CC0) — Godot glTF সংস্করণ; অ্যানিমেশন: Quaternius
## Universal Animation Library (UAL1, CC0) — একই হাড়-কাঠামো বলে
## রি-টার্গেট ছাড়াই সরাসরি বসে।
##
## দায়িত্ব (শুধু দেখানোর দিক; গেমপ্লে/কলিশন/প্রাণে কোনো ভূমিকা নেই):
## - জন্মের সময় আসল মডেল + চুল + হাতে বন্দুক বানিয়ে বসানো। বটেরা
##   নম্বর অনুযায়ী পর্যায়ক্রমে ছেলে/মেয়ে (জোড় নম্বর = ছেলে);
##   প্লেয়ার (নিজের ও ল্যানের দূরের) সবসময় ছেলে।
## - দলের পরিচয়: শরীরের টেক্সচারের গাঢ় পোশাক-অংশ দলের রঙে রাঙানো
##   (নীল/লাল সংস্করণ আগে থেকে বানানো ছবি — tdm_rules set_team_color
##   ডাকে)।
## - নড়াচড়ার অ্যানিমেশন: যোদ্ধার আসল গতি (অবস্থান বদলের হার) অনুযায়ী
##   Idle / Walk / Jog_Fwd / Sprint, বাতাসে থাকলে Jump; গুলি করলে
##   Pistol_Shoot, আঘাত পেলে Hit_Chest, মরলে Death01 (সিগন্যাল শুনে)।

const MALE_SCENE: PackedScene = preload("res://assets/models/characters/Superhero_Male_FullBody.gltf")
const FEMALE_SCENE: PackedScene = preload("res://assets/models/characters/Superhero_Female_FullBody.gltf")
const HAIR_MALE: PackedScene = preload("res://assets/models/characters/Hair_SimpleParted.gltf")
const HAIR_FEMALE: PackedScene = preload("res://assets/models/characters/Hair_Long.gltf")
const UAL_SCENE: PackedScene = preload("res://assets/models/characters/UAL1_Standard.glb")

const TEX_MALE_BLUE: Texture2D = preload("res://assets/models/characters/T_Male_Blue.png")
const TEX_MALE_RED: Texture2D = preload("res://assets/models/characters/T_Male_Red.png")
const TEX_FEMALE_BLUE: Texture2D = preload("res://assets/models/characters/T_Female_Blue.png")
const TEX_FEMALE_RED: Texture2D = preload("res://assets/models/characters/T_Female_Red.png")

## হাতে ধরা বন্দুক — WeaponView-র একই OBJ মডেল (Ultimate Gun Pack, CC0)।
const GUN_MESHES := {
	"rifle": preload("res://assets/models/guns/AssaultRifle2_4.obj"),
	"smg": preload("res://assets/models/guns/SubmachineGun_1.obj"),
	"shotgun": preload("res://assets/models/guns/Shotgun_1.obj"),
	"sniper": preload("res://assets/models/guns/SniperRifle_5.obj"),
}
## OBJ একক এলোমেলো — আসল দৈর্ঘ্যে আনার গুণক (মাপা AABB থেকে):
## রাইফেল 2.957→0.95m, এসএমজি 2.771→0.65m, শটগান 5.215→1.0m,
## স্নাইপার 6.336→1.2m।
const GUN_SCALES := {"rifle": 0.32122, "smg": 0.23452, "shotgun": 0.19176, "sniper": 0.18940}
## প্রতিটা বন্দুকের গ্রিপের অবস্থান (OBJ-র নিজের স্থানাঙ্কে) — হাতের
## তালুতে বসানোর জন্য এই বিন্দুটাকে হাড়ের গোড়ায় আনা হয়।
const GUN_GRIP_POINTS := {
	"rifle": Vector3(0.05, -0.05, 0.0),
	"smg": Vector3(0.35, -0.15, 0.0),
	"shotgun": Vector3(-0.50, -0.05, 0.0),
	"sniper": Vector3(-0.95, -0.10, 0.0),
}
## হাতের হাড়ের সাপেক্ষে বন্দুকের ঘূর্ণন/সরণ (পোজ-ছবি দেখে মেলানো)।
## (Pistol_Aim পোজে hand_r হাড়ের global ভঙ্গির উল্টোটা মেপে বের করা —
## এতে বন্দুকের মুখ চরিত্রের সামনের দিকে আর উপরটা উপরে থাকে।)
const HAND_GUN_ROTATION := Vector3(-1.38431, 2.978874, 0.117591)
const HAND_GUN_OFFSET := Vector3(0.0, 0.0, 0.0)

static var _ual_library: AnimationLibrary = null

var _built := false
var _female := false
var _model: Node3D
var _anim: AnimationPlayer
var _body_mesh: MeshInstance3D
var _body_surface := 0
var _hand_guns: Dictionary = {}
var _weapon_view: Node3D
var _team_color := Color.WHITE
var _team_color_set := false
var _is_view_player := false
var _dead := false
var _action_left := 0.0

var _last_global_pos := Vector3.ZERO
var _speed := 0.0
var _vy := 0.0
var _current_anim := ""


func _ready() -> void:
	_last_global_pos = global_position
	# বটের নম্বর (meta/নাম) add_child-এর পরে বসে — তাই বানানোর কাজটা
	# ফ্রেমের শেষে (deferred) করা হয়, ততক্ষণে সব তথ্য তৈরি।
	call_deferred("_build")


## এই যোদ্ধা মেয়ে কিনা — বটের জন্ম-নম্বরের জোড়/বিজোড় থেকে।
## প্লেয়ারের বেলায় নম্বর নেই → ছেলে।
func _determine_female() -> bool:
	var fighter := get_parent().get_parent()
	if fighter == null:
		return false
	if fighter.has_meta("tdm_spawn_index"):
		return int(fighter.get_meta("tdm_spawn_index")) % 2 == 1
	var nm := fighter.name
	if nm.begins_with("Bot_"):
		var parts := nm.split("_")
		return int(parts[parts.size() - 1]) % 2 == 1
	return false


func _build() -> void:
	if _built:
		return
	_built = true
	_female = _determine_female()
	var fighter := get_parent().get_parent()

	_model = (FEMALE_SCENE if _female else MALE_SCENE).instantiate() as Node3D
	add_child(_model)

	var skeleton := _find_skeleton(_model)
	_body_mesh = _find_body_mesh(_model)

	# অ্যানিমেশন — UAL লাইব্রেরি মডেলের নিজের AnimationPlayer-এ।
	_anim = AnimationPlayer.new()
	_model.add_child(_anim)
	_anim.add_animation_library("", _get_ual_library())

	if skeleton != null:
		_attach_hair(skeleton)
		_attach_hand_guns(skeleton)

	# যার ক্যামেরা দিয়ে আমরা দেখি (নিজের প্লেয়ার) তার হাতে বন্দুক/
	# গুলির পোজ লাগে না — তার জন্য WeaponView-র বন্দুকই আছে; ওগুলো
	# ক্যামেরার ভেতরে ঢুকে দৃশ্য নষ্ট করতে পারে। আর পূর্ণ-মাপের মডেলের
	# মাথা ক্যামেরার ঠিক জায়গায় পড়ে পুরো দৃশ্য ঢেকে দেয়, তাই নিজের
	# মডেলটা নিজের পর্দায় লুকিয়ে রাখা হয় (FPS-এর চলতি নিয়ম) —
	# বাকি সবার পর্দায় সে ঠিকই দেখা যায়।
	if fighter != null:
		var cam := fighter.get_node_or_null("Head/Camera3D") as Camera3D
		_is_view_player = cam != null and cam.current
		if _is_view_player:
			_model.visible = false

	if fighter != null:
		_weapon_view = fighter.get_node_or_null("Head/Camera3D/WeaponView") as Node3D

	# সিগন্যাল: প্রাণ (আঘাত/মৃত্যু) আর অস্ত্র (বদল/গুলি)।
	if fighter != null:
		var health := fighter.get_node_or_null("Health") as Health
		if health != null:
			health.damaged.connect(_on_damaged)
			health.died.connect(_on_died)
			health.revived.connect(_on_revived)
		var wm := fighter.get_node_or_null("Head/Camera3D/WeaponManager") as WeaponManager
		if wm != null:
			wm.weapon_changed.connect(_on_weapon_changed)
			wm.fired.connect(_on_fired)
			_sync_hand_gun(wm)

	if _team_color_set:
		_apply_team_texture()
	_play("Idle")


static func _get_ual_library() -> AnimationLibrary:
	if _ual_library != null:
		return _ual_library
	var inst := UAL_SCENE.instantiate()
	var ap := _find_anim_player(inst)
	if ap != null and not ap.get_animation_library_list().is_empty():
		_ual_library = ap.get_animation_library(ap.get_animation_library_list()[0])
	inst.free()
	return _ual_library


static func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var p := _find_anim_player(c)
		if p != null:
			return p
	return null


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null


## শরীরের মূল জাল (mesh) — যার গায়ে পোশাকের টেক্সচার বসে। নামে
## "SuperHero" থাকা জালটাই শরীর; না পেলে সবচেয়ে বড়টা।
func _find_body_mesh(n: Node) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var best_area := -1.0
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.name.begins_with("SuperHero"):
			return mi
		var a := mi.get_aabb()
		var area: float = a.size.x * a.size.y
		if area > best_area:
			best_area = area
			best = mi
	return best


## চুল — মাথার হাড়ে (Head) বসানো; হাড়ের rest ভঙ্গির উল্টোটা গুণ করে
## চুলের নিজের জায়গা ঠিক রাখা হয় (প্রিভিউতে যাচাই করা পদ্ধতি)।
func _attach_hair(skeleton: Skeleton3D) -> void:
	var head_idx := skeleton.find_bone("Head")
	if head_idx < 0:
		return
	var attach := BoneAttachment3D.new()
	attach.bone_name = "Head"
	skeleton.add_child(attach)
	var hair := (HAIR_FEMALE if _female else HAIR_MALE).instantiate() as Node3D
	attach.add_child(hair)
	hair.transform = skeleton.get_bone_global_rest(head_idx).affine_inverse()


## হাতে বন্দুক — ডান হাতের হাড়ে চারটা মডেল ঝুলিয়ে রাখা হয়,
## যেটা হাতে আছে শুধু সেটাই দেখা যায়।
func _attach_hand_guns(skeleton: Skeleton3D) -> void:
	if skeleton.find_bone("hand_r") < 0:
		return
	var attach := BoneAttachment3D.new()
	attach.bone_name = "hand_r"
	skeleton.add_child(attach)
	# বন্দুকের মুখ +X থেকে সামনের দিকে (-Z) ঘোরানো ভিত্তি-ঘূর্ণন।
	var base := Basis(Vector3.UP, deg_to_rad(90.0))
	for weapon_id in GUN_MESHES:
		var holder := Node3D.new()
		holder.name = "Gun_" + weapon_id
		holder.position = HAND_GUN_OFFSET
		holder.rotation = HAND_GUN_ROTATION
		attach.add_child(holder)
		var mi := MeshInstance3D.new()
		mi.mesh = GUN_MESHES[weapon_id]
		var sc: float = GUN_SCALES[weapon_id]
		var basis := base * sc
		mi.transform = Transform3D(basis, -(basis * (GUN_GRIP_POINTS[weapon_id] as Vector3)))
		_convert_materials(mi)
		holder.add_child(mi)
		holder.visible = false
		_hand_guns[weapon_id] = holder


## OBJ (Blender) রংগুলো linear — Godot সরাসরি নিলে প্রায় কালো দেখায়।
## প্রতিটা সারফেসের রং sRGB-তে বদলে ওভাররাইড বসানো হয়।
func _convert_materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for i in range(mi.mesh.get_surface_count()):
		var m := mi.mesh.surface_get_material(i)
		if m is StandardMaterial3D:
			var dm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			dm.albedo_color = dm.albedo_color.linear_to_srgb()
			mi.set_surface_override_material(i, dm)


func _sync_hand_gun(wm: WeaponManager) -> void:
	if _is_view_player:
		return
	var current_id := wm.current_weapon().weapon_id
	for weapon_id in _hand_guns:
		(_hand_guns[weapon_id] as Node3D).visible = weapon_id == current_id


func _on_weapon_changed(_display_name: String) -> void:
	var fighter := get_parent().get_parent()
	if fighter == null:
		return
	var wm := fighter.get_node_or_null("Head/Camera3D/WeaponManager") as WeaponManager
	if wm != null:
		_sync_hand_gun(wm)


func _on_fired() -> void:
	if _dead or _is_view_player or _anim == null:
		return
	if _action_left > 0.0:
		return
	_play("Pistol_Shoot", true)
	_action_left = 0.3


func _on_damaged(_amount: float, _current: float) -> void:
	if _dead or _anim == null:
		return
	_play("Hit_Chest", true)
	_action_left = 0.33


func _on_died() -> void:
	_dead = true
	_action_left = 0.0
	_play("Death01", true)


func _on_revived() -> void:
	_dead = false
	_action_left = 0.0
	_current_anim = ""
	_play("Idle")


## দলের রঙের পোশাক — শরীরের টেক্সচারটাই বদলে দেওয়া হয় (নীল হলে
## নীল সংস্করণ, নইলে লাল)। রং অনুযায়ী ছবি জমা থাকে।
func set_team_color(color: Color) -> void:
	_team_color = color
	_team_color_set = true
	if _built:
		_apply_team_texture()


func _apply_team_texture() -> void:
	if _body_mesh == null or _body_mesh.mesh == null:
		return
	var is_blue := _team_color.b > _team_color.r
	var tex: Texture2D
	if _female:
		tex = TEX_FEMALE_BLUE if is_blue else TEX_FEMALE_RED
	else:
		tex = TEX_MALE_BLUE if is_blue else TEX_MALE_RED
	var mat := _body_mesh.get_surface_override_material(_body_surface)
	if mat == null:
		mat = _body_mesh.mesh.surface_get_material(_body_surface)
	if mat == null:
		return
	var dup := mat.duplicate() as StandardMaterial3D
	dup.albedo_texture = tex
	_body_mesh.set_surface_override_material(_body_surface, dup)


func _process(delta: float) -> void:
	if not is_inside_tree() or not _built or _anim == null:
		return
	# অন্যের পর্দায় তার WeaponView (ক্যামেরার সামনের বড় বন্দুক) দেখা
	# যাওয়া উচিত নয় — হাতে ধরা বন্দুকটাই তার অস্ত্র। tdm_rules
	# রিস্পনে ওটা আবার দেখিয়ে দেয়, তাই প্রতি ফ্রেমে লুকিয়ে রাখা হয়।
	# নিজের প্লেয়ারের বেলায় হাত দেওয়া হয় না (ওটাই তার FPS বন্দুক)।
	if not _is_view_player and _weapon_view != null and _weapon_view.visible:
		_weapon_view.visible = false
	if delta > 0.0:
		var now := global_position
		var flat := Vector2(now.x - _last_global_pos.x, now.z - _last_global_pos.z)
		var raw_speed := flat.length() / delta
		var raw_vy := (now.y - _last_global_pos.y) / delta
		_last_global_pos = now
		if raw_speed > 14.0 or absf(raw_vy) > 14.0:
			# রিস্পন/টেলিপোর্ট — গতি হিসেবে ধরা যাবে না।
			_speed = 0.0
			_vy = 0.0
		else:
			_speed = lerpf(_speed, raw_speed, clampf(delta * 10.0, 0.0, 1.0))
			_vy = lerpf(_vy, raw_vy, clampf(delta * 10.0, 0.0, 1.0))
	if _dead:
		return
	if _action_left > 0.0:
		_action_left -= delta
		return
	var want := "Idle"
	if _vy > 1.2 or _vy < -3.0:
		want = "Jump"
	elif _speed > 6.6:
		want = "Sprint"
	elif _speed > 3.2:
		want = "Jog_Fwd"
	elif _speed > 0.4:
		want = "Walk"
	if want != _current_anim:
		_play(want)


func _play(anim_name: String, restart := false) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	if not restart and _current_anim == anim_name:
		return
	_current_anim = anim_name
	_anim.play(anim_name)
