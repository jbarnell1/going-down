# The other players in the world: one CrewView (crew_view.gd) each, placed every frame from the network
# frame's interpolated bodies (play_link.gd `others`), with their gait, the instrument raised or not,
# being down (set_downed for as long as the host says so: they lie and crawl), out (not drawn), their emotes, and their footsteps from
# where they are. Each is dressed from their player index (skin, headwear, the number on the patch)
# so friends can tell each other apart; the name tag is the HUD's (main.gd projects it). Each wears the
# face that player drew on their mask's screen (the host passes faces on; play_link.gd `face`).
# Your own figure is never here: the frame lists everyone else, and a figure standing at the camera
# is hidden.
class_name OthersView
extends Node3D

const HEADWEAR: Array[StringName] = [&"knit", &"hair", &"none"]
const GAITS := {"walk": &"walk", "creep": &"creep", "sprint": &"sprint"}
## Metres between footsteps, by gait, and how loud each is (dB).
const STEP_LEN := {"walk": 0.75, "creep": 0.55, "sprint": 1.05}
const STEP_DB := {"walk": -8.0, "creep": -20.0, "sprint": -3.0}
## A figure this close to the camera is not drawn (it would fill the screen from inside).
const NEAR_CAMERA := 0.35

var sfx: Sfx
## DG0R4: players a danger's view draws itself while they are pinned (client/dangers/dangers_view.gd self_drawn), id ->
## true, set by client/main.gd each frame: their figure here is not drawn meanwhile.
var drawn_elsewhere: Dictionary = {}
## id -> {view: CrewView, index, last: Vector3, speed, steps}
var figures := {}

## Per frame. `others` from play_link.gd; `cam` the camera's position.
func update(dt: float, others: Array, cam: Vector3) -> void:
	var seen := {}
	var positions := {}
	for o: Dictionary in others:
		positions[str(o["id"])] = Vector2(float(o["x"]), float(o["z"]))
	for o: Dictionary in others:
		var id := str(o["id"])
		seen[id] = true
		var fig: Dictionary = figures.get(id, {})
		if fig.is_empty():
			var v := CrewView.new()
			v.name = "Crew_%s" % id
			add_child(v)
			fig = {"view": v, "index": -1, "last": Vector3.INF, "speed": 0.0, "steps": 0.0, "face": "", "status": ""}
			figures[id] = fig
		var view: CrewView = fig["view"]
		var index := int(o["index"])
		if index != int(fig["index"]):
			fig["index"] = index
			view.set_skin(index % 4)
			view.set_headwear(HEADWEAR[index % 3])
			view.set_number(index + 1)
		# The face that player drew, on their mask's screen (decoded once, when it arrives or changes).
		var face := str(o.get("face", ""))
		if face != str(fig["face"]):
			fig["face"] = face
			view.set_face(FaceCodec.decode(face))
		var pos := Vector3(float(o["x"]), float(o["y"]), float(o["z"]))
		var last: Vector3 = fig["last"]
		var sp := float(fig["speed"])
		if last != Vector3.INF and dt > 0.0:
			var d := Vector2(pos.x - last.x, pos.z - last.z).length()
			if d < 2.0:
				sp = lerpf(sp, d / dt, minf(1.0, dt * 10.0))
			else:
				sp = 0.0  # a ride or a placement, not a walk
		fig["last"] = pos
		fig["speed"] = sp
		var gait := str(o["gait"])
		var stance := str(o.get("crewPose", ""))
		var yaw := float(o["yaw"])
		var target: Vector2 = positions.get(str(o.get("helpTarget", "")), Vector2(pos.x, pos.z))
		var towards := target - Vector2(pos.x, pos.z)
		if towards.length_squared() > 0.0001:
			yaw = atan2(-towards.x, -towards.y)
		view.set_body(pos, yaw)
		view.set_gait(GAITS.get(gait, &"walk"), sp)
		view.set_raised(bool(o["raised"]))
		# Down (or caught, without the down rule): lying where they fell, crawling as they crawl. Out: gone;
		# a red spot is left where they lay (client/down_view.gd). Left behind (gone, or left out by the car for the
		# day: sim/run.gd car_waits): not drawn.
		var st := str(o["status"])
		view.set_downed(st == "caught" or st == "down", str(fig["status"]) == "down" and st == "ok" and stance == "")
		fig["status"] = st
		view.set_stance(stance)
		view.visible = not drawn_elsewhere.has(id) and st != "out" and st != "leftBehind" and (Vector2(pos.x - cam.x, pos.z - cam.z).length() > NEAR_CAMERA or absf(pos.y - cam.y) > 2.5)
		# Footsteps, from where they are.
		if sp > CrewView.MOVING and st == "ok" and stance == "" and sfx != null:
			var steps := float(fig["steps"]) + sp * dt / float(STEP_LEN.get(gait, 0.75))
			if steps >= 1.0:
				steps -= floorf(steps)
				sfx.step_at(pos + Vector3(0, 0.05, 0), float(STEP_DB.get(gait, -8.0)))
			fig["steps"] = steps
		else:
			fig["steps"] = 0.5
	for id: String in figures.keys():
		if not seen.has(id):
			(figures[id]["view"] as Node).queue_free()
			figures.erase(id)

func play_emote(id: String, which: String) -> void:
	var fig: Dictionary = figures.get(id, {})
	if not fig.is_empty():
		(fig["view"] as CrewView).play_emote(StringName(which))

func clear() -> void:
	for id: String in figures.keys():
		(figures[id]["view"] as Node).queue_free()
	figures.clear()

## What a test sees of one figure: drawn or not, the clip playing, downed, the emote on.
func describe(id: String) -> Dictionary:
	var fig: Dictionary = figures.get(id, {})
	if fig.is_empty():
		return {}
	var v: CrewView = fig["view"]
	return {"drawn": v.visible and v.is_visible_in_tree(), "at": [v.position.x, v.position.y, v.position.z], "clip": v.clip, "emote": String(v.emote), "downed": v.downed, "raised": v.raised,
		"index": fig["index"], "speed": fig["speed"], "gait": String(v.gait), "faceHash": v.face_hash(), "hasFace": str(fig["face"]) != "",
		"maskY": v.mask_height(), "motion": v.motion()}
