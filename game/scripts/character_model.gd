extends Node3D
## যোদ্ধার চরিত্র-মডেলের মোড়ক — প্লেয়ার/বটের "Body"-র নিচে বসে
## (scenes/player.tscn, scenes/bot.tscn)। মডেল: Kenney Blocky Characters
## (CC0) — আলাদা torso/head/arm/leg অংশ, নিজস্ব AnimationPlayer সহ।
##
## দায়িত্ব (শুধু দেখানোর দিক; গেমপ্লে/কলিশন/প্রাণে কোনো ভূমিকা নেই):
## - দলের রং: torso-র ওপর দলের রঙের জার্সি (tdm_rules ডাকে)।
## - নড়াচড়ার অ্যানিমেশন: যোদ্ধার আসল গতি (অবস্থান বদলের হার থেকে
##   মাপা — তাই নিজের প্লেয়ার, বট, ল্যানের দূরের প্লেয়ার সবার বেলায়ই
##   কাজ করে) অনুযায়ী idle / walk / sprint বাজানো।

var _anim: AnimationPlayer
var _torso: MeshInstance3D
var _team_materials: Dictionary = {}
var _last_global_pos := Vector3.ZERO
var _speed := 0.0
var _current_anim := ""


func _ready() -> void:
	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_torso = find_child("torso", true, false) as MeshInstance3D
	_last_global_pos = global_position
	_play("idle")


## দলের রঙের জার্সি — torso-র টেক্সচারের বদলে সমতল দলের রং, যাতে
## দূর থেকেই বোঝা যায় কে কোন দলের। রং অনুযায়ী ম্যাটেরিয়াল জমা থাকে।
func set_team_color(color: Color) -> void:
	if _torso == null:
		return
	if not _team_materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		_team_materials[color] = mat
	_torso.material_override = _team_materials[color]


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	if delta > 0.0:
		var now := global_position
		var flat := Vector2(now.x - _last_global_pos.x, now.z - _last_global_pos.z)
		var raw_speed := flat.length() / delta
		_last_global_pos = now
		if raw_speed > 14.0:
			# রিস্পন/টেলিপোর্ট — গতি হিসেবে ধরা যাবে না।
			_speed = 0.0
		else:
			_speed = lerpf(_speed, raw_speed, clampf(delta * 10.0, 0.0, 1.0))
	if _anim == null:
		return
	var want := "idle"
	if _speed > 6.2:
		want = "sprint"
	elif _speed > 0.4:
		want = "walk"
	if want != _current_anim:
		_play(want)


func _play(anim_name: String) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	_current_anim = anim_name
	_anim.play(anim_name)
