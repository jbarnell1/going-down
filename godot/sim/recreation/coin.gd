# The Recreation Room's template machine (G1, tests only; never in a bay of the game): a coin. A 100-sided roll on the
# host from the play's named seed: below heads_in (47) is heads and pays 2 for 1, the rest is tails and pays nothing.
# The plate prints exactly that and "RETURNS 94 IN EVERY 100". Decided at the stake, revealed `reveal` seconds later.
# Copy its files to start a machine (CONTRACT.md section 10).
extends "res://sim/recreation/machine.gd"

func machine_name() -> StringName:
	return &"coin"

func plate(cfg: Dictionary) -> Dictionary:
	var heads := int(cfg.get("heads_in", 47))
	return {"title": str(cfg.get("title", "THE COIN")), "stakes": cfg.get("stakes", [5, 10]), "returns": heads * 2,
		"lines": [
			{"id": "heads", "text": "HEADS", "in": [heads, 100], "pays": 2},
			{"id": "tails", "text": "TAILS", "in": [100 - heads, 100], "pays": 0},
		]}

func outcomes(_cfg: Dictionary) -> Array:
	return [["flip", 0, 99]]

func begin(play: Dictionary, ask: Ask) -> void:
	var cfg := ask.cfg()
	var r := ask.roll(play, "flip", 0, 99)
	var heads := r < int(cfg.get("heads_in", 47))
	play["n"] = [1 if heads else 0, r]
	ask.decide(play, "heads" if heads else "tails", int(play["stake"]) * 2 if heads else 0, ask.t + float(cfg.get("reveal", 1.5)))
