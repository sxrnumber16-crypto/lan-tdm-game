class_name WeaponDatabase
extends RefCounted
## চারটা অস্ত্রের প্রাথমিক হিসাব (ভারসাম্য) — সব এক জায়গায়।
##
## সংখ্যাগুলো প্রথম সংস্করণের আন্দাজ; আসল খেলায় পরীক্ষা করে ধাপ ৪-এ
## ঠিক করা হবে। পরে চাইলে এই হিসাবগুলো আলাদা .tres ফাইলে সরানো যাবে —
## WeaponData একটা Resource বলেই সেটা সম্ভব।


static func get_all() -> Array[WeaponData]:
	return [_rifle(), _smg(), _shotgun(), _sniper()]


static func _make(
		id: String, display: String, dmg: float, pellets: int, rpm: float,
		mag: int, reload: float, spread: float, range_m: float,
		auto: bool, recoil: float
) -> WeaponData:
	var w := WeaponData.new()
	w.weapon_id = id
	w.display_name = display
	w.damage = dmg
	w.pellets = pellets
	w.fire_rate_rpm = rpm
	w.magazine_size = mag
	w.reload_time = reload
	w.spread_degrees = spread
	w.range_meters = range_m
	w.automatic = auto
	w.recoil_degrees = recoil
	return w


## রাইফেল — সবদিকে মাঝারি: মাঝারি ক্ষতি, মাঝারি গতি, ভালো পাল্লা।
static func _rifle() -> WeaponData:
	return _make("rifle", "রাইফেল", 22.0, 1, 600.0, 30, 2.2, 1.2, 90.0, true, 0.6)


## এসএমজি — খুব দ্রুত গুলি, কিন্তু কম ক্ষতি ও কম পাল্লা; কাছের লড়াইয়ের জন্য।
static func _smg() -> WeaponData:
	return _make("smg", "এসএমজি", 13.0, 1, 900.0, 32, 1.8, 2.6, 45.0, true, 0.35)


## শটগান — একবারে ৮টা ছিটা, কাছে ভয়ানক; ধীর ও পাল্লা খুব কম।
## অটোমেটিক নয় — প্রতি চাপে একবার।
static func _shotgun() -> WeaponData:
	return _make("shotgun", "শটগান", 11.0, 8, 70.0, 6, 2.8, 5.0, 22.0, false, 2.4)


## স্নাইপার — এক গুলিতে প্রায় মৃত্যু (১০০ প্রাণের মধ্যে ৯৫), কিন্তু খুব ধীর,
## ম্যাগাজিন ছোট, পাল্লা সবচেয়ে বেশি। অটোমেটিক নয়।
static func _sniper() -> WeaponData:
	return _make("sniper", "স্নাইপার", 95.0, 1, 45.0, 5, 3.2, 0.15, 220.0, false, 3.2)
