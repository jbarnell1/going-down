# PT4-HOST: two players in one headless process, each on its own WebSocket to a real dedicated server
# (tools/net_host_move.mjs starts it): Ann (the host, first in) and Bob. They ready up; during the run Bob's
# forged move is refused, then Ann moves the crew to floors 3, 6 (the Hanging Ward), 7 (the Reactor) and 1,
# and each time both screens must be on the floor, and Bob's must have the move's event. Prints one line
# `RESULT {"checks": [[ok, text], ...]}` and quits.
#   godot --headless --path godot --script res://tools/host_move_client.gd -- url=ws://127.0.0.1:7420 secret=... build=...
extends SceneTree

const RoomClient = preload("res://net/room_client.gd")
const Client = preload("res://net/client.gd")
const BuildInfo = preload("res://net/build_info.gd")
const Move = preload("res://sim/move.gd")

var args := {}
var crew: Array[RoomClient] = []
var bodies := {}
var now := 0.0
var checks: Array = []

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("build"):
		BuildInfo._id = args["build"]

func _check(ok: bool, text: String) -> bool:
	checks.append([ok, text])
	print(("ok   " if ok else "FAIL ") + text)
	return ok

## Pumps both connections for up to `secs`, until `until` is true. Each running player sends frames from where the
## host last placed them.
func _pump(secs: float, until: Callable) -> bool:
	var end := now + secs
	while now < end:
		now += 0.02
		for i in crew.size():
			var rc := crew[i]
			if rc.status == "closed":
				continue
			rc.poll(now)
			if rc.client != null and rc.status == "running":
				var lf := Client.LocalFrame.new()
				lf.body = bodies.get(i, Move.Body.make(0.0, 9.3, 0, 0.0))
				var f := rc.frame(now, lf)
				if f != null and f.placed != null:
					bodies[i] = f.placed
		if until.call():
			return true
		OS.delay_msec(20)
	return false

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var url: String = args.get("url", "ws://127.0.0.1:7420")
	for n: String in ["Ann", "Bob"]:
		var rc := RoomClient.new()
		rc.connect_to(url, str(args.get("secret", "")), n)
		crew.append(rc)
		_check(await _pump_async(10.0, func() -> bool: return rc.status == "lobby" and rc.host_id != ""), "%s is in the lobby" % n)
	var ann := crew[0]
	var bob := crew[1]
	_check(await _pump_async(5.0, func() -> bool: return ann.is_host() and bob.host_id == ann.my_id), "Ann is the host")
	for rc in crew:
		rc.set_ready(true)
	var on := func() -> bool: return crew.all(func(rc: RoomClient) -> bool: return rc.status == "running" and rc.client != null and rc.client.playing and rc.client.latest != null)
	if not _check(await _pump_async(40.0, on), "the run is on for both"):
		_finish()
		return
	await _pump_async(2.0, func() -> bool: return false)
	bob._queue("m|" + JSON.stringify({"t": "moveTo", "depth": 3}))
	bob._flush(bob._now)
	_check(await _pump_async(5.0, func() -> bool: return not bob.move_refusals.is_empty()) and str(bob.move_refusals[0]["why"]) == "host", "Bob's move is refused: only the host (%s)" % [bob.move_refusals])
	for depth: int in [3, 6, 7, 1]:
		_check(ann.move_to(depth), "Ann asks for floor %d" % depth)
		var there := func() -> bool:
			return crew.all(func(rc: RoomClient) -> bool: return rc.client.local_depth == depth and int(rc.client.latest.get("depth", -1)) == depth)
		_check(await _pump_async(10.0, there), "both screens are on floor %d (%s)" % [depth, crew.map(func(rc: RoomClient) -> int: return rc.client.local_depth)])
		_check(bob.client.events.any(func(e: Dictionary) -> bool: return e.get("type") == "hostMoved" and int(e.get("depth", -1)) == depth), "Bob's screen got the move to %d" % depth)
		if depth == 6:
			_check(await _pump_async(5.0, func() -> bool: return crew.all(func(rc: RoomClient) -> bool: return rc.client.latest.has("ward"))), "both screens have the Hanging Ward")
		elif depth == 7:
			_check(await _pump_async(5.0, func() -> bool: return crew.all(func(rc: RoomClient) -> bool: return rc.client.latest.has("reactor") and not rc.client.latest.has("ward"))), "both screens have the Reactor, the Ward gone")
		await _pump_async(1.5, func() -> bool: return false)
	_check(ann.move_refusals.is_empty(), "Ann was never refused (%s)" % [ann.move_refusals])
	_check(crew.all(func(rc: RoomClient) -> bool: return rc.status == "running"), "both are still connected and in the run")
	_finish()

## _pump, a frame at a time, so the engine's own loop runs between.
func _pump_async(secs: float, until: Callable) -> bool:
	var end := now + secs
	while now < end:
		if _pump(0.1, until):
			return true
		await process_frame
	return false

func _finish() -> void:
	for rc in crew:
		if rc.status != "closed":
			rc.leave()
	print("RESULT " + JSON.stringify({"checks": checks}))
	quit(0 if checks.all(func(c: Array) -> bool: return c[0]) else 1)
