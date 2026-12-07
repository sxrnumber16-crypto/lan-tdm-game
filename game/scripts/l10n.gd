extends Node
## ভাষা / Localization — গেমের সব লেখা এই এক জায়গা থেকে আসে।
##
## ডিফল্ট ভাষা English ("en"); মেইন মেনুর ডান-ওপরের বোতামে চাপলে
## বাংলা ("bn") হয়, আবার চাপলে English-এ ফেরে। পছন্দটা
## user://settings.cfg-তে ([ui] language) জমা থাকে, তাই পরের বার
## গেম খুললেও একই ভাষা থাকে।
##
## ব্যবহার: L10n.t("practice") — চাবি না মিললে English-এ ফেরত যায়,
## তাও না মিললে চাবিটাই দেখায় (ভুল ধরতে সুবিধা)।
## ভাষা বদলালে language_changed সিগন্যাল যায়; প্রতিটা পর্দা সেই
## সিগন্যালে নিজের লেখা আবার বসায়।

signal language_changed

const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_LANGUAGE := "en"

var language := DEFAULT_LANGUAGE

const STRINGS := {
	"en": {
		"subtitle": "First-Person Shooter — Offline LAN Team Deathmatch",
		"practice": "Practice",
		"team_deathmatch": "Team Deathmatch",
		"lan_title": "Team Deathmatch — LAN",
		"ip_hint": "Your IP: %s — share this with friends if you host",
		"ip_placeholder": "Host IP, e.g. 192.168.1.5",
		"host_room": "Host Room",
		"join_room": "Join Room",
		"play_offline": "Play Offline (with Bots)",
		"back": "Back",
		"status_host_failed": "Could not create room — try again",
		"status_enter_ip": "Enter the host's IP first",
		"status_join_failed": "Could not join — check the IP and try again",
		"status_joining": "Joining…",
		"status_connection_failed": "Could not join — make sure the host has a room open and the IP is correct",
		"health": "Health: %d",
		"score": "Blue %d — %d Red",
		"reloading": "Reloading…",
		"result_blue_wins": "Blue Team Wins!",
		"result_red_wins": "Red Team Wins!",
		"result_draw": "Draw!",
		"match_over": "Match Over",
		"play_again": "Play Again",
		"back_to_menu": "Back to Menu",
		"fire": "Fire",
		"jump": "Jump",
		"reload": "Reload",
		"switch_weapon": "Switch",
		"team_blue": "Blue Team",
		"team_red": "Red Team",
		"name_you": "You",
		"name_host": "Host",
		"name_player": "Player %d",
		"bot_fallback": "Bot",
		"bot_a": "Bot A%d",
		"bot_b": "Bot B%d",
		"sign_practice_target": "Practice Target",
		"sign_team_a": "Team A",
		"sign_team_b": "Team B",
		"weapon_rifle": "Rifle",
		"weapon_smg": "SMG",
		"weapon_shotgun": "Shotgun",
		"weapon_sniper": "Sniper",
		"graphics": "Graphics",
		"graphics_high": "High",
		"graphics_balanced": "Balanced",
	},
	"bn": {
		"subtitle": "ফার্স্ট-পারসন শুটার — অফলাইন ল্যানে টিম ডেথম্যাচ",
		"practice": "প্র্যাকটিস",
		"team_deathmatch": "টিম ডেথম্যাচ",
		"lan_title": "টিম ডেথম্যাচ — ল্যান",
		"ip_hint": "তোমার IP: %s — হোস্ট হলে বন্ধুদের এটা দাও",
		"ip_placeholder": "হোস্টের IP, যেমন 192.168.1.5",
		"host_room": "রুম খোলো (হোস্ট)",
		"join_room": "রুমে যোগ দাও",
		"play_offline": "অফলাইনে খেলো (বটদের সাথে)",
		"back": "ফিরে যাও",
		"status_host_failed": "রুম খোলা যায়নি — আবার চেষ্টা করো",
		"status_enter_ip": "আগে হোস্টের IP লেখো",
		"status_join_failed": "যোগ দেওয়া যায়নি — IP দেখে আবার চেষ্টা করো",
		"status_joining": "যোগ দিচ্ছি…",
		"status_connection_failed": "যোগ দেওয়া যায়নি — হোস্টের ফোনে রুম খোলা আছে কিনা আর IP ঠিক আছে কিনা দেখো",
		"health": "প্রাণ: %d",
		"score": "নীল %d — %d লাল",
		"reloading": "রিলোড হচ্ছে…",
		"result_blue_wins": "নীল দল জিতেছে!",
		"result_red_wins": "লাল দল জিতেছে!",
		"result_draw": "ড্র!",
		"match_over": "ম্যাচ শেষ",
		"play_again": "আবার খেলুন",
		"back_to_menu": "মেনুতে ফিরুন",
		"fire": "গুলি",
		"jump": "লাফ",
		"reload": "রিলোড",
		"switch_weapon": "অস্ত্র",
		"team_blue": "নীল দল",
		"team_red": "লাল দল",
		"name_you": "তুমি",
		"name_host": "হোস্ট",
		"name_player": "খেলোয়াড় %d",
		"bot_fallback": "বট",
		"bot_a": "বট ক%d",
		"bot_b": "বট ল%d",
		"sign_practice_target": "অনুশীলনের লক্ষ্য",
		"sign_team_a": "দল ক",
		"sign_team_b": "দল খ",
		"weapon_rifle": "রাইফেল",
		"weapon_smg": "এসএমজি",
		"weapon_shotgun": "শটগান",
		"weapon_sniper": "স্নাইপার",
		"graphics": "গ্রাফিক্স",
		"graphics_high": "উচ্চ",
		"graphics_balanced": "সুষম",
	},
}


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := str(cfg.get_value("ui", "language", DEFAULT_LANGUAGE))
		if STRINGS.has(saved):
			language = saved


## চাবি দিয়ে বর্তমান ভাষার লেখা। না মিললে English, তাও না মিললে চাবি।
func t(key: String) -> String:
	var table: Dictionary = STRINGS.get(language, {})
	if table.has(key):
		return str(table[key])
	var fallback: Dictionary = STRINGS[DEFAULT_LANGUAGE]
	if fallback.has(key):
		return str(fallback[key])
	return key


## ভাষা বদলানো — জমা রাখা হয় আর সিগন্যাল যায়।
func set_language(lang: String) -> void:
	if not STRINGS.has(lang) or lang == language:
		return
	language = lang
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # অন্য সেটিং থাকলে যেন না মুছে যায়
	cfg.set_value("ui", "language", lang)
	cfg.save(SETTINGS_PATH)
	language_changed.emit()


## English ↔ বাংলা বদলি (মেনুর ভাষা বোতাম এটা ডাকে)।
func toggle_language() -> void:
	set_language("bn" if language == "en" else "en")


## ভাষা বোতামে যা লেখা থাকবে: English চললে "বাংলা", বাংলা চললে "EN" —
## মানে বোতামটা দেখায় কোন ভাষায় যাওয়া যাবে।
func toggle_button_text() -> String:
	return "বাংলা" if language == "en" else "EN"
