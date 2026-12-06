extends Node
## ল্যান সেশন (অটোলোড) — ধাপ ৩: অফলাইন ল্যান মাল্টিপ্লেয়ার।
##
## একটাই ফোন হোস্ট হয় (ENet সার্ভার, পোর্ট ৭৭৭৭), বাকি ফোনগুলো একই
## WiFi/হটস্পটে সেই ফোনের IP দিয়ে যুক্ত হয়। কোনো ইন্টারনেট লাগে না,
## কোনো বাইরের সার্ভার নেই — দূরের শহরের বন্ধুর সাথে এই সংস্করণে খেলা
## যাবে না (PRD-র সীমা)।
##
## ব্যবহার: মেনু থেকে host_game()/join_game() ডাকা হয়; ম্যাচের সিনে
## TdmRules এই সিঙ্গলটন পড়ে ঠিক করে সে হোস্ট, ক্লায়েন্ট, নাকি
## অফলাইন। মেনুতে ফিরলে leave() ডেকে সংযোগ ছাড়া হয়।
##
## সীমা (সত্যি কথা): প্রথম সংস্করণে ভয়েস চ্যাট নেই; হোস্টের ফোন
## বন্ধ হলে ম্যাচ শেষ (সার্ভার হোস্টেই চলে)।

signal player_connected(peer_id: int)
signal player_disconnected(peer_id: int)
signal connected_to_server
signal connection_failed
signal server_disconnected

enum Mode { OFFLINE, HOST, CLIENT }

## এক রুমে সর্বোচ্চ ৮ জন (৪ বনাম ৪) — হোস্টসহ।
const PORT := 7777
const MAX_PLAYERS := 8

var mode: int = Mode.OFFLINE
## এখন যুক্ত পিয়ারদের আইডি (হোস্টের নিজের আইডিও থাকে: ১)।
var connected_peers: Array[int] = []


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_lan() -> bool:
	return mode != Mode.OFFLINE


func is_host() -> bool:
	return mode == Mode.HOST


## রুম খোলা — এই ফোনই হোস্ট (সার্ভার) হয়। OK পেলে ম্যাচের সিনে যাওয়া যায়।
func host_game() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	connected_peers = [multiplayer.get_unique_id()]
	return OK


## হোস্টের IP দিয়ে রুমে যোগ দেওয়া — সংযোগ হলে connected_to_server
## সিগন্যাল আসে, না হলে connection_failed।
func join_game(address: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	return OK


## সংযোগ ছাড়া — মেনুতে ফেরার সময় ডাকা হয়। অফলাইনে থাকলে কিছু করে না।
func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	mode = Mode.OFFLINE
	connected_peers.clear()


## এই ফোনের ল্যান IP — হোস্ট হলে বন্ধুদের এটাই দিতে হয়।
## হটস্পটে সাধারণত 192.168.43.x, বাড়ির WiFi-তে 192.168.x.x বা 10.x.x.x হয়।
func get_local_ip() -> String:
	var fallback := ""
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10."):
			return ip
		if ip != "127.0.0.1" and not ":" in ip and fallback == "":
			fallback = ip
	if fallback != "":
		return fallback
	return "127.0.0.1"


func _on_peer_connected(peer_id: int) -> void:
	if not connected_peers.has(peer_id):
		connected_peers.append(peer_id)
	player_connected.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	connected_peers.erase(peer_id)
	player_disconnected.emit(peer_id)


func _on_connected_to_server() -> void:
	connected_to_server.emit()


func _on_connection_failed() -> void:
	leave()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	leave()
	server_disconnected.emit()
