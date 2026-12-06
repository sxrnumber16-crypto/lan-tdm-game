extends CanvasLayer
## টাচ কন্ট্রোল স্তর — গেমটা শুধু মোবাইলের (অ্যান্ড্রয়েড), তাই সব কন্ট্রোল টাচে।
##
## বিন্যাস (scenes/touch_controls.tscn):
## - বাম নিচে ভার্চুয়াল জয়স্টিক: হাঁটা; পুরোপুরি ঠেললে দৌড় (প্লেয়ার স্ক্রিপ্টে)।
## - ডান দিকের ফাঁকা জায়গায় আঙুল টানলে ক্যামেরা ঘোরে।
## - ডান নিচে বোতাম: গুলি (চেপে ধরা যায়), লাফ, রিলোড, অস্ত্র বদল।
##
## কোন আঙুল জয়স্টিকে আর কোন আঙুল ক্যামেরায়, তা টাচের index ধরে রাখা হয়,
## যাতে দুই হাতে একসাথে চলা ও তাকানো যায়। বোতামের ওপরের টাচ ক্যামেরা
## ঘোরানো হিসেবে ধরা হয় না।
##
## ব্যবহার: এই সিনটা ম্যাপের সিনে instance করে player_path-তে প্লেয়ারের
## পথ দেখিয়ে দিতে হবে (practice.tscn / tdm.tscn-এ করা আছে)।

@export var player_path: NodePath

var _player: PlayerController
var _joystick_touch := -1
var _look_touch := -1

@onready var joystick_base: Control = $JoystickBase
@onready var joystick_knob: Control = $JoystickBase/Knob
@onready var fire_button: Button = $Buttons/FireButton
@onready var jump_button: Button = $Buttons/JumpButton
@onready var reload_button: Button = $Buttons/ReloadButton
@onready var switch_button: Button = $Buttons/SwitchButton

var _knob_home := Vector2.ZERO


func _ready() -> void:
	_knob_home = joystick_knob.position
	_bind_from_path()
	L10n.language_changed.connect(_apply_texts)
	_apply_texts()
	fire_button.button_down.connect(_on_fire_button_down)
	fire_button.button_up.connect(_on_fire_button_up)
	jump_button.pressed.connect(_on_jump_button_pressed)
	reload_button.pressed.connect(_on_reload_button_pressed)
	switch_button.pressed.connect(_on_switch_button_pressed)


## বোতামের লেখা বর্তমান ভাষায় বসানো (scripts/l10n.gd)।
func _apply_texts() -> void:
	fire_button.text = L10n.t("fire")
	jump_button.text = L10n.t("jump")
	reload_button.text = L10n.t("reload")
	switch_button.text = L10n.t("switch_weapon")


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


func _on_fire_button_down() -> void:
	if _player_valid():
		_player.set_shoot_pressed(true)


func _on_fire_button_up() -> void:
	if _player_valid():
		_player.set_shoot_pressed(false)


func _on_jump_button_pressed() -> void:
	if _player_valid():
		_player.request_jump()


func _on_reload_button_pressed() -> void:
	if _player_valid():
		_player.request_reload()


func _on_switch_button_pressed() -> void:
	if _player_valid():
		_player.request_switch_weapon()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_on_touch_started(event)
		else:
			_on_touch_ended(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)


func _on_touch_started(event: InputEventScreenTouch) -> void:
	if _joystick_touch == -1 and joystick_base.get_global_rect().has_point(event.position):
		_joystick_touch = event.index
		_update_joystick(event.position)
	elif _look_touch == -1 and not _is_on_button(event.position):
		_look_touch = event.index


func _on_touch_ended(event: InputEventScreenTouch) -> void:
	if event.index == _joystick_touch:
		_joystick_touch = -1
		joystick_knob.position = _knob_home
		if _player_valid():
			_player.set_move_input(Vector2.ZERO)
	elif event.index == _look_touch:
		_look_touch = -1


func _on_drag(event: InputEventScreenDrag) -> void:
	if event.index == _joystick_touch:
		_update_joystick(event.position)
	elif event.index == _look_touch and _player_valid():
		_player.apply_look(event.relative)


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


func _is_on_button(pos: Vector2) -> bool:
	for button: Button in [fire_button, jump_button, reload_button, switch_button]:
		if button.get_global_rect().has_point(pos):
			return true
	return joystick_base.get_global_rect().has_point(pos)
