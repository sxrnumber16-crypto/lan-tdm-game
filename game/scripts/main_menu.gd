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
@onready var practice_button: Button = $Center/VBox/PracticeButton
@onready var tdm_button: Button = $Center/VBox/TdmButton
@onready var lan_panel: PanelContainer = $LanPanel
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
	practice_button.grab_focus()
	_show_menu()


func _show_menu() -> void:
	menu_box.visible = true
	lan_panel.visible = false
	_join_pending = false


func _show_lan_panel() -> void:
	menu_box.visible = false
	lan_panel.visible = true
	ip_hint_label.text = "তোমার IP: %s — হোস্ট হলে বন্ধুদের এটা দাও" % LanManager.get_local_ip()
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
		status_label.text = "রুম খোলা যায়নি — আবার চেষ্টা করো"
		return
	_change_scene(TDM_SCENE)


func _on_join_pressed() -> void:
	var address := ip_edit.text.strip_edges()
	if address == "":
		status_label.text = "আগে হোস্টের IP লেখো"
		return
	var err := LanManager.join_game(address)
	if err != OK:
		status_label.text = "যোগ দেওয়া যায়নি — IP দেখে আবার চেষ্টা করো"
		return
	_join_pending = true
	status_label.text = "যোগ দিচ্ছি…"


func _on_connected_to_server() -> void:
	if not _join_pending:
		return
	_join_pending = false
	_change_scene(TDM_SCENE)


func _on_connection_failed() -> void:
	if not _join_pending:
		return
	_join_pending = false
	status_label.text = "যোগ দেওয়া যায়নি — হোস্টের ফোনে রুম খোলা আছে কিনা আর IP ঠিক আছে কিনা দেখো"


func _change_scene(path: String) -> void:
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("সিন বদলাতে সমস্যা হয়েছে (%s): %s" % [path, error_string(err)])
