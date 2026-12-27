# AV7C: the Rigger's last warning outdoors is a creak he also makes as he climbs (client/ward/view.gd _weight_event), so by
# ear alone it was lost among them. For exactly as long as he rears, everything round it steps back: the floor's bed (the
# Ambience bus: hum, wind), its drone (the Music bus) and what is still ringing of his own knocks. The creak itself is as
# loud as it was. Back as soon as he no longer rears, however that ends. An amplifier of its own at each bus's end, from
# the first time on: client/sfx.gd and client/music.gd set the buses' and the players' volumes themselves. Screen only.
extends RefCounted

const DB := -14.0
## Seconds to go down and to come back. The creak's loud part is 0.2 s in: the room is quiet by then.
const DOWN := 0.10
const UP := 0.5
const BUSES: Array[StringName] = [&"Ambience", &"Music"]
## How fast an earlier knock is let go (dB a second), and where it is stopped.
const LET_GO := 300.0
const GONE := -60.0

## 0 (nothing) to 1 (all of it).
var depth := 0.0
var amps := {}
var _knocks: Array[AudioStreamPlayer3D] = []

## `sound` is one of his ordinary knocks: let go when he rears.
func knock(sound: AudioStreamPlayer3D) -> void:
	_knocks.append(sound)

## `rears`: whether he rears now, within hearing of this player.
func step(delta: float, rears: bool) -> void:
	depth = move_toward(depth, 1.0 if rears else 0.0, delta / (DOWN if rears else UP))
	for name: StringName in BUSES:
		var bus := AudioServer.get_bus_index(name)
		if bus < 0 or not rears and not amps.has(name):
			continue
		if not amps.has(name):
			var amp := AudioEffectAmplify.new()
			amp.resource_name = "WardRear"
			AudioServer.add_bus_effect(bus, amp)
			amps[name] = amp
		(amps[name] as AudioEffectAmplify).volume_db = DB * depth
	for i in range(_knocks.size() - 1, -1, -1):
		var sound: Variant = _knocks[i]
		if not is_instance_valid(sound) or (sound as Node).is_queued_for_deletion():
			_knocks.remove_at(i)
		elif rears:
			sound.volume_db -= LET_GO * delta
			if sound.volume_db <= GONE:
				sound.stop()
				sound.queue_free()
				_knocks.remove_at(i)

## Off the buses again (the Ward leaves the tree).
func leave() -> void:
	for name: StringName in amps:
		var bus := AudioServer.get_bus_index(name)
		for i in range((AudioServer.get_bus_effect_count(bus) if bus >= 0 else 0) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == amps[name]:
				AudioServer.remove_bus_effect(bus, i)
	amps.clear()
	_knocks.clear()
	depth = 0.0
