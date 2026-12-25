# QB1: the bench by hand (tests/floor_pay.gd): one line for each floor, crew and way.
#   godot --headless --path godot --script res://tests/run_floor_pay.gd -- [floors=annex,ward] [crews=1,2,4,8] [ways=careful]
#       [seeds=8] [limit=900] [set=ward.quota:80,record.rate:100]
#       [fair=0] (the floors' pay as it was before PAY2) [envelope=1] (the floor's puzzle solved after four minutes) [each=1]
#       [from=0] (the first play) [annex2=0] (only the first Annex layout)
extends SceneTree

const FP = preload("res://tests/floor_pay.gd")

func _initialize() -> void:
	var a := {"floors": ",".join(FP.FLOORS), "crews": "1,2,4,8", "ways": "", "seeds": "8", "limit": "900", "set": "", "each": "0", "fair": "1", "envelope": "0", "annex2": "1", "from": "0"}
	for raw in OS.get_cmdline_user_args():
		var kv := raw.split("=", true, 1)
		if kv.size() == 2 and a.has(kv[0]):
			a[kv[0]] = kv[1]
	FP.fair = a["fair"] != "0"
	FP.envelope = a["envelope"] == "1"
	FP.annex2 = a["annex2"] != "0"
	FP.first_play = int(a["from"])
	var tuning := {}
	for one in str(a["set"]).split(",", false):
		tuning[StringName(one.get_slice(":", 0))] = float(one.get_slice(":", 1))
	for place in str(a["floors"]).split(",", false):
		var ways: Array = FP.WAYS[place] if a["ways"] == "" else Array(str(a["ways"]).split(",", false)).filter(func(w: String) -> bool: return (FP.WAYS[place] as Array).has(w))
		for n in str(a["crews"]).split(",", false):
			for way: String in ways:
				if way == "safe" and n != "2":
					continue  # It earns nothing whatever the crew; and on the Annex one player has nobody to stay with.
				var t0 := Time.get_ticks_msec()
				print("%s  [%.1f s]" % [FP.line(FP.table(place, int(n), way, mini(int(a["seeds"]), 3) if n == "8" else int(a["seeds"]), tuning, float(a["limit"]), a["each"] == "1")), float(Time.get_ticks_msec() - t0) / 1000.0])
	quit(0)
