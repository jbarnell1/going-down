# RC1, purchases go into the cabinet (sim/run.gd the shop's "buy", Run.with_shop_cabinet; net/host_rules.gd
# shop_cabinet). The owner, 11 Dec: "I bought speed from the store, it was not there when I woke up the next day".
# Checked:
#   1. a purchase with room in the buyer's cabinet goes into it, not the hands ("bought" says "cabinet"), and is still
#      there after the night, ready to be taken out in the morning;
#   2. a full cabinet: the purchase goes into the hands ("hands"); full hands too: refused "full", nothing moved;
#   3. money is never made or lost, and every purchase is one item, in the cabinet or the hands (random rounds);
#   4. off, nothing changes: the purchase goes into the hands, the event is as before, the cabinet untouched;
#   5. the shop card (client/shop_view.gd) says where my purchase went, from the host's own event, in three words, inside
#      the card; another player's purchase and a purchase with the flag off leave the line about the night;
#   6. RC1b: with the flag's word in the shop block, no line before a purchase; without it, the line about the night.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Shop = preload("res://sim/shop.gd")
const Inventory = preload("res://sim/inventory.gd")
const Rng = preload("res://sim/rng.gd")
const PropCabinet = preload("res://tests/prop_cabinet.gd")
const PropShop = preload("res://tests/prop_shop.gd")
const ShopView = preload("res://client/shop_view.gd")
const Host = preload("res://net/host.gd")
const Protocol = preload("res://net/protocol.gd")

static func cab_count(s: Run.RunState, id: String) -> int:
	var n := 0
	for slot: Array in Shop.cabinet_of((s.shop_state as Shop.ShopState).cabinets, id):
		n += int(slot[1])
	return n

static func hand_count(s: Run.RunState, id: String) -> int:
	var n := 0
	var b := Inventory.bag_of(s.bags, id)
	for k in Inventory.SLOTS:
		n += b.count(k)
	return n

static func with_cabinet(s0: Run.RunState, id: String, items: Array) -> Run.RunState:
	var s := s0.copy()
	var sh := (s.shop_state as Shop.ShopState).copy()
	var cabs := sh.cabinets.duplicate()
	var c := Shop.empty_cabinet()
	for k in items.size():
		c[k] = [str(items[k]), 1]
	cabs[id] = c
	sh.cabinets = cabs
	s.shop_state = sh
	return s

static func buy(s: Run.RunState, item: String) -> Run.RunStep:
	return PropCabinet.tick(s, {"p0": PropShop.window(s, 1)}, {"p0": ["buy", Shop.ITEMS.find(item)]})

static func home(on: bool, seed := "rc1-cab") -> Run.RunState:
	var ids := PropCabinet.ids_of(2)
	var s := PropCabinet.home_run(seed, ids)
	s = PropShop.with_credits(PropCabinet.with_bags(s, {"p0": [], "p1": []}), {"p0": 1000, "p1": 1000})
	return Run.with_shop_cabinet(s) if on else s

func test_a_purchase_goes_into_the_cabinet_and_stays(t: T) -> void:
	var s := home(true)
	t.check(Run.at_home(s) and s.shop and s.shop_cabinet, "home with the shop and the flag")
	var r := buy(s, "speed")
	var b := PropCabinet.of_type(r.events, "bought")
	t.check(b.size() == 1 and str(b[0].get("to", "")) == "cabinet", "bought, into the cabinet (%s)" % str(b))
	t.eq(cab_count(r.state, "p0"), 1, "the cabinet holds it")
	t.eq(hand_count(r.state, "p0"), 0, "the hands do not")
	t.eq(PropShop.credits_of(r.state, "p0"), 1000 - Shop.price(r.state.tuning, "speed"), "its price left the wallet")
	var night: Array = PropCabinet.sleep_all(r.state, "wokeUp")
	var m: Run.RunState = night[0]
	t.check(not PropCabinet.of_type(night[1], "wokeUp").is_empty(), "the night passed and the crew woke in the cells")
	var cab := Shop.cabinet_of((m.shop_state as Shop.ShopState).cabinets, "p0")
	t.eq([str(cab[0][0]), int(cab[0][1])], ["speed", 1], "the speed juice is in the cabinet in the morning")
	var k := 0
	var f := PropCabinet.tick(m, {"p0": PropCabinet.cab_body(m, PropCabinet.ids_of(2), "p0")}, {"p0": ["fetch", k]})
	t.eq(PropCabinet.of_type(f.events, "fetched").size(), 1, "and is taken out in the morning")
	t.eq(Inventory.bag_of(f.state.bags, "p0").item(0), "speed", "into the hand, for the day")

func test_a_full_cabinet_puts_it_in_the_hands(t: T) -> void:
	var full := with_cabinet(home(true), "p0", ["marker", "glow", "flash", "toy", "salts", "marker"])
	var r := buy(full, "speed")
	var b := PropCabinet.of_type(r.events, "bought")
	t.check(b.size() == 1 and str(b[0].get("to", "")) == "hands", "a full cabinet: bought into the hands (%s)" % str(b))
	t.eq(cab_count(r.state, "p0"), 6, "the cabinet unchanged")
	t.eq(Inventory.bag_of(r.state.bags, "p0").item(0), "speed", "the speed juice in the hand")
	# Hands full too.
	var both := PropCabinet.with_bags(full, {"p0": [["glow", 1], ["glow", 1], ["glow", 1], ["glow", 1]]})
	var x := buy(both, "speed")
	var ref := PropCabinet.of_type(x.events, "invRefused")
	t.check(PropCabinet.of_type(x.events, "bought").is_empty() and ref.size() == 1 and str(ref[0]["why"]) == "full", "nowhere to put it: refused \"full\" (%s)" % str(ref))
	t.eq(PropShop.credits_of(x.state, "p0"), 1000, "and nothing paid")

func test_money_and_items(t: T) -> void:
	var rng := Rng.make_rng("rc1-cab-money")
	var bad := 0
	var to_cab := 0
	var to_hands := 0
	for round_n in 8:
		var s := home(true, "rc1-cab-money")
		var start := rng.int_in(0, 900)
		s = PropShop.with_credits(s, {"p0": start, "p1": 0})
		var paid := 0
		var got := 0
		for _k in 14:
			var r := buy(s, Shop.ITEMS[rng.int_in(0, Shop.ITEMS.size() - 1)])
			for e: Dictionary in PropCabinet.of_type(r.events, "bought"):
				paid += int(e["price"])
				got += 1
				if str(e.get("to", "")) == "cabinet":
					to_cab += 1
				else:
					to_hands += 1
			s = r.state
		if PropShop.credits_of(s, "p0") + paid != start or cab_count(s, "p0") + hand_count(s, "p0") != got:
			bad += 1
			t.check(false, "round %d: started %d, paid %d, holds %d; bought %d, cabinet %d, hands %d" % [round_n, start, paid, PropShop.credits_of(s, "p0"), got, cab_count(s, "p0"), hand_count(s, "p0")])
	t.eq(bad, 0, "credits + paid constant, every purchase one item in the cabinet or the hands")
	t.check(to_cab > 5 and to_hands > 0, "both happened (%d into cabinets, %d into hands once they were full)" % [to_cab, to_hands])

func test_off_changes_nothing(t: T) -> void:
	var s := home(false)
	t.check(not s.shop_cabinet, "off")
	var r := buy(s, "speed")
	var b := PropCabinet.of_type(r.events, "bought")
	t.check(b.size() == 1 and not b[0].has("to"), "bought, the event as before (%s)" % str(b))
	t.eq(Inventory.bag_of(r.state.bags, "p0").item(0), "speed", "into the hand")
	t.eq(cab_count(r.state, "p0"), 0, "the cabinet untouched")
	var full := PropCabinet.with_bags(s, {"p0": [["glow", 1], ["glow", 1], ["glow", 1], ["glow", 1]]})
	var x := buy(full, "speed")
	var ref := PropCabinet.of_type(x.events, "invRefused")
	t.check(ref.size() == 1 and str(ref[0]["why"]) == "full", "full hands with an empty cabinet: refused \"full\", as before")

func test_the_card_says_where_it_went(t: T) -> void:
	var cases: Array = [
		[buy(home(true), "speed"), "p0", "SPEED JUICE: IN YOUR CABINET"],
		[buy(with_cabinet(home(true), "p0", ["marker", "glow", "flash", "toy", "salts", "marker"]), "speed"), "p0", "SPEED JUICE: IN YOUR HANDS"],
		[buy(home(true), "speed"), "p1", ""],
		[buy(home(false), "speed"), "p0", ""],
	]
	for c: Array in cases:
		var r: Run.RunStep = c[0]
		var v := ShopView.new()
		v.open = true
		v.on_events(JSON.parse_string(JSON.stringify(r.events)), str(c[1]), 0)
		t.eq(v.where, str(c[2]), "as %s: the card says \"%s\"" % [str(c[1]), str(c[2])])
		t.eq(v.describe().get("where"), str(c[2]), "and the state says so")
		if str(c[2]) != "":
			t.check(str(c[2]).split(": ")[1].split(" ").size() <= 3, "where it went in three words or fewer")
		v.close()
		t.eq(v.where, "", "closing the card puts back the line about the night")
		v.free()

## RC1b, the judge's third should: with purchases into the cabinet on (the shop block's "cabinet"), the card asks
## nothing of the player before a purchase (the owner asked for less text); after one it says where it went; off, the
## line about the night as before.
static func _shop_block(cabinet: Variant) -> Dictionary:
	var b := {"credits": [{"playerId": "p0", "credits": 100}], "cabinets": [], "glows": [], "toys": [], "timers": [], "wake": -1.0}
	if cabinet != null:
		b["cabinet"] = cabinet
	return b

func test_the_card_before_a_purchase(t: T) -> void:
	for c: Array in [[true, ""], [false, ShopView.KEEP_LINE], [null, ShopView.KEEP_LINE]]:
		var v := ShopView.new()
		v.open = true
		v.update(_shop_block(c[0]), "p0", null, 0.0)
		t.eq(v.cabinet, c[0] == true, "the block's cabinet word (%s) is read" % str(c[0]))
		t.eq(str(v.top_line()[0]), str(c[1]), "cabinet %s: before a purchase the card says \"%s\"" % [str(c[0]), str(c[1])])
		t.eq(v.describe().get("topLine"), str(c[1]), "and the state says so")
		v.on_events(JSON.parse_string(JSON.stringify(buy(home(true), "speed").events)), "p0", 0)
		t.eq(str(v.top_line()[0]), "SPEED JUICE: IN YOUR CABINET", "after one, where it went")
		v.update(_shop_block(c[0]), "p0", null, 0.0)
		t.eq(str(v.top_line()[0]), "SPEED JUICE: IN YOUR CABINET", "and it stays while the card is open")
		v.close()
		t.eq(str(v.top_line()[0]), str(c[1]), "closed: back to the line before a purchase")
		v.free()
	# The card draws its line from top_line: the line about the night only when top_line gives it.
	var src := FileAccess.get_file_as_string("res://client/shop_view.gd")
	t.check(src.contains("var top := str(top_line()[0])") and src.contains("elif top == KEEP_LINE:\n\t\tPixelFont.draw_shadowed(self, KEEP_LINE"), "the card draws what top_line says")

## The host tells the client, so the card knows before a purchase: one more element on the wire, and only with the flag.
func test_the_card_is_told_over_the_wire(t: T) -> void:
	for on: bool in [true, false]:
		var wire: Variant = JSON.parse_string(JSON.stringify(Protocol.enc_shop(Host.shop_block(home(on)))))
		t.eq((wire as Array).size(), 7 if on else 6, "cabinet %s: the block's length" % on)
		var c := Protocol._V.new()
		var got := Protocol.dec_shop(c, wire)
		t.check(not c.bad, "cabinet %s: the block is read" % on)
		t.eq(got.get("cabinet"), true if on else null, "cabinet %s: the flag as the client has it" % on)
		var v := ShopView.new()
		v.open = true
		v.update(got, "p0", null, 0.0)
		t.eq(str(v.top_line()[0]), "" if on else ShopView.KEEP_LINE, "cabinet %s: the card before a purchase" % on)
		v.free()
	var bad := Protocol._V.new()
	var w := Protocol.enc_shop(Host.shop_block(home(true)))
	w[6] = 2
	Protocol.dec_shop(bad, w)
	t.check(bad.bad, "any other word there is refused")

## Every item's line, either way, fits the card (inside its 6-pixel margins, as the line about the night does).
func test_every_where_line_fits_the_card(t: T) -> void:
	for item: String in Shop.ITEMS:
		for to: String in ["cabinet", "hands"]:
			var line := ShopView.where_line(item, to)
			t.check(line.ends_with(": " + str(ShopView.WHERE[to])) and not line.begins_with("A "), "%s: the item, then where (%s)" % [item, line])
			t.check(PixelFont.width(line) + 12 <= ShopView.CARD_WIDTH, "%s fits the card (%d of %d)" % [line, PixelFont.width(line) + 12, int(ShopView.CARD_WIDTH)])
