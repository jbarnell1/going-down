# AV7W, AV7V: the floor's bed (hum, vent, wind: the Ambience bus) steps back a few dB for a moment, so that one sound that
# matters is not lost in it: the Ward's line as it takes the Rigger's weight (client/ward/view.gd), the Annex's first
# staple (client/temp_view.gd). An amplifier of its own at the bus's end: client/sfx.gd sets the bus's volume itself,
# every frame. In quickly, held, and out slowly.
extends RefCounted

const ROOM_DB := -6.0
const TIMES := Vector3(0.12, 1.1, 1.4)

var amp: AudioEffectAmplify = null
var _name := ""
var _since := INF

func _init(name_: String) -> void:
	_name = name_

static func db_at(since: float) -> float:
	if since < 0.0 or since > TIMES.x + TIMES.y + TIMES.z:
		return 0.0
	return ROOM_DB * smoothstep(0.0, TIMES.x, since) * (1.0 - smoothstep(TIMES.x + TIMES.y, TIMES.x + TIMES.y + TIMES.z, since))

func make() -> void:
	_since = 0.0

func step(delta: float) -> void:
	if amp == null:
		var bus := AudioServer.get_bus_index(&"Ambience")
		if bus < 0:
			return
		amp = AudioEffectAmplify.new()
		amp.resource_name = _name
		AudioServer.add_bus_effect(bus, amp)
	_since += delta
	amp.volume_db = db_at(_since)

## Off the bus again (the owner leaves the tree).
func leave() -> void:
	var bus := AudioServer.get_bus_index(&"Ambience")
	if amp != null and bus >= 0:
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == amp:
				AudioServer.remove_bus_effect(bus, i)
	amp = null
	_since = INF
