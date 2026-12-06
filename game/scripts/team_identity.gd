class_name TeamIdentity
extends Node
## কোনো যোদ্ধা কোন দলের — প্লেয়ার ও বট দুজনের সিনেই "Team" নামে বসে।
## টিডিএমের নিয়ম (scripts/tdm_rules.gd) এটা পড়ে স্কোর দেয়, জন্মের
## জায়গা বাছে আর কিল ফিডে নাম দেখায়; দলের রং শরীরের ওপর বসে।

const TEAM_A := 0
const TEAM_B := 1

## 0 = নীল দল (দক্ষিণ), 1 = লাল দল (উত্তর)।
@export var team_id := TEAM_A
## কিল ফিডে দেখানোর নাম — প্লেয়ারের "তুমি", বটের "বট ক১" ধরনের।
@export var display_name := ""


static func team_name(id: int) -> String:
	if id == TEAM_B:
		return L10n.t("team_red")
	return L10n.t("team_blue")


static func team_color(id: int) -> Color:
	if id == TEAM_B:
		return Color(1.0, 0.3, 0.25)
	return Color(0.25, 0.5, 1.0)
