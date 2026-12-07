extends CanvasLayer
## খেলার পর্দার লেখা (HUD) — scenes/hud.tscn।
##
## যা দেখায়: ওপরে বামে প্রাণ, নিচে ডানে অস্ত্রের নাম ও গুলির হিসাব,
## মাঝখানে লক্ষ্যের চিহ্ন (+) ও আঘাত লাগলে X চিহ্ন, রিলোডের সময় লেখা।
## টিডিএম মোডে আরও দেখায়: ওপরে মাঝে দুই দলের স্কোর ও ম্যাচের সময়,
## ডানে ওপরে শেষ কিলের লাইন, আর ম্যাচ শেষে জয়ীর নামসহ আবার খেলার/
## মেনুতে ফেরার বোতাম (tdm_rules_path দিয়ে TdmRules-এর সাথে যুক্ত হয়;
## প্র্যাকটিসে ওই পথ খালি থাকে, তাই স্কোর/টাইমার লুকানো থাকে)।
##
## ব্যবহার: ম্যাপের সিনে instance করে player_path-তে প্লেয়ারের পথ
## দেখিয়ে দিতে হবে (টাচ কন্ট্রোলের মতোই)। প্লেয়ারের WeaponManager ও
## Health-এর সিগন্যাল শুনে লেখা নিজে নিজে হালনাগাদ হয়।

@export var player_path: NodePath
@export var tdm_rules_path: NodePath

var _hitmarker_timer := 0.0
var _killfeed_timer := 0.0
## ভাষা বদলালে লেখা আবার বসাতে শেষ মানগুলো মনে রাখা হয়।
var _last_health_current := 100.0
var _last_health_max := 100.0
var _last_score_a := 0
var _last_score_b := 0
var _last_winner := -1
var _match_over := false
## অস্ত্রের নাম ভাষা অনুযায়ী দেখাতে শেষ অস্ত্রের আইডি ও (ফলব্যাক) নাম।
var _last_weapon_id := ""
var _last_weapon_name := ""
## এখন কোন খেলোয়াড়ের প্রাণ/অস্ত্র দেখানো হচ্ছে (ল্যানে বাঁধা বদলায়)।
var _bound_player: Node = null

@onready var health_label: Label = $HealthLabel
@onready var weapon_label: Label = $WeaponLabel
@onready var ammo_label: Label = $AmmoLabel
@onready var reload_label: Label = $ReloadLabel
@onready var hitmarker_label: Label = $HitmarkerLabel
@onready var score_label: Label = $ScoreLabel
@onready var timer_label: Label = $TimerLabel
@onready var killfeed_label: Label = $KillFeedLabel
@onready var end_panel: CenterContainer = $EndPanel
@onready var result_label: Label = $EndPanel/VBox/ResultLabel
@onready var play_again_button: Button = $EndPanel/VBox/PlayAgainButton
@onready var menu_button: Button = $EndPanel/VBox/MenuButton


func _ready() -> void:
	hitmarker_label.visible = false
	reload_label.visible = false
	L10n.language_changed.connect(_apply_texts)
	_apply_texts()

	var player := get_node_or_null(player_path)
	if player == null:
		push_error("HUD: player_path-তে প্লেয়ার পাওয়া যায়নি (%s)" % player_path)
	else:
		bind_player(player)

	end_panel.visible = false
	killfeed_label.visible = false
	play_again_button.pressed.connect(_on_play_again_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

	# টিডিএমের নিয়ম থাকলে স্কোর/টাইমার দেখানো হয়; প্র্যাকটিসে
	# tdm_rules_path খালি থাকে, তাই ওগুলো লুকানোই থাকে।
	var rules = get_node_or_null(tdm_rules_path)
	if rules == null:
		score_label.visible = false
		timer_label.visible = false
		return
	score_label.visible = true
	timer_label.visible = true
	rules.score_changed.connect(_on_score_changed)
	rules.time_changed.connect(_on_time_changed)
	rules.kill_scored.connect(_on_kill_scored)
	rules.match_ended.connect(_on_match_ended)
	_on_score_changed(rules.score_a, rules.score_b)
	_on_time_changed(rules.time_left)


## ল্যানে নিজের খেলোয়াড় পরে জন্মায় — তখন TdmRules এই ফাংশনে বাঁধে।
## আগের খেলোয়াড়ের সিগন্যাল খুলে নতুনটার সাথে জোড়া হয়।
func bind_player(player: Node) -> void:
	if player == null or player == _bound_player:
		return
	_unbind_player()
	_bound_player = player
	var health := player.get_node_or_null("Health") as Health
	if health != null:
		health.health_changed.connect(_on_health_changed)
		_on_health_changed(health.current_health, health.max_health)
	var weapons := player.get_node_or_null("Head/Camera3D/WeaponManager") as WeaponManager
	if weapons != null:
		weapons.weapon_changed.connect(_on_weapon_changed)
		weapons.ammo_changed.connect(_on_ammo_changed)
		weapons.reload_started.connect(_on_reload_started)
		weapons.reload_finished.connect(_on_reload_finished)
		weapons.hit_dealt.connect(_on_hit_dealt)
		# সিগন্যাল বসার আগেই WeaponManager তৈরি হয়ে থাকতে পারে, তাই
		# বর্তমান মান দিয়ে একবার মিলিয়ে নেওয়া।
		_on_weapon_changed(weapons.get_weapon_name())
		_on_ammo_changed(weapons.get_magazine(), weapons.get_magazine_size())
		reload_label.visible = weapons.is_reloading()


func _unbind_player() -> void:
	if _bound_player == null or not is_instance_valid(_bound_player):
		_bound_player = null
		return
	var health := _bound_player.get_node_or_null("Health") as Health
	if health != null and health.health_changed.is_connected(_on_health_changed):
		health.health_changed.disconnect(_on_health_changed)
	var weapons := _bound_player.get_node_or_null("Head/Camera3D/WeaponManager") as WeaponManager
	if weapons != null:
		if weapons.weapon_changed.is_connected(_on_weapon_changed):
			weapons.weapon_changed.disconnect(_on_weapon_changed)
		if weapons.ammo_changed.is_connected(_on_ammo_changed):
			weapons.ammo_changed.disconnect(_on_ammo_changed)
		if weapons.reload_started.is_connected(_on_reload_started):
			weapons.reload_started.disconnect(_on_reload_started)
		if weapons.reload_finished.is_connected(_on_reload_finished):
			weapons.reload_finished.disconnect(_on_reload_finished)
		if weapons.hit_dealt.is_connected(_on_hit_dealt):
			weapons.hit_dealt.disconnect(_on_hit_dealt)
	_bound_player = null


func _process(delta: float) -> void:
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0:
			hitmarker_label.visible = false
	if _killfeed_timer > 0.0:
		_killfeed_timer -= delta
		if _killfeed_timer <= 0.0:
			killfeed_label.visible = false


## সব লেখা বর্তমান ভাষায় বসানো (scripts/l10n.gd) — শুরুতে একবার,
## আর ভাষা বদলালেই আবার। যেসব লেখায় চলমান মান থাকে (প্রাণ/স্কোর/
## ফল), সেগুলো শেষ মান দিয়ে আবার আঁকা হয়।
func _apply_texts() -> void:
	reload_label.text = L10n.t("reloading")
	play_again_button.text = L10n.t("play_again")
	menu_button.text = L10n.t("back_to_menu")
	_render_health()
	_render_score()
	_render_result()
	_render_weapon()


func _render_health() -> void:
	health_label.text = L10n.t("health") % int(round(_last_health_current))


func _render_score() -> void:
	score_label.text = L10n.t("score") % [_last_score_a, _last_score_b]


func _render_result() -> void:
	if not _match_over:
		result_label.text = L10n.t("match_over")
	elif _last_winner == 0:
		result_label.text = L10n.t("result_blue_wins")
	elif _last_winner == 1:
		result_label.text = L10n.t("result_red_wins")
	else:
		result_label.text = L10n.t("result_draw")


func _on_health_changed(current: float, maximum: float) -> void:
	_last_health_current = current
	_last_health_max = maximum
	_render_health()
	if current <= maximum * 0.3:
		health_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
	else:
		health_label.remove_theme_color_override("font_color")


func _on_weapon_changed(display_name: String) -> void:
	_last_weapon_name = display_name
	_refresh_weapon_id()
	_render_weapon()


## বাঁধা খেলোয়াড়ের WeaponManager থেকে বর্তমান অস্ত্রের আইডি নেওয়া —
## নামটা ভাষা অনুযায়ী L10n থেকে দেখানোর জন্য আইডিই আসল চাবি।
func _refresh_weapon_id() -> void:
	if _bound_player == null or not is_instance_valid(_bound_player):
		return
	var weapons := _bound_player.get_node_or_null("Head/Camera3D/WeaponManager") as WeaponManager
	if weapons != null and weapons.current_weapon() != null:
		_last_weapon_id = weapons.current_weapon().weapon_id


func _render_weapon() -> void:
	if _last_weapon_id != "":
		weapon_label.text = L10n.t("weapon_" + _last_weapon_id)
	else:
		weapon_label.text = _last_weapon_name


func _on_ammo_changed(magazine: int, _magazine_size: int) -> void:
	# সংরক্ষিত গুলি আপাতত অসীম (∞) — পরে দল/মোডের নিয়মে বদলাতে পারে।
	ammo_label.text = "%d / ∞" % magazine
	if magazine == 0:
		ammo_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
	else:
		ammo_label.remove_theme_color_override("font_color")


func _on_reload_started() -> void:
	reload_label.visible = true


func _on_reload_finished() -> void:
	reload_label.visible = false


func _on_hit_dealt(killed: bool) -> void:
	hitmarker_label.visible = true
	_hitmarker_timer = 0.15
	if killed:
		hitmarker_label.add_theme_color_override("font_color", Color(0.95, 0.25, 0.2))
	else:
		hitmarker_label.remove_theme_color_override("font_color")


func _on_score_changed(score_a: int, score_b: int) -> void:
	_last_score_a = score_a
	_last_score_b = score_b
	_render_score()


func _on_time_changed(time_left: float) -> void:
	var total := int(ceil(time_left))
	timer_label.text = "%02d:%02d" % [total / 60, total % 60]


func _on_kill_scored(killer_name: String, victim_name: String, _killer_team: int) -> void:
	killfeed_label.text = "%s  →  %s" % [killer_name, victim_name]
	killfeed_label.visible = true
	_killfeed_timer = 3.0


func _on_match_ended(winner_team: int) -> void:
	_match_over = true
	_last_winner = winner_team
	_render_result()
	end_panel.visible = true


func _on_play_again_pressed() -> void:
	# ল্যানে একই ম্যাচ আবার লোড করলে হোস্ট/ক্লায়েন্টের অবস্থা মিলবে না —
	# তাই সেখান থেকে মেনুতে ফেরা হয় (সংযোগ ছাড়া হয় মেনুর _ready-তে)।
	if LanManager.is_lan():
		LanManager.leave()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
