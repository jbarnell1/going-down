# DG0R4, tests only (tests/test_dangers_round4.gd): an active probe kind a test puts in place of a kind's instance
# (Dangers._instances) to drive the base's executor through a real step. On its first tick it hangs the first up
# player it is given; refused, it fails safe as an active kind must (a stumble: noise and time). Never in the game.
extends "res://sim/dangers/kind.gd"

func kind_name() -> StringName:
	return &"grabber"

func states() -> Array[StringName]:
	return [&"idle", &"done"]

func place(_p: Api.Place) -> Array[Dictionary]:
	return []

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if StringName(rec["state"]) != &"idle":
		return
	for w in k.players:
		if not w.up:
			continue
		if ask.hang(rec, w.id, w.body, w.body):
			rec["k"]["did"] = "hang"
		else:
			ask.stumble(rec, w.id, 1.0, 6.0)
			rec["k"]["did"] = "stumble"
		ask.set_state(rec, &"done")
		return
