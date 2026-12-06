class_name PracticeTarget
extends StaticBody3D
## প্র্যাকটিসের একটা লক্ষ্য (টার্গেট) — scenes/practice_target.tscn।
##
## গায়ে Health আছে (৩০ প্রাণ)। গুলি লাগলে:
## - বোর্ড লাল ঝলক দেয় ও টার্গেটটা অল্প কাঁপে (আঘাতের প্রতিক্রিয়া),
## - প্রাণ শেষ হলে টার্গেটটা পেছনে পড়ে যায় ও কলিশন বন্ধ হয়,
## - ২ সেকেন্ড পর আবার উঠে দাঁড়ায়, পুরো প্রাণ নিয়ে।
##
## পড়া/ওঠার অ্যানিমেশন Pivot নোড ঘুরিয়ে হয় — কলিশন আকারগুলো
## মূল বডির সরাসরি সন্তান, তাই সেগুলো আলাদা করে বন্ধ/চালু করা হয়।

@export var rise_delay := 2.0
@export var fall_angle_degrees := 78.0

var _down := false
var _board_material: Material

@onready var health: Health = $Health
@onready var pivot: Node3D = $Pivot
@onready var board: MeshInstance3D = $Pivot/BoardMesh
@onready var post_shape: CollisionShape3D = $PostShape
@onready var board_shape: CollisionShape3D = $BoardShape


func _ready() -> void:
	# ফিজিক্স স্তর: 3 = Target (project.godot-এর layer_names দেখো)।
	collision_layer = 4
	collision_mask = 0
	add_to_group("damageable")

	# বোর্ডের ম্যাটেরিয়ালের নিজের অনুলিপি — ঝলক দিলে অন্য টার্গেটে যেন না লাগে।
	if board != null:
		var original := board.get_surface_override_material(0)
		if original != null:
			_board_material = original.duplicate()
			board.set_surface_override_material(0, _board_material)

	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)


func _on_damaged(_amount: float, _current: float) -> void:
	if _down:
		return
	_flash_board()
	_wobble()


## বোর্ডটা সংক্ষেপে গাঢ় লাল হয়ে আবার আগের রঙে ফেরে।
func _flash_board() -> void:
	if _board_material is StandardMaterial3D:
		var mat := _board_material as StandardMaterial3D
		var original_color := mat.albedo_color
		mat.albedo_color = Color(0.95, 0.25, 0.2)
		var tween := create_tween()
		tween.tween_property(mat, "albedo_color", original_color, 0.25)


## ছোট্ট কাঁপন — পড়ে যাওয়ার আগের প্রতিক্রিয়া।
func _wobble() -> void:
	var tween := create_tween()
	tween.tween_property(pivot, "rotation:z", deg_to_rad(4.0), 0.05)
	tween.tween_property(pivot, "rotation:z", deg_to_rad(-3.0), 0.07)
	tween.tween_property(pivot, "rotation:z", 0.0, 0.06)


func _on_died() -> void:
	_down = true
	post_shape.set_deferred("disabled", true)
	board_shape.set_deferred("disabled", true)
	# সামনে থেকে গুলি আসে (-X মুখ), তাই টার্গেট পেছনে (+X-এর দিকে) পড়ে:
	# স্থানীয় Z অক্ষে ঋণাত্মক ঘূর্ণনেই বোর্ডের মাথা +X-এর দিকে যায়।
	var tween := create_tween()
	tween.tween_property(pivot, "rotation:z", deg_to_rad(-fall_angle_degrees), 0.35)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	get_tree().create_timer(rise_delay).timeout.connect(_rise)


func _rise() -> void:
	if not _down:
		return
	var tween := create_tween()
	tween.tween_property(pivot, "rotation:z", 0.0, 0.4)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_finish_rise)


func _finish_rise() -> void:
	_down = false
	health.reset_health()
	post_shape.disabled = false
	board_shape.disabled = false
