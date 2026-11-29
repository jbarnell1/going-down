# POL-B: on the Reactor, the name of the room through each door out of the turbine hall (client/station_dress.gd
# _signs, ROOM_SIGNS) stood at 2.68 m, between the steam main and the high run, so from the hall's floor it was hidden
# behind the pipe and lost under the ceiling (seen in the exported game on three seeds: the switch room's door, the
# room a crew must find when the power is cut, had no name anyone could read). It is now a plate beside the door at
# eye height. Held here, headless, on several seeds (mirrored and not):
#   1. every door from the hall into a named room has its plate beside it, saying that room's name (all but the
#      cable crawl's opening, which has no plain wall beside it and keeps its name over it);
#   2. the plate is at eye height, near the door, on the hall's side of the wall, and faces into the hall; its
#      words are cream on dark enamel (cream straight on the cream wall did not read even at eye height);
#   3. no pipe run on that wall passes across the plate.
# Looks only: nothing here is solid and no rule reads it.
extends RefCounted

const T = preload("res://tests/t.gd")
const Station = preload("res://sim/station.gd")
const Dress = preload("res://client/station_dress.gd")
const Look = preload("res://tests/test_reactor_look.gd")

static func seeds(t: T) -> Array[String]:
	var out: Array[String] = ["polb-a", "polb-b", "polb-c"]
	if t.size_key() != "quick":
		out.append_array(["polb-d", "polb-e", "polb-f", "polb-g", "polb-h"])
	return out

func test_every_door_out_of_the_hall_names_its_room_at_eye_height(t: T) -> void:
	for seed_name: String in seeds(t):
		var level := Look._level(Station.generate_station(seed_name, 7))
		var dress: Node3D = Look._dress(level)
		var sides: Array = dress.get(&"sides")
		var plates: Array = dress.get(&"door_plates")
		var segments: Array = dress.get(&"segments")
		var hall := -1
		for r: Dictionary in level.plan.rooms:
			if str(r.kind) == "hall":
				hall = int(r.id)
		var doors := 0
		for si in sides.size():
			var side: Dictionary = sides[si]
			if int(side["room"]) != hall:
				continue
			for o: Vector4 in side["openings"]:
				if o.z > 0.01 or o.w > Dress.DOOR_TOP + 0.01:
					continue
				var mid := (o.x + o.y) * 0.5
				var room: int = dress.call(&"_room_at", Dress.at_side(side, mid, 0.0, -0.6))
				if room < 0 or not Dress.ROOM_SIGNS.has(str(level.plan.rooms[room].kind)):
					continue
				var want: String = Dress.ROOM_SIGNS[str(level.plan.rooms[room].kind)]
				# The cable crawl's opening sits between the wired glass and the hall's corner: no plain wall beside
				# it, so it keeps its name over the opening (a creeping shortcut, not a room a crew must find).
				if want == "CABLE CRAWL":
					continue
				doors += 1
				var found: Dictionary = {}
				for p: Dictionary in plates:
					if int(p["side"]) == si and is_equal_approx(float(p["door"]), mid):
						found = p
				t.check(not found.is_empty(), "%s: the door to the %s has its plate beside it (%s)" % [seed_name, want, str(dress.get(&"door_plate_misses"))])
				if found.is_empty():
					continue
				t.eq(str(found["text"]), want, "%s: the plate says the room beyond" % seed_name)
				var s := float(found["s"])
				var y := float(found["y"])
				var half_w := float(found["width"]) * 0.5
				if o.w < Dress.MOUTH_TOP:
					# A crawl's mouth: just over it, clear of its top.
					t.check(y - Dress.DOOR_PLATE_HALF_H > o.w and y + Dress.DOOR_PLATE_HALF_H < 1.9 and absf(s - mid) < 0.05, "%s %s: just over the low mouth (%.2f m, top %.2f)" % [seed_name, want, y, o.w])
				else:
					t.check(y - Dress.DOOR_PLATE_HALF_H > 1.75 and y + Dress.DOOR_PLATE_HALF_H < 2.25, "%s %s: the plate is at eye height (%.2f m)" % [seed_name, want, y])
					var far := absf(s - mid)
					t.check(far > (o.y - o.x) * 0.5 + half_w and far < (o.y - o.x) * 0.5 + Dress.DOOR_PLATE_GAP + half_w + Dress.DOOR_PLATE_REACH + 0.01,
						"%s %s: beside the door, not across it, and near it (%.2f m from its middle)" % [seed_name, want, far])
				# Dark enamel behind the cream words, wider than they are, under them (not over them).
				var back: Dictionary = found.get("backing", {})
				t.check(not back.is_empty(), "%s %s: the words are on a plate" % [seed_name, want])
				if not back.is_empty():
					var ink: Color = Dress.C_SIGN
					var enamel: Color = back["color"]
					var ratio := (ink.get_luminance() + 0.05) / (enamel.get_luminance() + 0.05)
					t.check(ratio >= 4.5, "%s %s: the words stand out from their plate (%.1f to 1)" % [seed_name, want, ratio])
					t.check(float(back["w"]) > float(found["width"]) and float(back["front"]) < Dress.WALL_HALF + 0.006, "%s %s: the plate is under the words and wider" % [seed_name, want])
				for c: Dictionary in dress.get(&"clusters"):
					t.check((c["at"] as Vector3).distance_to(found["at"]) > 0.9, "%s %s: no growth over the plate" % [seed_name, want])
				# The words, drawn, face into the hall at that place.
				var label: Label3D = null
				for n: Node in dress.get_children():
					if n is Label3D and (n as Label3D).text == want.replace(" ", "\n") and (n as Label3D).position.distance_to(found["at"]) < 0.02:
						label = n
				t.check(label != null, "%s %s: the plate's words are drawn" % [seed_name, want])
				if label != null:
					t.check(label.global_transform.basis.z.dot(side["n"]) > 0.99, "%s %s: the words face into the hall" % [seed_name, want])
					t.check(label.pixel_size * float(label.font_size) >= 0.13, "%s %s: letters at least 13 cm" % [seed_name, want])
				# No pipe run on that wall crosses the plate.
				for g: Dictionary in segments:
					if int(g["side"]) != si:
						continue
					# The run's pipe and its flanges against the plate's two lines of words.
					var reach := float(g["ro"]) + 0.03
					var crosses := float(g["s0"]) < s + half_w and float(g["s1"]) > s - half_w and absf(float(g["h"]) - y) < reach + Dress.DOOR_PLATE_HALF_H
					t.check(not crosses, "%s %s: the %s run does not pass across the plate" % [seed_name, want, str(g["run"])])
		t.check(doors >= 3, "%s: the hall has its doors to named rooms (%d)" % [seed_name, doors])
		level.free()
