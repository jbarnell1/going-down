# DOOR1, all aboard on screen (sim/run.gd "All aboard"). Everything here is the host's newest snapshot: its phase,
# its bellLeft and held, and each player's status, active and aboard. Nothing is predicted on this screen.
#  - While the car is boarding and everyone still in the run is aboard (on their feet, playing, in the car; only
#    those already out for the day, "out" or "leftBehind", do not count), the HUD under the prompt reads
#    "ALL ABOARD. DOORS CLOSE IN 4" (TX2: not the call panel, which is out on the landing), the seconds rounded up
#    from the host's own time to the bell (so the short count, the normal time when it was already shorter, or the
#    full time with the rule off: always the real time left), or "ALL ABOARD. DOORS HELD" while someone aboard holds them.
#  - Anyone outside, down, held or without a connection: "" (nothing new on screen).
#  - Nothing once the bell has rung and the doors are closing (T6C: bellLeft at or below zero while boarding).
#  - Not on the orientation car (it waits for BANK) or the Hanging Ward (its own line counts the doors).
extends RefCounted

## The words for the newest snapshot `latest` (null for none); `orientation`: the training car.
static func text(latest: Variant, orientation: bool = false) -> String:
	if orientation or not latest is Dictionary:
		return ""
	var w := latest as Dictionary
	if str(w.get("phase", "")) != "boarding":
		return ""
	var any := false
	for p: Dictionary in w.get("players", []):
		var status := str(p.get("status", ""))
		if status == "out" or status == "leftBehind":
			continue
		if status != "ok" or not bool(p.get("active", false)) or not bool(p.get("aboard", false)):
			return ""
		any = true
	if not any:
		return ""
	if bool(w.get("held", false)):
		return "ALL ABOARD. DOORS HELD"
	# T6C: the bell has rung and the doors are closing: nothing more to say.
	if float(w.get("bellLeft", 0.0)) <= 0.0:
		return ""
	return "ALL ABOARD. DOORS CLOSE IN %d" % maxi(0, ceili(float(w.get("bellLeft", 0.0)) - 1e-6))
