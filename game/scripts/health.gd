class_name Health
extends Node
## প্রাণের (হেলথ) হিসাব — প্লেয়ার, বট ও প্র্যাকটিস টার্গেট সবার জন্য একই স্ক্রিপ্ট।
##
## ব্যবহার: যাকে গুলি করে মারা যাবে তার সিনে এই স্ক্রিপ্টের একটা নোড
## "Health" নামে বসাতে হবে (প্লেয়ার ও টার্গেটে বসানো আছে)।
## অস্ত্রের রে-কাস্ট আঘাত পেলে এই নোডের take_damage() ডাকে;
## বাকি প্রতিক্রিয়া (পড়ে যাওয়া, মৃত্যু, আবার ওঠা) সিগন্যাল শুনে হয়।

signal health_changed(current: float, maximum: float)
signal damaged(amount: float, current: float)
signal died
signal revived

@export var max_health := 100.0

var current_health := 100.0
## শেষবার কে ক্ষতি দিয়েছে — টিডিএমের স্কোরের জন্য (মারলে তার দল পয়েন্ট পায়)।
var last_damage_source: Node = null


func _ready() -> void:
	current_health = max_health


func is_alive() -> bool:
	return current_health > 0.0


## আঘাত দেওয়া। amount = কত ক্ষতি, source = কে মারল (পরে স্কোরের জন্য লাগতে পারে)।
func take_damage(amount: float, source: Node = null) -> void:
	if not is_alive() or amount <= 0.0:
		return
	last_damage_source = source
	current_health = maxf(current_health - amount, 0.0)
	damaged.emit(amount, current_health)
	health_changed.emit(current_health, max_health)
	if current_health <= 0.0:
		died.emit()


func heal(amount: float) -> void:
	if not is_alive() or amount <= 0.0:
		return
	current_health = minf(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)


## ল্যানে দূর থেকে আসা ক্ষতি — গুলি চালানো ফোন take_damage() সরাসরি
## ডাকতে পারে না (সেটা শুধু নিজের কপিতে লাগত), তাই গুলি চালানো
## ফোন এই RPC পাঠায়; প্রতিটা ফোন নিজের কপিতে একই ক্ষতি বসায়।
## shooter_path = গুলি চালানো যোদ্ধার নোডের পথ (সব ফোনে একই নামে
## জন্মায় বলে পথ মিলে যায়) — স্কোরের জন্য last_damage_source লাগে।
## অফলাইনে এই ফাংশন কখনো ডাকা হয় না — সেখানে take_damage() সরাসরি চলে।
@rpc("any_peer", "call_remote", "reliable")
func apply_damage(amount: float, shooter_path: String) -> void:
	var shooter: Node = null
	if shooter_path != "":
		shooter = get_tree().root.get_node_or_null(shooter_path)
	take_damage(amount, shooter)


## পুরো প্রাণ ফিরিয়ে দেওয়া — টার্গেট আবার ওঠা ও প্লেয়ারের রিস্পনের জন্য।
func reset_health() -> void:
	var was_dead := not is_alive()
	current_health = max_health
	last_damage_source = null
	health_changed.emit(current_health, max_health)
	if was_dead:
		revived.emit()
