extends Node
## গ্রাফিক্স মান / Graphics quality — মেইন মেনুর ভাষা বোতামের পাশের
## বোতামে বদলায়: High (আগের মতোই — রেন্ডার স্কেল ১.০, MSAA 2x) আর
## Balanced (রেন্ডার স্কেল ০.৭৫, MSAA বন্ধ — দুর্বল ফোনে ল্যাগ কমে)।
##
## পছন্দটা user://settings.cfg-তে ([graphics] quality) জমা থাকে —
## l10n.gd-র ভাষার মতোই একই ConfigFile প্যাটার্ন। গেম শুরুর সময়
## (এই অটোলোডের _ready) আর বোতাম চাপলেই সাথে সাথে মূল ভিউপোর্টে
## প্রয়োগ হয়; সিন বদলালেও ভিউপোর্ট একই থাকে, তাই ম্যাচেও থাকে।

signal quality_changed

const SETTINGS_PATH := "user://settings.cfg"
const QUALITY_HIGH := "high"
const QUALITY_BALANCED := "balanced"
const DEFAULT_QUALITY := QUALITY_HIGH

var quality := DEFAULT_QUALITY


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := str(cfg.get_value("graphics", "quality", DEFAULT_QUALITY))
		if saved == QUALITY_HIGH or saved == QUALITY_BALANCED:
			quality = saved
	apply()


## বর্তমান মান মূল ভিউপোর্টে প্রয়োগ।
func apply() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if quality == QUALITY_BALANCED:
		vp.scaling_3d_scale = 0.75
		vp.msaa_3d = Viewport.MSAA_DISABLED
	else:
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = Viewport.MSAA_2X


## মান বসানো — জমা রাখা হয়, প্রয়োগ হয়, সিগন্যাল যায়।
func set_quality(q: String) -> void:
	if q != QUALITY_HIGH and q != QUALITY_BALANCED:
		return
	if q == quality:
		return
	quality = q
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # অন্য সেটিং (ভাষা) যেন না মুছে যায়
	cfg.set_value("graphics", "quality", q)
	cfg.save(SETTINGS_PATH)
	apply()
	quality_changed.emit()


## High ↔ Balanced বদলি (মেনুর গ্রাফিক্স বোতাম এটা ডাকে)।
func toggle_quality() -> void:
	set_quality(QUALITY_BALANCED if quality == QUALITY_HIGH else QUALITY_HIGH)


func is_balanced() -> bool:
	return quality == QUALITY_BALANCED
