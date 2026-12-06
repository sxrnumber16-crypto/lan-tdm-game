extends CanvasLayer
## টাচ কন্ট্রোল স্তর — গেমটা শুধু মোবাইলের (অ্যান্ড্রয়েড), তাই সব কন্ট্রোল টাচে।
##
## আসল মাল্টি-টাচ নকশা (v0.2.0): গেমপ্লের বোতামগুলো আর GUI Button নয়।
## emulate_mouse_from_touch চালু থাকলে শুধু প্রথম ছোঁয়া থেকেই মাউস ইভেন্ট
## তৈরি হয়, তাই জয়স্টিকে আঙুল রেখে দ্বিতীয় আঙুলে Fire চাপলে সেই চাপ
## Button পর্যন্ত পৌঁছাতই না — হাঁটা + তাকানো + গুলি একসাথে অসম্ভব ছিল।
## এখন এই স্ক্রিপ্ট নিজে _input-এ প্রতিটা InputEventScreenTouch/Drag-কে
## তার index ধরে আলাদা করে রাখে এবং জোন অনুযায়ী ভাগ করে:
## - জয়স্টিক জোন (বাম নিচের বৃত্ত): হাঁটা; নব আঙুলের পিছু নেয়।
## - Fire জোন (ডান নিচের বড় বৃত্ত): আঙুল জোনের ভেতরে থাকলেই গুলি চলতে
##   থাকে (set_shoot_pressed) — জয়স্টিক/লুকের আঙুল থাকা অবস্থাতেও।
## - Jump / Reload / Switch জোন: ছোঁয়ার মুহূর্তে একবার করে কাজ।
## - বাকি সব ছোঁয়া: ক্যামেরা ঘোরানো (লুক)।
## জোনগুলো শুধু আঁকা প্যানেল (mouse_filter = IGNORE) — GUI কখনো ছোঁয়া
## খেয়ে ফেলে না। মেনু ও ম্যাচ-শেষের বোতামগুলো আগের মতোই GUI Button।
##
## বিন্যাস (scenes/touch_controls.tscn): জয়স্টিক বাম নিচে Ø220,
## Fire ডান নিচে Ø120, Jump তার নিচ-বামে, Switch বামে, Reload ওপরে — Ø84।
##
## ব্যবহার: এই সিনটা ম্যাপের সিনে instance করে player_path-তে প্লেয়ারের
## পথ দেখিয়ে দিতে হবে (practice.tscn / tdm.tscn-এ করা আছে)।

@export var player_path: NodePath

const ZONE_JOYSTICK := "joystick"
const ZONE_FIRE := "fire"
const ZONE_JUMP := "jump"
const ZONE_RELOAD := "reload"
const ZONE_SWITCH := "switch"
const ZONE_LOOK := "look"

var _player: PlayerController

## কোন টাচ (index) কোন জোনে আছে।
var _touch_zone: Dictionary = {}
## Fire জোনের টাচগুলোর মধ্যে কোনটা এখন জোনের ভেতরে আছে।
var _fire_inside: Dictionary = {}
var _joystick_touch := -1

## জোনের প্যানেল ও তাদের স্বাভাবিক/চাপা স্টাইল।
var _zone_panels: Dictionary = {}
var _style_normal: Dictionary = {}
var _style_pressed: Dictionary = {}

@onready var joystick_base: Panel = $JoystickBase
@onready var joystick_knob: Panel = $JoystickBase/Knob
@onready var fire_zone: Panel = $Zones/FireZone
@onready var jump_zone: Panel = $Zones/JumpZone
@onready var reload_zone: Panel = $Zones/ReloadZone
@onready var switch_zone: Panel = $Zones/SwitchZone
@onready var fire_label: Label = $Zones/FireZone/Label
@onready var jump_label: Label = $Zones/JumpZone/Label
@onready var reload_label: Label = $Zones/ReloadZone/Label
@onready var switch_label: Label = $Zones/SwitchZone/Label

var _knob_home := Vector2.ZERO
var _knob_style_normal: StyleBoxFlat
var _knob_style_active: StyleBoxFlat


func _ready() -> void:
	_knob_home = joystick_knob.position
	_zone_panels = {
		ZONE_FIRE: fire_zone,
		ZONE_JUMP: jump_zone,
		ZONE_RELOAD: reload_zone,
		ZONE_SWITCH: switch_zone,
	}
	for zone_name in _zone_panels:
		var panel := _zone_panels[zone_name] as Panel
		panel.pivot_offset = panel.size * 0.5
		var normal := panel.get_theme_stylebox("panel") as StyleBoxFlat
		_style_normal[zone_name] = normal
		if normal != null:
			var pressed := normal.duplicate() as StyleBoxFlat
			pressed.bg_color = Color(0.4, 0.45, 0.52, 0.6)
			pressed.border_color = Color(1, 1, 1, 0.95)
			_style_pressed[zone_name] = pressed
	var knob_style := joystick_knob.get_theme_stylebox("panel") as StyleBoxFlat
	if knob_style != null:
		_knob_style_normal = knob_style
		_knob_style_active = knob_style.duplicate() as StyleBoxFlat
		_knob_style_active.bg_color = Color(1, 1, 1, 0.65)
	_bind_from_path()
	L10n.language_changed.connect(_apply_texts)
	_apply_texts()


## বোতামের লেখা বর্তমান ভাষায় বসানো (scripts/l10n.gd)।
func _apply_texts() -> void:
	fire_label.text = L10n.t("fire")
	jump_label.text = L10n.t("jump")
	reload_label.text = L10n.t("reload")
	switch_label.text = L10n.t("switch_weapon")


func _bind_from_path() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	if _player == null:
		push_error("TouchControls: player_path-তে প্লেয়ার পাওয়া যায়নি (%s)" % player_path)


## ল্যানে নিজের খেলোয়াড় পরে জন্মায় — তখন TdmRules এই ফাংশনে বাঁধে।
## (ম্যাপের সিনের স্থির প্লেয়ার তখন থাকে না।)
func bind_player(player: PlayerController) -> void:
	_player = player


func _player_valid() -> bool:
	return _player != null and is_instance_valid(_player)


func _notification(what: int) -> void:
	# অ্যাপ পেছনে গেলে সব আঙুল "উঠে গেছে" ধরে নেওয়া — গুলি/হাঁটা
	# আটকে থাকা অবস্থায় ফিরে আসা যেন না হয়।
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all_touches()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_on_touch_started(event)
		else:
			_on_touch_ended(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)


## ছোঁয়া শুরু: অবস্থান দেখে জোন ঠিক করা হয়। বোতামের জোনগুলো
## জয়স্টিকের আগে দেখা হয়; কোনো জোনে না পড়লে সেটা লুক টাচ।
func _on_touch_started(event: InputEventScreenTouch) -> void:
	var pos := event.position
	var zone := ZONE_LOOK
	if fire_zone.get_global_rect().has_point(pos):
		zone = ZONE_FIRE
	elif jump_zone.get_global_rect().has_point(pos):
		zone = ZONE_JUMP
	elif reload_zone.get_global_rect().has_point(pos):
		zone = ZONE_RELOAD
	elif switch_zone.get_global_rect().has_point(pos):
		zone = ZONE_SWITCH
	elif _joystick_touch == -1 and joystick_base.get_global_rect().has_point(pos):
		zone = ZONE_JOYSTICK
	_touch_zone[event.index] = zone

	match zone:
		ZONE_JOYSTICK:
			_joystick_touch = event.index
			_update_joystick(pos)
			_set_knob_active(true)
		ZONE_FIRE:
			_fire_inside[event.index] = true
			_set_zone_pressed(ZONE_FIRE, true)
			_refresh_fire_state()
		ZONE_JUMP:
			_set_zone_pressed(ZONE_JUMP, true)
			if _player_valid():
				_player.request_jump()
		ZONE_RELOAD:
			_set_zone_pressed(ZONE_RELOAD, true)
			if _player_valid():
				_player.request_reload()
		ZONE_SWITCH:
			_set_zone_pressed(ZONE_SWITCH, true)
			if _player_valid():
				_player.request_switch_weapon()


func _on_touch_ended(event: InputEventScreenTouch) -> void:
	var zone: String = str(_touch_zone.get(event.index, ""))
	_touch_zone.erase(event.index)
	match zone:
		ZONE_JOYSTICK:
			if event.index == _joystick_touch:
				_joystick_touch = -1
				joystick_knob.position = _knob_home
				_set_knob_active(false)
				if _player_valid():
					_player.set_move_input(Vector2.ZERO)
		ZONE_FIRE:
			_fire_inside.erase(event.index)
			if _fire_inside.is_empty():
				_set_zone_pressed(ZONE_FIRE, false)
			_refresh_fire_state()
		ZONE_JUMP, ZONE_RELOAD, ZONE_SWITCH:
			_set_zone_pressed(zone, false)


func _on_drag(event: InputEventScreenDrag) -> void:
	var zone: String = str(_touch_zone.get(event.index, ""))
	match zone:
		ZONE_JOYSTICK:
			_update_joystick(event.position)
		ZONE_FIRE:
			# আঙুল জোনের বাইরে টেনে নিলে গুলি থামে, ভেতরে আনলে আবার চলে।
			_fire_inside[event.index] = fire_zone.get_global_rect().has_point(event.position)
			_refresh_fire_state()
		ZONE_LOOK:
			if _player_valid():
				_player.apply_look(event.relative)


## Fire-এর কোনো আঙুল জোনের ভেতরে থাকলেই গুলি চাপা অবস্থা।
func _refresh_fire_state() -> void:
	var any_inside := false
	for idx in _fire_inside:
		if bool(_fire_inside[idx]):
			any_inside = true
			break
	if _player_valid():
		_player.set_shoot_pressed(any_inside)


func _release_all_touches() -> void:
	_touch_zone.clear()
	_fire_inside.clear()
	_joystick_touch = -1
	joystick_knob.position = _knob_home
	_set_knob_active(false)
	for zone_name in _zone_panels:
		_set_zone_pressed(zone_name, false)
	if _player_valid():
		_player.set_move_input(Vector2.ZERO)
		_player.set_shoot_pressed(false)


func _update_joystick(touch_position: Vector2) -> void:
	var rect := joystick_base.get_global_rect()
	var center := rect.get_center()
	var radius := rect.size.x * 0.5
	var offset := touch_position - center
	var value := offset / radius
	if value.length() > 1.0:
		value = value.normalized()
		offset = value * radius

	# নবটা আঙুলের দিকে সরে, তবে বেসের ভেতরেই থাকে।
	joystick_knob.position = _knob_home + offset * 0.55
	if _player_valid():
		_player.set_move_input(value)


func _set_zone_pressed(zone_name: String, pressed: bool) -> void:
	var panel := _zone_panels.get(zone_name) as Panel
	if panel == null:
		return
	var style: StyleBox = _style_pressed.get(zone_name) if pressed else _style_normal.get(zone_name)
	if style != null:
		panel.add_theme_stylebox_override("panel", style)
	panel.scale = Vector2(1.07, 1.07) if pressed else Vector2.ONE


func _set_knob_active(active: bool) -> void:
	if _knob_style_normal == null:
		return
	joystick_knob.add_theme_stylebox_override(
		"panel", _knob_style_active if active else _knob_style_normal
	)
