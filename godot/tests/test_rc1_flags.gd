# RC1's three run flags (net/host_rules.gd rec_pct_, resume_floors_, shop_cabinet_; sim/run.gd "RC1"). Checked:
#   1. they are HostRules._init's three parameters after OC1's clinic_once_, in the agreed order (SK1's with_skeletons_ follows);
#   2. each is off by default and off in a run made as before; each is on only with what it changes (rec_pct with the
#      Recreation Room and the day loop, resume_floors with the day loop, shop_cabinet with the shop); copy() keeps it;
#   3. the game's rooms pass all three, after clinic_once, and `rec_pct=0`, `resume_floors=0`, `shop_cabinet=0`
#      switch them off.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const HostRules = preload("res://net/host_rules.gd")
const PropCycles = preload("res://tests/prop_cycles.gd")

const NEW: Array[String] = ["rec_pct_", "resume_floors_", "shop_cabinet_"]

static func init_names() -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				out.append(str(a["name"]))
	return out

static func ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

func test_the_tail(t: T) -> void:
	var names := init_names()
	t.eq(names.slice(names.size() - 16), ["clinic_once_", "rec_pct_", "resume_floors_", "shop_cabinet_", "with_skeletons_", "gone_mark_", "with_annex2_", "deep_pay_", "chase_share_", "assignments_", "rigger_near_", "nerve_recovery_", "solo_desk_", "solo_calm_", "resident_bursts_", "alone_ring_"] as Array[String], "RC1's three come after OC1's clinic_once_, then only SK1's with_skeletons_, NF1's gone_mark_ SK3's with_annex2_, PY4's two, BC1's assignments_, AV7C's rigger_near_ and NERVE3's nerve_recovery_ (then DESK6's solo_desk_)")

func test_off_by_default_and_gated(t: T) -> void:
	var plain := HostRules.new(true, 1, Places.FULL, true)
	t.check(not plain.rec_pct and not plain.resume_floors and not plain.shop_cabinet, "HostRules: all three off unless asked")
	var s0 := Run.create_run("rc1", ids(2))
	t.check(not s0.rec_pct and not s0.resume_floors and not s0.shop_cabinet and s0.deepest_done == 0, "a run made as before: off, nothing finished")
	# Asked for alone: each needs what it changes.
	var alone := PropCycles.rules_with(1, NEW)
	t.check(not alone.rec_pct and not alone.resume_floors and not alone.shop_cabinet, "asked for without the room, the day loop or the shop: off")
	var with_new: Array[String] = ["days_", "recreation_", "inventory_", "shop_"]
	with_new.append_array(NEW)
	var on := PropCycles.rules_with(1, with_new)
	t.check(on.rec_pct and on.resume_floors and on.shop_cabinet, "asked for with them: on")
	var s := on.prepare(Run.create_run("rc1", ids(2), on.deck))
	t.check(s.rec_pct and s.resume_floors and s.shop_cabinet, "the prepared run has all three")
	var others := PropCycles.rules_with(1, ["days_", "recreation_", "inventory_", "shop_"] as Array[String])
	var so := others.prepare(Run.create_run("rc1", ids(2), others.deck))
	t.check(not so.rec_pct and not so.resume_floors and not so.shop_cabinet, "the same rules without them: off")
	var c := Run.with_shop_cabinet(Run.with_rec_pct(Run.with_resume_floors(Run.create_run("rc1", ids(2)))))
	c.deepest_done = 5
	var cc := c.copy()
	t.check(cc.rec_pct and cc.resume_floors and cc.shop_cabinet and cc.deepest_done == 5, "copy() keeps the flags and the deepest finished floor")

func test_the_rooms_ask_for_them(t: T) -> void:
	for pair: Array in [["rec_pct", HostRules.rec_pct_by_arg], ["resume_floors", HostRules.resume_floors_by_arg], ["shop_cabinet", HostRules.shop_cabinet_by_arg]]:
		var by_arg: Callable = pair[1]
		t.check(bool(by_arg.call()), "no %s=0 on this command line: the rooms ask for it" % pair[0])
		HostRules.test_off = [str(pair[0])] as Array[String]
		t.check(not bool(by_arg.call()), "%s=0: off" % pair[0])
		HostRules.test_off = [] as Array[String]
	for f: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		var src := FileAccess.get_file_as_string(f)
		var a := src.find("HostRules.clinic_once_by_arg()")
		var b := src.find("HostRules.rec_pct_by_arg()")
		var c := src.find("HostRules.resume_floors_by_arg()")
		var d := src.find("HostRules.shop_cabinet_by_arg()")
		var e := src.find("HostRules.skeletons_%sby_arg()," % ("alone_" if f.ends_with("local_room.gd") else ""))
		var g := src.find("HostRules.gone_mark_by_arg(),")
		var h := src.find("HostRules.annex2_%sby_arg()," % ("alone_" if f.ends_with("local_room.gd") else ""))
		t.check(a > 0 and a < b and b < c and c < d and d < e and e < g and g < h, "%s passes the three after clinic_once, in order, then SK1's skeletons, then NF1's gone_mark, then SK3's annex2" % f)
