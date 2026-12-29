# Dangers (DG0) on screen: the class every kind's view extends (client/dangers/<kind>_view.gd). One view per record,
# a Node3D the base (client/dangers/dangers_view.gd) adds under the level at the record's position and yaw, freed on
# the next floor. It draws and plays what the host's record says; it decides nothing and has no collision.
extends Node3D

## DG0R3: named so no kind's own constants clash with them.
const _WALL_SIGHT = preload("res://sim/sight.gd")
const _WALL_MOVE = preload("res://sim/move.gd")
const _WALL_REACH = preload("res://sim/dangers/reach.gd")
const _LIVE = preload("res://sim/settings.gd")

## Set by the base before build(): the base node (helpers), the record's id and kind.
var base: Node = null
var rec_id := -1
var kind := &""

## Once, when the record first appears on this floor. ctx: {plan, place, depth, level, floor_seed, ward}.
func build(_rec: Dictionary, _ctx: Dictionary) -> void:
	pass

## The record's state, since or numbers changed (ht: the host time now, as this screen estimates it).
func changed(_rec: Dictionary, _before: Dictionary, _ht: float) -> void:
	pass

## Every frame.
func frame(_rec: Dictionary, _ht: float, _delta: float) -> void:
	pass

## A danger event of this record (dangerNoise, dangerCue, dangerStumble, ...), at its host time.
func event(_e: Dictionary, _ht: float) -> void:
	pass

## DG0R4, optional: true when this view draws the pinned player of `pin` ([id, style, x, y, z, record id], one of this
## record's) itself. The game's own lying figure of them is then hidden on every screen while they are pinned, and
## drawn again when the pin ends or this view goes. Default: the game's figure is drawn.
func draws_pinned(_pin: Array) -> bool:
	return false

## DG0R4, optional: the camera lurch for this record's dangerHold or dangerStumble event `e` on the local player:
## Vector2(roll, dip) in degrees (each at most DangersView.LURCH_MAX; a positive dip tips the view down), eased by the
## base over the hold's host time, halved with CAUGHT SCENES SOFT. Default none.
func lurch(_e: Dictionary) -> Vector2:
	return Vector2.ZERO

## PZ1, optional: what F would do at this record for a player looking so ({at: the eye, yaw, pitch, level}; {} when
## they cannot work anything now): [the prompt, the number sent to the host as the request "lock"], or [].
func press_of(_rec: Dictionary, _look: Dictionary) -> Array:
	return []

## WALL1, for press_of: whether a wall or a shut door stands between this player's eye and the thing at `at` (world), as
## the host asks it too (sim/dangers/reach.gd); `held`: it is what they had last frame.
func walled_off(at: Vector3, eye: Vector3, held: bool) -> bool:
	var ctx: Dictionary = base.get("_ctx")
	var ward: Variant = ctx.get("ward")
	return _WALL_REACH.walled(ward if ward != null else ctx.get("plan"), (base.get("block") as Dictionary).get("doors", []), at, eye, held)

## BC2, optional: whether what this record does now is to be seen and heard by whoever stands at `feet` (world) without
## a word over it: the prompt under the crosshair goes and the voice waits for as long as this says so.
func warns(_rec: Dictionary, _feet: Vector3) -> bool:
	return false

## MP1c: the host's live setting `id` as this screen has it (the base's tuning), or the game's own number: the bar under HOLD F
## is full when the host says so.
func host_number(id: StringName, usual: float) -> float:
	return _LIVE.f(base.get("tuning") if base != null else null, id, usual)

## PZ3, optional: how full the prompt's bar is at what press_of gave (-1: no bar); `holding`: F is down.
func press_fill_of(_rec: Dictionary, _holding: bool) -> float:
	return -1.0

## WA1c, optional: whether F kept down on what press_of gave is to be asked for again (client/main.gd, a few times a second): it is
## held, and nobody has it in hand.
func press_again_of(_rec: Dictionary) -> bool:
	return false

## BL1c, optional: whether its bar is counted on this screen from F's press, not from the host's record. Then `holding` above is F
## that went down here and has its work still before it (dangers_view.gd here), and each time the bar begins the host is asked.
func bar_from_press() -> bool:
	return false

## BL1c, optional: whether F that went down on words without an F in them begins the work once there is some.
func press_waits() -> bool:
	return true

## Optional: the host is asked for it now (F has gone down on it, or was down and asks again): what stands there while F stays down,
## where that is not what the prompt said ("": as the prompt goes).
func asked_of(_rec: Dictionary) -> String:
	return ""

# --- helpers --------------------------------------------------------------------------------------

## The game's mix (assets/sfx/MIX.md, client/sfx.gd): every sound plays at the voice's own level (Sfx.BASE_DB), its
## loudness is set in the stream itself to its category's band, and it is never louder than its stream however close
## (max_db 0). A kind names the category; `trim_db` may only lower it (at most 0, at least -18).
## Category -> [bus, unit size m, max distance m] as client/sfx.gd CATS, plus "player" (your own body, V-8).
const CATS := {
	&"effect": [&"Effects", 3.0, 30.0], &"item": [&"Effects", 1.5, 8.0], &"room": [&"Ambience", 3.0, 28.0],
	&"ambience": [&"Ambience", 3.0, 28.0], &"scare": [&"Scare", 6.0, 45.0], &"ui": [&"UI", 3.0, 30.0],
	&"player": [&"Effects", 1.5, 10.0], &"entity": [&"Entity", 2.0, 18.0],
}
## The loudness band a stream of each category must sit in (dBFS, the simple loudness of measure(): the RMS of the
## part above -50 dBFS), from MIX.md's targets against the voice V = -16.1 LUFS: effects V-6, player V-8, room tones
## V-10, beds V-14, UI V-8, scares up to V+4 (by short-term loudness; here the whole stream's figure), each +-3.
const BANDS := {
	&"effect": [-25.1, -19.1], &"item": [-25.1, -19.1], &"player": [-27.1, -21.1], &"room": [-29.1, -23.1],
	&"ambience": [-33.1, -27.1], &"ui": [-27.1, -21.1], &"scare": [-19.1, -12.1], &"entity": [-25.1, -16.1],
}
## The most a sample may reach (dBFS).
const PEAK_MAX_DB := -1.0
## DG0R3: heard through a wall, as the game's other positional sounds are (client/temp_view.gd's stapler, Entity's
## MUFFLED_GAIN): duller (a low-pass at this cutoff) and quieter (this gain). Loops are checked again WALL_CHECK s apart.
const MUFFLED_GAIN := 0.45
const MUFFLED_CUTOFF_HZ := 1300.0
const CLEAR_CUTOFF_HZ := 20500.0
const WALL_CHECK := 0.25
## POL1: a loop going behind a wall or coming out of one moves to its new level and tone over this long (seconds),
## and is otherwise left alone: the check used to set every loop's level again a few times a second from the level it
## was started at, which a player heard as a flutter (a step each time the line of sight flickered at a doorway's edge,
## or a kind's own fade undone). The level a kind sets is kept; only the wall's part of it moves.
const WALL_FADE := 0.3
## [player, its unmuffled volume_db] of every play_loop still playing.
var _wall_loops: Array = []
var _wall_next := 0.0
var _wall_last := 0.0

## A one-off sound at `at` (world), in `category`'s bus and distances, at Sfx.BASE_DB + trim_db (trim at most 0);
## `from`: seconds into the stream (start part way in, so every screen is at the same moment). (`category` may still be
## a number from the first contract: it is then a trim on the effect category.)
func play_cue(stream: AudioStream, at: Vector3, category: Variant = &"effect", trim_db := 0.0, from := 0.0) -> AudioStreamPlayer3D:
	var p := _player3d(stream, at, category, trim_db)
	p.finished.connect(p.queue_free)
	p.play(maxf(0.0, from))
	return p

## A looping sound at `at` (the stream must loop): started now, `from` seconds in; stop it with queue_free().
func play_loop(stream: AudioStream, at: Vector3, category: StringName = &"ambience", trim_db := 0.0, from := 0.0) -> AudioStreamPlayer3D:
	var p := _player3d(stream, at, category, trim_db)
	_wall_loops.append([p, p.volume_db - (linear_to_db(MUFFLED_GAIN) if bool(p.get_meta(&"muffled", false)) else 0.0)])
	var len := stream.get_length() if stream != null else 0.0
	p.play(fmod(maxf(0.0, from), len) if len > 0.0 else 0.0)
	return p

func _player3d(stream: AudioStream, at: Vector3, category: Variant, trim_db: float) -> AudioStreamPlayer3D:
	var cat: StringName = &"effect"
	var trim := trim_db
	if category is StringName or category is String:
		cat = StringName(category) if CATS.has(StringName(category)) else &"effect"
	else:
		trim = float(category)
	var row: Array = CATS[cat]
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = row[0]
	p.volume_db = Sfx.BASE_DB + clampf(trim, -18.0, 0.0)
	p.max_db = 0.0
	p.unit_size = float(row[1])
	p.max_distance = float(row[2])
	p.top_level = true
	add_child(p)
	p.global_position = at
	_wall_muffle(p, at, p.volume_db)
	return p

## DG0R3: whether a sound at `at` is heard through a wall from an ear at `ear` on `plan` (pure; the line of sight the
## Temp's stapler uses). False with no plan (the Ward) or no ear.
static func through_wall(plan: Object, ear: Vector3, at: Vector3) -> bool:
	if plan == null or not ear.is_finite():
		return false
	var e := _WALL_SIGHT.Point3.make(ear.x, ear.y, ear.z, 1 if ear.y >= _WALL_MOVE.LEVEL_HEIGHT else 0)
	var s := _WALL_SIGHT.Point3.make(at.x, at.y, at.z, 1 if at.y >= _WALL_MOVE.LEVEL_HEIGHT else 0)
	return not _WALL_SIGHT.has_line_of_sight(plan, e, s)

## The ear: this screen's camera (Vector3.INF headless or outside the tree).
func _wall_ear() -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	return cam.global_position if cam != null else Vector3.INF

func _wall_muffle(p: AudioStreamPlayer3D, at: Vector3, clear_db: float) -> void:
	var plan: Variant = (base.get("_ctx") as Dictionary).get("plan") if base != null and base.get("_ctx") is Dictionary else null
	var m := through_wall(plan, _wall_ear(), at)
	p.set_meta(&"muffled", m)
	p.set_meta(&"wall_db", linear_to_db(MUFFLED_GAIN) if m else 0.0)
	p.attenuation_filter_cutoff_hz = MUFFLED_CUTOFF_HZ if m else CLEAR_CUTOFF_HZ
	p.volume_db = clear_db + float(p.get_meta(&"wall_db"))

## Called by the base every frame: whether each loop is behind a wall, again WALL_CHECK s apart (the ear moves), and
## every frame the wall's part of its level and its tone a step toward that (the whole change over WALL_FADE s). A
## loop whose wall state has not changed is not touched.
func wall_check(now_s: float) -> void:
	var dt := maxf(0.0, now_s - _wall_last)
	_wall_last = now_s
	var look := now_s >= _wall_next
	if look:
		_wall_next = now_s + WALL_CHECK
	var plan: Variant = (base.get("_ctx") as Dictionary).get("plan") if look and base != null and base.get("_ctx") is Dictionary else null
	var ear := _wall_ear() if look else Vector3.INF
	var full := linear_to_db(MUFFLED_GAIN)
	var kept: Array = []
	for row: Array in _wall_loops:
		var p: Variant = row[0]
		if not is_instance_valid(p):
			continue
		var a := p as AudioStreamPlayer3D
		if look:
			a.set_meta(&"muffled", through_wall(plan, ear, a.global_position))
		var want := full if bool(a.get_meta(&"muffled", false)) else 0.0
		var cur := float(a.get_meta(&"wall_db", 0.0))
		if cur != want:
			var nxt := move_toward(cur, want, absf(full) / WALL_FADE * dt)
			a.volume_db += nxt - cur
			a.set_meta(&"wall_db", nxt)
			a.attenuation_filter_cutoff_hz = wall_cutoff(nxt)
		kept.append(row)
	_wall_loops = kept

## The low-pass cutoff for a wall's part `wall_db` of a loop's level: clear at 0, MUFFLED_CUTOFF_HZ at the whole
## through-a-wall gain, between them on a log scale.
static func wall_cutoff(wall_db: float) -> float:
	var f := clampf(wall_db / linear_to_db(MUFFLED_GAIN), 0.0, 1.0)
	if f <= 0.0:
		return CLEAR_CUTOFF_HZ
	if f >= 1.0:
		return MUFFLED_CUTOFF_HZ
	return CLEAR_CUTOFF_HZ * pow(MUFFLED_CUTOFF_HZ / CLEAR_CUTOFF_HZ, f)

## DG0R3 (drawing from host time): the state to draw at host time `ht` for a record whose state `from` always ends in
## `next` after `length` seconds by the host's rules (e.g. a build that always ends in its jet). Once ht reaches
## since + length while the snapshot still says `from`, this gives `next`, so the screen draws it on time by its own
## host clock instead of when the snapshot saying so arrives; a kind's grace then covers only the upload delay. Any
## other state: the record's own. ht is the screen's estimate (error at most half the best round trip; early, never
## later than the snapshot would be).
static func scheduled(rec: Dictionary, ht: float, from: StringName, length: float, next: StringName) -> StringName:
	var state := StringName(str(rec.get("state", "")))
	if state == from and ht >= float(rec.get("since", INF)) + length - 1e-9:
		return next
	return state

## Headless measure of a stream made from arithmetic or loaded as WAV (8 or 16 bit): {peak_db (dBFS), loud_db (the
## RMS in dBFS of the samples above -50 dBFS, a simple loudness figure), clipped (samples at full scale)}.
## A kind's test asserts no clipping, peak_db <= PEAK_MAX_DB and loud_db inside BANDS[category] (in_band()).
static func measure(stream: AudioStreamWAV) -> Dictionary:
	var data := stream.data
	var vals := PackedFloat32Array()
	if stream.format == AudioStreamWAV.FORMAT_16_BITS:
		for i in data.size() / 2:
			vals.append(data.decode_s16(i * 2) / 32768.0)
	elif stream.format == AudioStreamWAV.FORMAT_8_BITS:
		for i in data.size():
			vals.append(data.decode_s8(i) / 128.0)
	var peak := 0.0
	var clipped := 0
	var sum := 0.0
	var n := 0
	var floor_lin := pow(10.0, -50.0 / 20.0)
	for v in vals:
		var a := absf(v)
		peak = maxf(peak, a)
		if a >= 32767.0 / 32768.0:
			clipped += 1
		if a >= floor_lin:
			sum += v * v
			n += 1
	return {"peak_db": linear_to_db(peak) if peak > 0.0 else -INF, "loud_db": 10.0 * log(sum / n) / log(10.0) if n > 0 else -INF,
		"clipped": clipped}

## Whether a measure() result fits `category`: no clipped sample, peak at most PEAK_MAX_DB, loudness inside its band.
static func in_band(m: Dictionary, category: StringName) -> bool:
	var band: Array = BANDS.get(category, BANDS[&"effect"])
	return int(m["clipped"]) == 0 and float(m["peak_db"]) <= PEAK_MAX_DB + 1e-6 and float(m["loud_db"]) >= float(band[0]) and float(m["loud_db"]) <= float(band[1])

## Seconds the record has been in its state, by host time (so every screen is at the same moment of a sound).
func seconds_in(rec: Dictionary, ht: float) -> float:
	return maxf(0.0, ht - float(rec.get("since", ht)))

## Whether the room's light is on at `at`: off in the lift's blink or blackout and in a danger dark region.
func lit(at: Vector3) -> bool:
	return base.lit(at) if base != null else true

func my_id() -> String:
	return base.my_id() if base != null else ""

## DG0D: the player's near light (client/main.gd): its usual reach in metres (a Lamplighter's and the dead lamps'
## change it; near_light_reach() says what it is now).
const NEAR_LIGHT_REACH := 4.0

## DG0D: how far the near light reaches now (m; 0 when it is off), and where it is (the camera): a view that turns its
## room's light down inside its dark region eases that dim off within this reach of near_light_at(), so the near light
## (and a carried lamp) is not crushed, e.g. `lerpf(1.0, dim, smoothstep(r * 0.5, r, at.distance_to(near_light_at())))`.
## Last frame's figures (main.gd sets them after its light block).
func near_light_reach() -> float:
	return float(base.get("near_reach")) if base != null else 0.0

func near_light_at() -> Vector3:
	return base.get("near_at") if base != null else Vector3.ZERO

## A short tone made from arithmetic (a stand-in kinds may use): `hz`, `secs`, a decay, its peak in dBFS (never above
## PEAK_MAX_DB). Measure it with measure() and set `peak_db` so it lands in its category's band.
static func tone(hz: float, secs: float, decay := 8.0, rate := 22050, peak_db := -6.0) -> AudioStreamWAV:
	var n := int(secs * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var amp := db_to_linear(minf(peak_db, PEAK_MAX_DB - 0.1)) * 32767.0
	for i in n:
		var t := float(i) / rate
		var v := sin(TAU * hz * t) * exp(-decay * t)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * amp))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
