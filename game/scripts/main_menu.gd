extends Control
## প্রধান মেনু — শুধু দুটো মোডের বোতাম (PRD অনুযায়ী আর কোনো মোড নয়)।
## প্র্যাকটিস সরাসরি যায়; টিম ডেথম্যাচে ল্যানের প্যানেল খোলে:
## - অফলাইনে খেলো — আগের মতো, একা বটদের সাথে (৪ বনাম ৪)।
## - রুম খোলো (হোস্ট) — এই ফোনই হোস্ট হয়; বন্ধুরা এই ফোনের IP
##   দিয়ে যুক্ত হবে (একই WiFi/হটস্পট, ইন্টারনেট লাগে না)।
## - রুমে যোগ দাও — হোস্টের IP লিখে তার রুমে ঢোকা।
##
## মেনুতে ফিরলে আগের ল্যান সংযোগ ছাড়া হয় (LanManager.leave) —
## ম্যাচ শেষে "মেনুতে ফিরুন" চাপলে এখানেই আসা হয়।

const PRACTICE_SCENE := "res://scenes/practice.tscn"
const TDM_SCENE := "res://scenes/tdm.tscn"

@onready var menu_box: VBoxContainer = $Center/VBox
@onready var subtitle_label: Label = $Center/VBox/Subtitle
@onready var practice_button: Button = $Center/VBox/PracticeButton
@onready var tdm_button: Button = $Center/VBox/TdmButton
@onready var language_button: Button = $LanguageButton
@onready var graphics_button: Button = $GraphicsButton
@onready var lan_panel: PanelContainer = $LanPanel
@onready var lan_title_label: Label = $LanPanel/VBox/LanTitle
@onready var ip_edit: LineEdit = $LanPanel/VBox/IpEdit
@onready var ip_hint_label: Label = $LanPanel/VBox/IpHintLabel
@onready var host_button: Button = $LanPanel/VBox/HostButton
@onready var join_button: Button = $LanPanel/VBox/JoinButton
@onready var offline_button: Button = $LanPanel/VBox/OfflineButton
@onready var back_button: Button = $LanPanel/VBox/BackButton
@onready var status_label: Label = $LanPanel/VBox/StatusLabel

var _join_pending := false


func _ready() -> void:
	# ম্যাচ থেকে ফিরলে বা নতুন করে খুললে আগের সংযোগ আর থাকে না।
	LanManager.leave()
	practice_button.pressed.connect(_on_practice_pressed)
	tdm_button.pressed.connect(_on_tdm_pressed)
	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)
	offline_button.pressed.connect(_on_offline_pressed)
	back_button.pressed.connect(_on_back_pressed)
	LanManager.connected_to_server.connect(_on_connected_to_server)
	LanManager.connection_failed.connect(_on_connection_failed)
	language_button.pressed.connect(_on_language_pressed)
	graphics_button.pressed.connect(_on_graphics_pressed)
	L10n.language_changed.connect(_apply_texts)
	GraphicsSettings.quality_changed.connect(_apply_texts)
	_apply_texts()
	practice_button.grab_focus()
	_show_menu()


## সব লেখা বর্তমান ভাষায় বসানো (scripts/l10n.gd) — শুরুতে একবার,
## আর ভাষা বদলালেই আবার। শিরোনাম "LAN TDM" দুই ভাষাতেই এক।
func _apply_texts() -> void:
	subtitle_label.text = L10n.t("subtitle")
	practice_button.text = L10n.t("practice")
	tdm_button.text = L10n.t("team_deathmatch")
	language_button.text = L10n.toggle_button_text()
	graphics_button.text = "%s: %s" % [L10n.t("graphics"), L10n.t("graphics_balanced" if GraphicsSettings.is_balanced() else "graphics_high")]
	lan_title_label.text = L10n.t("lan_title")
	ip_edit.placeholder_text = L10n.t("ip_placeholder")
	host_button.text = L10n.t("host_room")
	join_button.text = L10n.t("join_room")
	offline_button.text = L10n.t("play_offline")
	back_button.text = L10n.t("back")
	if lan_panel.visible:
		ip_hint_label.text = L10n.t("ip_hint") % LanManager.get_local_ip()


func _on_language_pressed() -> void:
	L10n.toggle_language()


func _on_graphics_pressed() -> void:
	GraphicsSettings.toggle_quality()


func _show_menu() -> void:
	menu_box.visible = true
	lan_panel.visible = false
	_join_pending = false


func _show_lan_panel() -> void:
	menu_box.visible = false
	lan_panel.visible = true
	ip_hint_label.text = L10n.t("ip_hint") % LanManager.get_local_ip()
	status_label.text = ""
	_join_pending = false
	host_button.grab_focus()


func _on_practice_pressed() -> void:
	_change_scene(PRACTICE_SCENE)


func _on_tdm_pressed() -> void:
	_show_lan_panel()


func _on_back_pressed() -> void:
	_show_menu()


func _on_offline_pressed() -> void:
	LanManager.leave()
	_change_scene(TDM_SCENE)


func _on_host_pressed() -> void:
	var err := LanManager.host_game()
	if err != OK:
		status_label.text = L10n.t("status_host_failed")
		return
	_change_scene(TDM_SCENE)


func _on_join_pressed() -> void:
	var address := ip_edit.text.strip_edges()
	if address == "":
		status_label.text = L10n.t("status_enter_ip")
		return
	var err := LanManager.join_game(address)
	if err != OK:
		status_label.text = L10n.t("status_join_failed")
		return
	_join_pending = true
	status_label.text = L10n.t("status_joining")


func _on_connected_to_server() -> void:
	if not _join_pending:
		return
	_join_pending = false
	_change_scene(TDM_SCENE)


func _on_connection_failed() -> void:
	if not _join_pending:
		return
	_join_pending = false
	status_label.text = L10n.t("status_connection_failed")


func _change_scene(path: String) -> void:
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("সিন বদলাতে সমস্যা হয়েছে (%s): %s" % [path, error_string(err)])
