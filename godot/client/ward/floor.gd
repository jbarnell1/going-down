# WN1: the Hanging Ward as a normal level. With the run flag `ward_place` on (net/host_rules.gd), the host marks the
# Ward's snapshot block `native` and the main scene (client/main.gd) never steps aside: it keeps its own player,
# camera, tape picture, HUD, Esc card, instrument, F6 and F8, name tags and crew figures, and hosts this node as the
# floor's level view in its world, where it would otherwise show the floor plan's level and lift.
#
# What this node does for the main scene:
#   - draws the Ward's world (client/ward/view.gd, unchanged: houses, walkways, the drawbridge, the lift gate, the
#     Rigger and his arm, the Ward's lamps and look) from the snapshot's block, every frame;
#   - walks the main game's player through the Ward's own walk model (sim/ward/state.gd walk, the same footing and
#     clearance the host checks every input against), in place of the floor plan's (client/play_link.gd `walker`);
#   - gives the main HUD the Ward's lines: the lift's clock (LIFT RETURNS IN m:ss, DOORS CLOSE IN n, as the design
#     names them) and the prompt (STEP OUT OF THE LIFT, the winch, the doors, being caught and watching);
#   - the line of sight for name tags (the Ward's walls), and a caught player's watching camera.
# Everything the Ward draws ships in the game (godot/assets/ward, built by assets_src/blender/rigger/). Were it
# missing, the walk and the lines would still work; only the pictures would be.
extends Node3D

const View = preload("res://client/ward/view.gd")
const Ward = preload("res://sim/ward/state.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Move = preload("res://sim/move.gd")
const Protocol = preload("res://net/protocol.gd")
const WebView = preload("res://client/ward/web_view.gd")
const Footing = preload("res://sim/ward/footing.gd")

var seed_value := 0
## The Ward's world on screen, or null without its files.
var view: View = null
## The walk model the player is moved through: the view's own (kept in step by show_host), or one of this node's.
var model: Ward
var phase := ""
var clock_line := ""
## WA1: see client/ward/view.gd line_dead.
var line_dead := false
## WA1: see client/ward/view.gd can_call.
var can_call := false
## WA1: see client/ward/view.gd f_taken.
var f_taken := false
## EV1: see client/ward/view.gd near_hide.
var near_hide: Array = [-1, -1]
var in_hide := false
var clock_warn := false
var prompt_line := ""
var _event_index := 0
## WC1: the caught player's own sequence in the web (client/ward/web_view.gd), and the cut's bar (-1: none).
var web_view: WebView = null
var cut_fill := -1.0
var _block := {}

## WG1: the layout options the Ward block carried (sim/ward/layout.gd from_wire; [] today's), so this screen builds
## the host's Ward.
var layout_wire: Array = []
## WEAR4: the floor's depth, by which its houses are worn (client/wear_ward.gd). Set before setup.
var depth := 0

func setup(seed_: int, media: bool, events_seen: int, layout: Variant = null) -> void:
	seed_value = seed_
	layout_wire = layout if layout is Array else []
	_event_index = events_seen
	web_view = WebView.new()
	web_view.name = "WebView"
	add_child(web_view)
	if media:
		view = View.new(seed_, Vector3.ZERO, layout_wire)
		view.own_hud = false
		view.capsules = false
		view.own_camera = false
		view.own_environment = false
		view.name = "WardView"
		view.depth = depth
		add_child(view)
		model = view.walk_model
	else:
		model = Ward.new(seed_, Layout.from_wire(layout_wire))

## SPD3: a Ward made on the ride, hidden and still, is taken now; `events_seen` as setup's.
func join_here(events_seen: int) -> void:
	_event_index = events_seen
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true

## One step of the main game's own player, through the Ward's footing and walls: the body after moving (dx, dz).
## WN3: the wire carries a body to the centimetre (net/protocol.gd q_body), and the host checks what it receives. A
## walker sliding along a jamb stands right at the edge of its clearance, and the rounded feet can fall just inside
## it, where the host can walk nobody on from. Then the step ends on the nearest centimetre point that is clear (the
## free side of the jamb), so every body the host is sent is one it can walk on from; with none, it is not taken.
func walk(body: Move.Body, dx: float, dz: float, careful := false, open := false) -> Move.Body:
	# MOVE1 stage 2: the edges open with the host's switch (client/play_link.gd passes Leap.on); a short fall's stumble
	# holds the feet where they landed, as the host holds them.
	model.open_edges = open
	if open != _ropes_hidden and view != null and view.is_inside_tree():
		# MOVE1 stage 2: the railings' ropes go with the edges (looks only: the walk is the model's).
		_ropes_hidden = open
		for n: Node in view.get_tree().get_nodes_in_group(&"ward_rail_rope"):
			(n as Node3D).visible = not open
	if Time.get_ticks_msec() < stumble_until_ms:
		return body
	var from := Vector3(body.x, body.y, body.z)
	var walked := model.walk_lip(from, Vector2(dx, dz), careful)
	var to := walked[0]
	if to == from:
		return body
	if open and to.y < from.y - Footing.MAX_STEP_UP:
		# MOVE2: the lip it stepped off from goes to the host first (net/client.gd LocalFrame.fall_lip), so the host
		# checks the walk to it and the fall from it rather than a straight line from an older input.
		var lip := model.wire_lip(walked[1], to)
		fall_lip_new = Move.Body.make(lip.x, lip.z, body.level, lip.y) if lip.is_finite() else null
		# A fall: the feet go where it lands (the host checks the same walk), and the screen keeps them there while the
		# host takes it (reconcile), with the drop for the camera (fall_drop, fall_ms).
		var q := Protocol.q_body(Move.Body.make(to.x, to.z, body.level, to.y))
		fall_body = q
		fall_ms = Time.get_ticks_msec()
		fall_drop = from.y - to.y
		fall_outcome = model.fall_outcome(from.y, to)
		if fall_outcome == &"stumble":
			stumble_until_ms = fall_ms + int(1000.0 * stumble_hold)
		return q
	var y := snappedf(to.y, 0.01)
	var exact := Vector3(snappedf(to.x, 0.01), y, snappedf(to.z, 0.01))
	if model.walk_clear(exact, exact):
		return Move.Body.make(to.x, to.z, body.level, to.y)
	var best := Vector3.INF
	for gx: float in [floorf(to.x * 100.0) / 100.0, ceilf(to.x * 100.0) / 100.0]:
		for gz: float in [floorf(to.z * 100.0) / 100.0, ceilf(to.z * 100.0) / 100.0]:
			var c := Vector3(gx, y, gz)
			if c.distance_to(to) < best.distance_to(to) and model.walk_clear(c, c) and model.walk_clear(from, c):
				best = c
	if best == Vector3.INF:
		return body
	return Move.Body.make(best.x, best.z, body.level, best.y)

## MOVE1 stage 2: this screen's newest fall: where it landed (wire-rounded), when (ms), how far it dropped and its
## outcome; a stumble's hold (ms).
var fall_body: Move.Body = null
## MOVE2: the lip of a fall made this frame (wire-rounded), for client/play_link.gd to send once; null otherwise.
var fall_lip_new: Move.Body = null
var fall_ms := -1
var fall_drop := 0.0
var fall_outcome := &""
var stumble_until_ms := -1
var _ropes_hidden := false
const STUMBLE_HOLD := 0.5
## MOVE2: the stumble's hold this screen uses: the host's move.stumble_time (client/play_link.gd sets it each step).
var stumble_hold := STUMBLE_HOLD
const FALL_WAIT_MS := 2500

## WN3: the bodies this screen sent with each input (by input number), until the host has answered for them.
var _sent := {}
var _last_seq := -1

## client/main.gd _ward_frame, every frame after the player's own step: the body this screen walks on from.
## `predicted` the screen's body, `accepted` the host's newest row for this player, `sent_seq` the newest input sent,
## `ack_seq` the newest input the host had taken when it sent that row, `placed` whether the host placed the player
## this frame. When the host's body is not the one this screen sent with input `ack_seq` (the host refused a step),
## the player is put where the host has them, so the screen never walks a world the host does not see (and the
## Rigger's hand reaches for where they stand). Also when the screen's own feet are where the model says nobody stands
## (a door or deck changed under them).
func reconcile(predicted: Move.Body, accepted: Move.Body, sent_seq: int, ack_seq: int, placed: bool) -> Move.Body:
	if placed:
		_sent.clear()
		_last_seq = sent_seq
		return predicted
	if sent_seq != _last_seq:
		_last_seq = sent_seq
		_sent[sent_seq] = Protocol.q_body(predicted)
	var at := Vector3(accepted.x, accepted.y, accepted.z)
	var own := Vector3(predicted.x, predicted.y, predicted.z)
	if _sent.has(ack_seq):
		var was: Move.Body = _sent[ack_seq]
		for k: int in _sent.keys():
			if k < ack_seq:
				_sent.erase(k)
		if Vector3(was.x, was.y, was.z).distance_to(at) > SNAP_GAP:
			# Refused: later inputs were walked from a body the host never had. Start again from the host's.
			_sent.clear()
			return accepted
	# MOVE1 stage 2: in the air after a fall, waiting for the host to take it: keep the screen's own feet.
	if fall_body != null and own.distance_to(Vector3(fall_body.x, fall_body.y, fall_body.z)) < 0.02 and Time.get_ticks_msec() - fall_ms < FALL_WAIT_MS:
		return predicted
	if model.walk_clear(at, at) and not model.walk_clear(own, own):
		return accepted
	return predicted

## How far the host's body may be from the one sent before the screen goes back to the host's (the wire's rounding is
## a centimetre).
const SNAP_GAP := 0.03

## Whether a point is in view from `from` past the Ward's walls (name tags).
func sees(from: Vector3, at: Vector3) -> bool:
	if view == null:
		return true
	var space := view.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, at)).is_empty()

## Per frame, from the newest snapshot: the Ward block, host time now, this player's id and feet, the snapshot's
## players (for the watch and the gate), the client's events (the Ward's cues).
func update(ward: Dictionary, host_now: float, my_id: String, feet: Vector3, players: Array, events: Array, names: Dictionary,
		eye := Transform3D.IDENTITY, scene: Object = null) -> void:
	phase = str(ward.get("phase", ""))
	_block = ward
	if view != null:
		view.player.position = feet
		view.names = names
		view.line_dead = line_dead
		view.can_call = can_call
		view.f_taken = f_taken
		view.near_hide = near_hide
		view.in_hide = in_hide
		# AV7W: his grab ends on the player as drawn here: under this camera, or on the crewmate's own figure.
		view.own_eye = eye if scene != null else null
		view.drawn_crew = _drawn_crew(scene)
		view.show_host(ward, host_now, my_id, players)
		while _event_index < events.size():
			view.play_event(events[_event_index])
			_event_index += 1
		clock_line = view.hud.text
		prompt_line = view.prompt.text
	else:
		_sync(ward)
		clock_line = lift_line(ward, host_now, my_id, line_dead)
		prompt_line = ""
	var extras: Dictionary = ward.get("extras", {})
	if extras.get("called", false) == true:
		# WC1: no clock: the warning colour only while the doors are open for boarding.
		clock_warn = phase == "boarding"
	else:
		clock_warn = phase == "boarding" or (phase == "away" and float(ward.get("collectionAt", -1.0)) - host_now <= 60.0)
	cut_fill = view.cut_fill if view != null else -1.0
	_update_web(extras, host_now, my_id, eye, scene)
	if phase == "unloading":
		# Before the lift leaves the crew there is no clock: the line is the prompt.
		if prompt_line == "":
			prompt_line = clock_line
		clock_line = ""

## The crewmates' feet as the main scene draws them this frame (its `snap`), by id.
static func _drawn_crew(scene: Object) -> Dictionary:
	var feet := {}
	var shown: Variant = scene.get("snap") if scene != null else null
	if shown is Dictionary:
		for o: Dictionary in (shown as Dictionary).get("others", []):
			feet[str(o["id"])] = Vector3(float(o["x"]), float(o["y"]), float(o["z"]))
	return feet

## The walk model's doors, bridge and lift phase from the block (the view does this itself when it is drawn).
func _sync(ward: Dictionary) -> void:
	model.bridge_lowered = bool(ward.get("bridgeLowered", false))
	model.phase = StringName(str(ward.get("phase", "unloading")))
	var doors: Array = ward.get("doors", [])
	for i in doors.size():
		model.requested_doors[i] = bool(doors[i])
	# WH1c: a home's shut inner doors stop this screen's walker as they stop the host's.
	var inner: Variant = (ward.get("extras", {}) as Dictionary).get("inner")
	if inner is Array:
		model.set_inner_doors_wire(inner)

## The lift's line without the view (the same words as client/ward/view.gd show_host).
static func lift_line(ward: Dictionary, host_now: float, id: String, dead := false) -> String:
	if (ward.get("extras", {}) as Dictionary).get("called", false) == true:
		return View.called_line(ward.get("lift", {}), str(ward.get("phase", "")), ward, id, "", dead)
	match str(ward.get("phase", "")):
		"away":
			var seconds := maxi(0, ceili(float(ward.collectionAt) - host_now))
			return "LIFT RETURNS IN %d:%02d" % [seconds / 60, seconds % 60]
		"boarding":
			return "DOORS CLOSE IN %d" % maxi(0, ceili(float(ward.departAt) - host_now))
		"departed":
			if (ward.get("boarded", []) as Array).has(id):
				return "ABOARD"
			if (ward.get("leftBehind", []) as Array).has(id):
				return "LEFT BEHIND"
			return "LIFT DEPARTED"
	return "STEP OUT OF THE LIFT"

## A caught player's watching camera (client/ward/view.gd _watch), or null while not watching.
func watch_transform() -> Variant:
	if web_view != null and web_view.camera() is Transform3D:
		return web_view.camera()
	if view == null or not view.watching:
		return null
	return view.watch_camera.global_transform

## The Ward's look on the main scene's environment (its background, ambient light and fog).
func apply_environment(env: Environment) -> void:
	if view == null or view.environment == null:
		return
	var own := view.environment
	env.background_color = own.background_color
	env.ambient_light_source = own.ambient_light_source
	env.ambient_light_color = own.ambient_light_color
	env.ambient_light_energy = own.ambient_light_energy
	env.fog_enabled = own.fog_enabled
	env.fog_light_color = own.fog_light_color
	env.fog_density = own.fog_density
	# AW1: the haze under the decks (client/ward/view.gd FOG_HEIGHT), taken off again when the Ward is left.
	env.fog_height = own.fog_height
	env.fog_height_density = own.fog_height_density
	_env = env

## AW1: the main scene's environment the Ward's height fog was put on (no other floor uses height fog).
var _env: Environment = null

func _exit_tree() -> void:
	if _env != null:
		_env.fog_height_density = 0.0

## WC1: this player's web sequence (client/ward/web_view.gd) from their row of the host's web, the arm as the host posed
## it and their hang point; in the grab, the search hand closes just under the camera.
func _update_web(extras: Dictionary, host_now: float, my_id: String, eye: Transform3D, scene: Object) -> void:
	if web_view == null:
		return
	if scene != null:
		web_view.scene = scene
	var row: Variant = (extras.get("web", {}) as Dictionary).get(my_id)
	var hang := Vector3.INF
	var points: Array = extras.get("hangPoints", [])
	if row is Dictionary and int(row.point) < points.size():
		var p: Array = points[int(row.point)]
		hang = Vector3(float(p[0]), float(p[1]), float(p[2]))
	var fresh: bool = web_view.phase in ["", "free"]
	web_view.update(row, host_now, eye, _block.get("armPoints", []), hang)
	if fresh and web_view.phase == "grab" and view != null and view.strike != null and view.strike.phase in ["strike", "hold"] and view.strike.prey == my_id:
		web_view.came = view.hand.global_transform
	if web_view.phase in ["grab", "pull"] and row is Dictionary and row.get("fall", false) != true and view != null and view.hand != null:
		view.hold_throat(web_view.hand(), web_view.shut())
	elif view != null:
		view.leave_throat()
	# WC2: no words over the hand and the pull; the web's line comes once they hang.
	if web_view.phase in ["grab", "pull"]:
		prompt_line = ""

## MOVE2: this player's struggle in the web from the host's block ({"fill": 0 to 1, "left": seconds}), or null.
func struggle_of(id: String, host_now: float) -> Variant:
	var row: Variant = ((_block.get("extras", {}) as Dictionary).get("struggles", {}) as Dictionary).get(id)
	if not row is Array or (row as Array).size() < 4:
		return null
	return {"fill": clampf(float(row[2]) / maxf(1.0, float(row[3])), 0.0, 1.0), "left": maxf(0.0, float(row[1]) - host_now)}

## WC1: the station's button (feet) when the lift is called from it, else null (client/play_link.gd call_spot).
func call_spot() -> Variant:
	var extras: Dictionary = _block.get("extras", {})
	if extras.get("called", false) == true and extras.get("station") is Array:
		var p: Array = extras["station"]
		return Vector3(float(p[0]), float(p[1]), float(p[2]))
	return null

## WC1: the ids hung or being carried in the web now: their own figures are not drawn (the cocoon, or the bundle the
## hand carries, is their body).
func wrapped_ids() -> Dictionary:
	var out := {}
	for id: String in ((_block.get("extras", {}) as Dictionary).get("web", {}) as Dictionary):
		out[id] = true
	return out
