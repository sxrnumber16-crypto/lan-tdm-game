extends Node3D
## ম্যাপের ভেতরের সাইনবোর্ড (Label3D) — প্র্যাকটিস রেঞ্জের সাইন আর
## দুই দলের জন্মের জায়গার সাইন UI-এর ভাষা অনুসরণ করে (scripts/l10n.gd)।
## শুধু লেখা বসায়; গেমপ্লে/নেটওয়ার্কে কোনো ভূমিকা নেই।

@onready var _sign_east: Label3D = $PracticeRanges/RangeEast/Sign
@onready var _sign_west: Label3D = $PracticeRanges/RangeWest/Sign
@onready var _sign_a: Label3D = $SpawnPoints/SignA
@onready var _sign_b: Label3D = $SpawnPoints/SignB


func _ready() -> void:
	_apply_texts()
	L10n.language_changed.connect(_apply_texts)


func _apply_texts() -> void:
	_sign_east.text = L10n.t("sign_practice_target")
	_sign_west.text = L10n.t("sign_practice_target")
	_sign_a.text = L10n.t("sign_team_a")
	_sign_b.text = L10n.t("sign_team_b")
