extends Node
## গ্রাফিক্স টগল যাচাই ড্রাইভার — মেইন মেনু বসিয়ে GraphicsSettings-এর
## মান, ভিউপোর্টের স্কেল/MSAA, বোতামের লেখা আর settings.cfg যাচাই করে।
##
## চালানো: godot --path game res://tests/gfx_test.tscn

func _ready() -> void:
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame

	var start_quality := GraphicsSettings.quality
	_report("start", menu)

	# বোতাম চাপার ভান — টগল হ্যান্ডলারই ডাকা হয়।
	menu._on_graphics_pressed()
	_report("after_toggle", menu)

	var cfg := ConfigFile.new()
	var err := cfg.load("user://settings.cfg")
	print("GFXTEST cfg_err=", err,
		" saved_quality=", cfg.get_value("graphics", "quality", "<none>"),
		" saved_language=", cfg.get_value("ui", "language", "<none>"))

	# আগের মানে ফিরিয়ে রেখে যাওয়া (টেস্টের পার্শ্বপ্রতিক্রিয়া না থাকে)।
	GraphicsSettings.set_quality(start_quality)
	_report("restored", menu)
	get_tree().quit()


func _report(tag: String, menu: Node) -> void:
	var vp := get_viewport()
	var btn := menu.get_node_or_null("GraphicsButton") as Button
	print("GFXTEST ", tag,
		" quality=", GraphicsSettings.quality,
		" scale=", vp.scaling_3d_scale,
		" msaa=", vp.msaa_3d,
		" button=", btn.text if btn != null else "<missing>")
