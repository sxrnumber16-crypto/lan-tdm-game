extends Node
## স্ক্রিনশট ড্রাইভার (শুধু ভিজ্যুয়াল যাচাইয়ের জন্য) — practice সিন
## বসিয়ে, চাইলে অস্ত্র বদলে, কয়েক সেকেন্ড অপেক্ষা করে ভিউপোর্টের
## ছবি PNG হিসেবে জমা করে বের হয়ে যায়।
##
## চালানো: godot --path game res://tests/capture.tscn -- <out.png> [weapon_index]
## (ডিসপ্লে দরকার — এই VM-এ xvfb-run দিয়ে চালানো হয়।)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := "/tmp/capture.png"
	var weapon_index := -1
	if args.size() >= 1:
		out_path = args[0]
	if args.size() >= 2:
		weapon_index = int(args[1])

	var practice: Node = load("res://scenes/practice.tscn").instantiate()
	add_child(practice)

	# তৃতীয় আর্গ "bn" দিলে ভাষা বাংলায় বদলে HUD-এর লেখা যাচাই করা যায়।
	if args.size() >= 3 and args[2] == "bn":
		L10n.set_language("bn")
		await get_tree().process_frame
		var wl := practice.get_node_or_null("HUD/WeaponLabel") as Label
		print("CAPTURE weapon_label_bn=", wl.text if wl != null else "<missing>")

	if weapon_index >= 0:
		var wm := practice.get_node_or_null("Player/Head/Camera3D/WeaponManager") as WeaponManager
		if wm != null:
			wm.select_weapon(weapon_index)

	# আলো/ছায়া স্থির হতে আর প্রথম ফ্রেমগুলো পেরোতে সময় দেওয়া।
	await get_tree().create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(out_path)
	print("CAPTURE saved=", out_path, " err=", err, " size=", img.get_size())
	get_tree().quit()
