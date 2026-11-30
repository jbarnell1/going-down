# G1, the Recreation Room over the network (sim/recreation.gd block; net/protocol.gd "rc"; net/host.gd; net/client.gd
# rec()). The real Host and two real Clients over in-memory links with 200 ms each way, the crew at home in the prison
# with the room (the template coin in every bay). Ana stakes at bay 1 from her own client, Bo at bay 2 a moment later:
#   - both screens show the same plays, results, pays and ledger as the host;
#   - no screen shows a result before the host decided it (every snapshot carrying a play's line is stamped at or after
#     the host's recDecided), and the result is on every screen before its reveal lands;
#   - the stakes and the pays arrive in the host's wallets exactly as the ledger says.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Session = preload("res://net/session.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const HostRules = preload("res://net/host_rules.gd")
const Recreation = preload("res://sim/recreation.gd")
const TestRec = preload("res://tests/test_recreation.gd")

const STEP := 0.025
const FRAME := 0.05
const DELAY := 0.2
const IDS: Array[String] = ["p0", "p1"]
const NAMES := {"p0": "Ana", "p1": "Bo"}

## A play as plain comparable data: [id, player, bay, machine, stake, line, pay, reveal].
static func plays_of(block: Variant) -> Array:
	var out: Array = []
	if not block is Dictionary:
		return out
	for p: Array in block["plays"]:
		out.append([int(p[0]), str(p[1]), int(p[2]), str(p[3]), int(p[4]), str(p[8]), int(p[9]), snappedf(float(p[10]), 0.01)])
	return out

static func ledger_of(block: Variant) -> Array:
	var out: Array = []
	if block is Dictionary:
		for l: Array in block["ledger"]:
			out.append([int(l[0]), str(l[1]), str(l[2]), int(l[3]), int(l[4]), str(l[5]), str(l[6])])
	return out

func test_two_clients_see_the_same_result(t: T) -> void:
	var saved := Session.deck
	Session.deck = Places.FULL
	var h := TestRec.home("rec-net", {"p0": 300, "p1": 300}, ["coin", "coin", "coin"])
	var rules: HostRules = h[0]
	var home: Run.RunState = h[1]
	var net := Transport.MemoryNetwork.new("rec-net:net")
	var host := Host.new(net.connect_peer("host"), "rec-net", IDS, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
	host.state = home
	host.place_player("p0", TestRec.at_bay(0))
	host.place_player("p1", TestRec.at_bay(1))
	var clients := {}
	for id: String in IDS:
		var tr := net.connect_peer(id)
		net.set_link("host", id, Transport.LinkConfig.make(DELAY))
		net.set_link(id, "host", Transport.LinkConfig.make(DELAY))
		var c := Client.new(tr, "host", NAMES[id], 0.0)
		c.floor_deck = rules.deck
		clients[id] = c
	var g := 0.0
	var next_frame := 0.0
	var asked := {}
	var bodies := {"p0": TestRec.at_bay(0), "p1": TestRec.at_bay(1)}
	## {client id: {play id: the ht of the first snapshot showing its line}}.
	var first_seen := {"p0": {}, "p1": {}}
	var decided_at := {}
	var reveal_at := {}
	var seen_events := 0
	while g < 8.0:
		g += STEP
		net.now = g
		host.update(g)
		while seen_events < host.event_log.size():
			var le: Host.LoggedEvent = host.event_log[seen_events]
			seen_events += 1
			if str(le.e.get("type")) == "recDecided":
				decided_at[int(le.e["play"])] = float(le.e["t"])
				reveal_at[int(le.e["play"])] = float(le.e["reveal"])
		for id: String in IDS:
			var c: Client = clients[id]
			c.receive(g)
			var rb: Variant = c.rec()
			if rb is Dictionary and c.latest != null:
				for p: Array in rb["plays"]:
					if str(p[8]) != "" and not (first_seen[id] as Dictionary).has(int(p[0])):
						first_seen[id][int(p[0])] = float(c.latest["ht"])
		if g >= next_frame:
			next_frame += FRAME
			for id: String in IDS:
				var c: Client = clients[id]
				var lf := Client.LocalFrame.new()
				lf.body = bodies[id]
				var wants := (id == "p0" and g > 1.0) or (id == "p1" and g > 1.6)
				if wants and not asked.has(id) and c.rec() is Dictionary:
					lf.inv_op = "stake"
					lf.inv_arg = 10 if id == "p0" else 5
					asked[id] = g
				var f := c.frame(g, lf)
				if f.placed != null:
					bodies[id] = f.placed
	Session.deck = saved
	var want: Variant = Recreation.block(host.state)
	t.eq(decided_at.size(), 2, "both stakes were taken and decided on the host (%s)" % str(decided_at))
	t.eq(ledger_of(want).size(), 2, "both settled into the ledger")
	for id: String in IDS:
		var c: Client = clients[id]
		t.eq(ledger_of(c.rec()), ledger_of(want), "%s's screen has the host's ledger" % NAMES[id])
		t.eq(plays_of(c.rec()), plays_of(want), "%s's screen has the host's plays" % NAMES[id])
		for pid: int in decided_at:
			var seen: Variant = (first_seen[id] as Dictionary).get(pid)
			t.check(seen != null and float(seen) >= float(decided_at[pid]) - 1e-6, "%s first sees play %d's result in a snapshot of host time %s, not before the host decided it at %.2f" % [NAMES[id], pid, str(seen), decided_at[pid]])
			t.check(seen != null and float(seen) <= float(reveal_at[pid]), "%s has play %d's result before its reveal lands (%.2f)" % [NAMES[id], pid, reveal_at[pid]])
	var l := ledger_of(want)
	for row: Array in l:
		var id := str(row[1])
		t.eq(TestRec.credits(host.state, id), 300 - int(row[3]) + int(row[4]), "%s's wallet on the host: 300 less the stake plus the pay" % NAMES[id])
	var a := Recreation.award_from(want["ledger"]) if want is Dictionary else {}
	t.note("plays %s; first seen %s; award %s" % [str(plays_of(want)), str(first_seen), str(a)])
