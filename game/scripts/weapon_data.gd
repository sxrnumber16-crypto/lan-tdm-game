class_name WeaponData
extends Resource
## একটা অস্ত্রের সব গুণ — ডেটা হিসেবে আলাদা রাখা, যাতে পরে ভারসাম্য
## বদলাতে কোড ছুঁতে না হয়। চারটা অস্ত্রের হিসাব weapon_database.gd-তে।

## চেনার নাম (কোডে ব্যবহারের জন্য)।
@export var weapon_id := ""
## পর্দায় দেখানোর নাম।
@export var display_name := ""
## প্রতি ছিটায়/গুলিতে ক্ষতি (শটগানে প্রতি ছিটার ক্ষতি)।
@export var damage := 10.0
## একবারের গুলিতে কয়টা ছিটা বের হয় (শটগান ছাড়া সব ১)।
@export var pellets := 1
## প্রতি মিনিটে কত গুলি (গুলোর মাঝের ব্যবধান এ থেকে হিসাব হয়)।
@export var fire_rate_rpm := 600.0
## ম্যাগাজিনে কত গুলি ধরে।
@export var magazine_size := 30
## রিলোডে কত সেকেন্ড লাগে।
@export var reload_time := 2.0
## গুলি কত ডিগ্রি পর্যন্ত ছড়িয়ে যেতে পারে (শঙ্কুর অর্ধ-কোণ)।
@export var spread_degrees := 1.0
## সর্বোচ্চ পাল্লা (মিটার)। অর্ধেক পাল্লার পর থেকে ক্ষতি ধীরে ধীরে কমে।
@export var range_meters := 80.0
## true = বোতাম চেপে ধরলে একটানা গুলি; false = প্রতি চাপে একবার।
@export var automatic := true
## গুলি করলে ক্যামেরা কত ডিগ্রি ওপরে ঝাঁকি খাবে।
@export var recoil_degrees := 0.5


## দুই গুলির মাঝের সময় (সেকেন্ড)।
func shot_interval() -> float:
	return 60.0 / maxf(fire_rate_rpm, 1.0)


## দূরত্ব অনুযায়ী আসল ক্ষতি: অর্ধেক পাল্লা পর্যন্ত পুরো ক্ষতি,
## তারপর শেষ সীমায় ৪০%-এ নেমে আসে।
func damage_at(distance: float) -> float:
	var full_until := range_meters * 0.5
	if distance <= full_until:
		return damage
	var t := clampf((distance - full_until) / full_until, 0.0, 1.0)
	return damage * lerpf(1.0, 0.4, t)
