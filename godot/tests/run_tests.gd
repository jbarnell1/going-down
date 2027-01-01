# Runs every test: one line per test, then a summary. Exit code 0 only if all pass.
#   godot --headless --path godot --script res://tests/run_tests.gd
#   godot --headless --path godot --script res://tests/run_tests.gd -- ref_rng prop_clinic   (only these files)
#   godot --headless --path godot --script res://tests/run_tests.gd -- --full                (full-size property runs)
#   godot --headless --path godot --script res://tests/run_tests.gd -- --quick               (about a minute: first seeds only)
#   ... -- --port-base=N   the first of the ports this engine's socket tests may open (tests/test_ports.gd);
#       tools/godot.mjs test passes one to every engine it starts, and splits the files over several with --shards=
#   godot --headless --path godot --script res://tests/run_tests.gd -- --golden [files] [--full]
#       records the goldens instead of comparing (npm run godot:golden: see tests/README.md); never
#       part of a test run. ref_* and test_jsmath run at the default size, prop_* at the quick and the
#       default sizes; with --full only the full property sizes are recorded.
# A test file is a script under tests/ whose methods named test_* take one argument, the T
# context (tests/t.gd). Any engine or script error while a test runs (a failed call, a push_error
# from the rules, a script that does not compile) fails that test.
extends SceneTree

const T = preload("res://tests/t.gd")
const Golden = preload("res://tests/golden.gd")

const FILES: Array[String] = [
	"test_scripts_load", "test_export_data", "test_jsmath", "ref_rng", "ref_floors", "ref_move", "ref_sight", "ref_entity", "ref_instrument", "ref_run", "ref_bots", "ref_bridge", "ref_net",
	"prop_stamina", "prop_clinic", "prop_skeletons", "prop_entity", "prop_instrument", "prop_run", "prop_blackout", "prop_net",
	"prop_lift", "prop_annex", "prop_annex_layouts", "prop_prison", "prop_notes", "prop_marks", "test_marks_view", "test_annex_notes_view", "prop_upgrades", "prop_report", "prop_day", "prop_save", "prop_profiles", "prop_face_net",
	"prop_playroom", "prop_seek", "prop_places", "prop_temp", "prop_day_net", "prop_count_run", "prop_door_shadow", "prop_count_net", "prop_quota_net", "prop_marks_net",
	"prop_downs", "prop_down_view", "prop_watchers", "prop_relocate", "prop_hides", "prop_owner_0833", "prop_lonely", "prop_annex_drag", "prop_playroom_tuned", "prop_minder_hunt", "prop_minder_hunt_view", "test_minder_v2","prop_party_table",
	"prop_settings", "prop_settings_net", "prop_tenant", "prop_hints", "prop_tapes", "prop_telemetry", "prop_day_view", "prop_furniture", "prop_ready", "prop_ready_screen", "test_local_bots", "test_whole_runs", "test_solo_diagnostics",
	"prop_orientation", "test_orientation_signs", "prop_flare", "prop_lamp", "prop_nerve", "prop_shaken", "prop_nerve_carton", "prop_nerve_recovery", "test_nerve_recovery_view",
	"test_start_layout",
	"prop_hearing", "prop_arboretum", "test_arboretum_dress", "prop_garden_cones", "prop_garden_search", "test_garden_blackout", "test_garden_recordings", "test_keeper_warning", "test_keeper_figure", "prop_ward_net",
	"test_data_check",
	"test_hide_inside",
	"prop_brightness", "prop_brightness_curve",
	"prop_findables", "prop_badge_search", "prop_search", "prop_search_view", "test_findables_data",
	"prop_inventory", "prop_inventory_net",
	"test_crew_motion", "test_orderly_motion", "test_orderly_bent", "test_orderly_near_walls", "test_orderly_hands_and_doors", "test_temp_animation", "test_temp_motion",
	"test_temp_v2",
	"prop_furniture_layout",
	"prop_resident_navigation", "test_floor_materials", "test_action_sfx", "test_shaken_breath", "test_trolley_sound", "test_trolley_creak", "test_sfx_ear", "prop_host_playtest", "test_host_tools",
	"test_playroom_look",
	"test_playroom_models",
	"prop_cabinet", "prop_shop", "prop_shop_net", "prop_deep_pockets", "prop_second_wind", "prop_soft_shoes", "prop_quick_fingers", "prop_long_burn", "prop_field_dressing", "prop_steady_gaze", "prop_throwing_arm", "test_reactor",
	"prop_late_floors",
	"test_floor_entry",
	"prop_second_orderly",
	"prop_cycles",
	"prop_pressures",
	"test_pressure_board",
	"prop_orderly_fix",
	"test_cycle_entry",
	"prop_station",
	"prop_station_crews",
	"test_engine_solid",
	"test_ward_exit",
	"test_ward_look",
	"test_ward_native",
	"test_ward_kit",
	"test_station_look",
	"prop_ward_walk_net",
	"prop_ward_same",
	"test_ward_rigger",
	"test_rigger_grab",
	"test_clear_view",
	"prop_ward_reach",
	"test_station_view",
	"test_crew_rise",
	"test_crew_near",
	# BENCH1 the tool that plays whole evenings
	"test_evening_ways", "test_evening_kit",
	"test_floor_media",
	"test_rigger_v2",
	"test_rigger_look",
	"test_rigger_posts",
	"test_rigger_legs",
	"prop_rigger_graph",
	"test_rigger_graph_steps",
	"prop_rigger_roam",
	# AV7C: he must be close before he grabs out of doors.
	"prop_rigger_near", "test_rigger_near_view",
	"prop_rigger_quota",
	"test_orderly_v2",
	"test_ward_route",
	"test_late_archive",
	"test_figures",
	"prop_late_admit",
	"prop_leave_net",
	"prop_drop_save",
	"test_host_texts",
	"prop_drop_net",
	"prop_every_number",
	"prop_gone",
	"prop_crew_left",
	"prop_stair_edge",
	"prop_host_start_on",
	"test_prison_deck",
	"prop_prison_film",
	"test_intercom",
	"test_crew_watch",
	"test_test_ports",
	"prop_ward_call",
	"test_ward_web_view",
	"test_music",
	"test_announcer_voice",
	"test_esc_card",
	"test_esc_menu",
	"test_settings_tabs",
	"prop_ward_layout",
	"prop_ward_lift_clear",
	"prop_all_aboard",
	"prop_door_time",
	"prop_clinic_once",
	"prop_hop",
	"prop_fall",
	"prop_fall_net",
	"prop_fall_claim",
	"prop_ward_switch_lip",
	"test_ward_route_storey",
	"test_ward_route_creep",
	"prop_struggle",
	"prop_struggle_ends",
	"prop_web_voice",
	"prop_ward_homes",
	"prop_ward_home_clear",
	"prop_ward_arm_guides",
	"prop_ward_hides",
	"prop_ward_put_down",
	"prop_ward_hide_race",
	"prop_hide_refused",
	"prop_ward_hide_walls",
	"prop_ward_hide_aboard",
	"test_ward_homes_view",
	"test_ward_lamps",
	"prop_ward_homes_dress",
	"test_ward_dress",
	"test_ward_skin", "test_resident_bursts", "test_struggle_lock", "test_temp_pace",
	"prop_minder_calm",
	"prop_down_ring", "prop_alone_ring",
	"prop_pn_fixes",
	"test_annex_lookalikes",
	"prop_last_stand",
	"test_wipe_scene",
	"test_caught_scene",
	"test_reel_counts",
	"prop_deal",
	"prop_split",
	"test_split_view",
	"prop_economy_fix",
	"test_reactor_look", "test_perf_budgets",
	"prop_voice_off",
	"prop_voice_noise",
	"prop_voice_residents",
	"test_voice_wire",
	"test_mic_meter",
	"test_hush",
	"test_light_pairs",
	"test_lamp_beam",
	"test_lamp_steady",
	"test_load_cover",
	"test_arboretum_light",
	"test_menu_over_hud",
	"test_hud_quiet",
	"test_mic_shown",
	"test_own_noise",
	"test_voice_batch",
	"test_lift_look",
	"test_door_frames",
	"test_clinic_ceiling",
	"test_annex_dress",
	"test_annex_floor_dress",
	"test_annex_shade",
	"test_annex_sag",
	"test_playroom_floor_dress",
	"test_arboretum_floor_dress",
	"test_station_floor_dress",
	"test_station_models",
	"test_ward_floor_dress",
	"prop_ward_stairs",
	"test_clinic_dress",
	"test_clinic_floor_dress",
	"test_clinic_shade",
	"test_wear",  # WEAR1
	"test_wear_resident_a",  # WEAR5
	"test_wear_deep",  # WEAR4
	"test_wear_places",  # WEAR3
	"test_prison_dress",
	"test_prison_models",
	"test_garden_models",
	"test_prison_floor_dress",
	"test_clinic_walls",
	"test_playroom_dress",
	"test_station_rooms",
	# DG0: the dangers. Kinds add their test file only between their own markers.
	"test_wear_resident_b",  # WEAR6
	"test_one_start",  # PAD1
	"test_dangers_base",
	"test_dangers_net",
	"test_dangers_dark",  # DG0D
	"test_dangers_round4",  # DG0R4
	# DANGER badge_doors
	"test_danger_badge_doors",
	# END badge_doors
	# DANGER failing_lights
	"test_danger_failing_lights",
	# END failing_lights
	# DANGER grabber
	"test_danger_grabber",
	# END grabber
	# DANGER gusts
	"test_danger_gusts",
	# END gusts
	# PZ1 lens_lock
	"prop_lens_lock", "test_danger_lens_lock", "test_lens_lock_view",
	# END lens_lock
	# PZ2 breakers
	"prop_breakers", "test_danger_breakers", "test_breakers_view",
	# END breakers
	# PZ3 standpipes
	"prop_standpipes", "test_danger_standpipes", "test_standpipes_view",
	# END standpipes
	# PZ4 counterweight
	"prop_counterweight", "test_danger_counterweight", "test_counterweight_view",
	# END counterweight
	# PZ5 playthings
	"prop_playthings", "test_danger_playthings", "test_playthings_view",
	# MP1 track_gap, the Playroom's required job
	"prop_track_gap", "test_danger_track_gap", "test_track_gap_view",
	# END playthings
	# BC1 bed_count, the first required job
	"prop_bed_count", "test_danger_bed_count", "test_bed_count_view",
	# END bed_count
	# AX1 signatures, the Annex's required job
	"prop_signatures", "prop_solo_desk", "test_danger_signatures", "test_signatures_view", "test_sign_link", "test_former_marks",
	# WA1 wrong_address, the Hanging Ward's required job
	"prop_wrong_address", "test_danger_wrong_address", "test_wrong_address_view", "test_ward_button",
	# BL1 borrowed_light, the Reactor's required job
	"prop_borrowed_light", "test_danger_borrowed_light", "test_borrowed_light_view",
	# WALL1: no puzzle is worked through a wall
	"prop_reach",
	# SPD1: hides, badge doors and messages worked out faster, to the same end
	"prop_same_faster",
	# SPD2: the floors and the Ward made ahead and faster, to the same end
	"prop_ward_faster",
	# DANGER roost
	"test_danger_roost",
	# END roost
	# RT1 trunk_tags, the Arboretum's required job
	"prop_trunk_tags", "test_danger_trunk_tags", "test_trunk_tags_view",
	# END trunk_tags
	# DANGER snare
	"test_danger_snare",
	# END snare
	# DANGER steam
	"test_danger_steam",
	# END steam
	# DANGER test_tile
	"test_danger_test_tile",
	# END test_tile
	# DANGER trapdoor
	"test_danger_trapdoor",
	"test_danger_trapdoor_net",
	# END trapdoor
	# DANGER waking_toys
	"test_danger_waking_toys",
	# END waking_toys
	# SND1 the five puzzles' sounds, measured
	"test_puzzle_sounds",
	"test_station_walls",
	"prop_eye", "prop_call_odds",
	"test_cameras",
	"test_esc_resume",
	"test_ward_openings",
	"prop_host_move",
	"prop_deal_read", "test_one_voice", "test_listen_waits",
	"prop_minder_instr",
	"prop_floor_pay",
	"prop_fair_pay",
	"prop_deep_pay", "prop_solo_tools", "prop_chase_share",
	"test_pola_looks",
	"test_clinic_models",
	"test_annex_models",
	"test_ward_names",
	"test_station_signs",
	"test_wall_words",
	"test_said_once", "test_car_joke",
	"test_stale_lines",
	"test_caption_band",
	"test_tag_clear",
	"test_arrival_facing",
	# G1: the Recreation Room's base, then one block per machine (CONTRACT.md section 1).
	"test_recreation", "test_recreation_net", "test_recreation_view", "test_recreation_fixes",
	# MACHINE payroll
	"test_rec_payroll",
	# END payroll
	# MACHINE twenty_one
	"test_rec_twenty_one",
	# END twenty_one
	# MACHINE wheel
	"test_rec_wheel",
	# END wheel
	# MACHINE hoist
	"test_rec_hoist",
	"test_rec_models",
	# END hoist
	"prop_terminal",
	"prop_contract_rates",
	"test_terminal_view", "test_text_cuts",
	# RC1: percentage stakes, next-floor mornings, purchases into the cabinet.
	"test_rc1_flags", "test_rec_pct", "prop_resume_floors", "prop_shop_cabinet",
	# POL2: the real game screen for real frames on every sandbox floor.
	"test_main_frames",
	# POL3: the runner itself (no double in this list; no camera left current from one test to the next).
	"test_runner_hygiene",
	# PN1: the owner's playtest notes of 11 Dec (a reopened note not covered; what the night clears is said).
	"test_note_reader_fit", "test_overnight_line",
	# SM1: smoother frames (the pixel font's cached runs draw exactly what they drew; the warm-up covers the dark).
	"test_pixel_font_runs",
	# UX1: a brand-new player's first five minutes (arrival facing, one-time key prompts, goal lines, fits at 640x360).
	"test_new_player",
	"test_first_night_lines",
	"test_line_moments",
	"test_warm_floor",
	# SPD3: a floor made on the ride, a little a frame, is the very floor made in one go; dropped, nothing of it is left.
	"test_build_ahead", "test_residents_ahead",
]

## Counts every error the engine reports (GDScript has no exceptions to catch).
class ErrorCounter extends Logger:
	var count := 0
	var first := ""
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		count += 1
		if first.is_empty():
			first = "%s (%s:%d %s)" % [rationale if not rationale.is_empty() else code, file, line, function]
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> String:
		mutex.lock()
		var out := "" if count == 0 else "%d engine/script error(s), first: %s" % [count, first]
		count = 0
		first = ""
		mutex.unlock()
		return out

## POL3: makes no camera current in the root viewport (one a test left current, still in the tree); how many it cleared.
static func clear_cameras(tree: SceneTree) -> int:
	var n := 0
	var vp := tree.root as Viewport
	while vp.get_camera_3d() != null and n < 64:
		vp.get_camera_3d().clear_current(false)
		n += 1
	return n

func _init() -> void:
	# Animation and skeleton tests attach real scenes to this tree.
	_run.call_deferred()

func _run() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var args := OS.get_cmdline_user_args()
	var full := args.has("--full")
	var quick := args.has("--quick") and not full
	var recording := args.has("--golden")
	Golden.recording = recording
	if recording:
		print("RECORDING GOLDENS (npm run godot:golden): results are written to tests/golden/, nothing is compared")
		print("  sizes: %s" % ("the FULL property sizes only (properties.json key full)" if full else "ref_* and test_jsmath at the default size; prop_* at the quick and default sizes (properties.json keys quick, sub, clinic, clinicQuick)"))
	elif quick:
		print("quick set: every test file, first seeds only (the default run is the full check)")
	var only: Array[String] = []
	for a in args:
		if not a.begins_with("--"):
			only.append(a)
	for a in only:
		if not FILES.has(a):
			print("FAIL  %s  (no such test file; the files are: %s)" % [a, ", ".join(FILES)])
			OS.remove_logger(errors)
			quit(1)
			return
	var passed := 0
	var failed := 0
	var engine_errors := 0
	var t_start := Time.get_ticks_msec()
	for name in FILES:
		if not only.is_empty() and not only.has(name):
			continue
		# The runs of this file: [quick, full] pairs.
		var passes: Array = [[quick, full]]
		if recording:
			if name.begins_with("prop_"):
				passes = [[false, true]] if full else [[true, false], [false, false]]
			else:
				passes = [] if full else [[false, false]]
		for pass_: Array in passes:
			errors.take()
			var path := "res://tests/%s.gd" % name
			var script: GDScript = load(path)
			var load_errors := errors.take()
			if script == null or not script.can_instantiate() or not load_errors.is_empty():
				print("FAIL  %s  (does not load: %s)" % [name, load_errors])
				failed += 1
				engine_errors += 1
				continue
			var suite: Object = script.new()
			var methods: Array[String] = []
			for m: Dictionary in script.get_script_method_list():
				var mname: String = m["name"]
				if mname.begins_with("test_") and not methods.has(mname):
					methods.append(mname)
			for mname in methods:
				var t := T.new()
				t.quick = pass_[0]
				t.full = pass_[1]
				var t0 := Time.get_ticks_msec()
				suite.call(mname, t)
				var ms := Time.get_ticks_msec() - t0
				# POL3: a camera a test left current would be the next test's ear and eye (twice it muffled a later
				# test's sounds as if behind a wall): none is carried over.
				clear_cameras(self)
				var errs := errors.take()
				if not errs.is_empty():
					t.failures.append(errs)
					engine_errors += 1
				var label := "%s.%s" % [name, mname.substr(5)]
				if recording and name.begins_with("prop_"):
					label += " [%s]" % t.size_key()
				if t.failures.is_empty():
					passed += 1
					print("%s  %s  (%.1f s)" % ["REC " if recording else "PASS", label, ms / 1000.0])
				else:
					failed += 1
					# While recording nothing is compared: a failure is a design rule (or an error).
					print("%s  %s  (%.1f s)" % ["FAIL (rule)" if recording and errs.is_empty() else "FAIL", label, ms / 1000.0])
					for i in mini(t.failures.size(), 12):
						print("        - " + t.failures[i])
					if t.failures.size() > 12:
						print("        - ... %d more" % (t.failures.size() - 12))
				for n in t.notes:
					if not n.is_empty():
						print("        " + n)
	var secs := (Time.get_ticks_msec() - t_start) / 1000.0
	if recording:
		if engine_errors > 0:
			print("GOLDENS NOT WRITTEN: %d test(s) raised engine or script errors (see above)" % engine_errors)
			OS.remove_logger(errors)
			quit(1)
			return
		var written := Golden.write_all()
		print("goldens written: %s" % (", ".join(written) if not written.is_empty() else "none"))
		print("%d recorded, %d design-rule failures in %.1f s" % [passed, failed, secs])
		var write_errors := errors.take()
		if not write_errors.is_empty():
			print("FAIL  writing the goldens: " + write_errors)
		OS.remove_logger(errors)
		quit(0 if failed == 0 and write_errors.is_empty() else 1)
		return
	print("%d passed, %d failed in %.1f s" % [passed, failed, secs])
	OS.remove_logger(errors)
	quit(0 if failed == 0 and passed > 0 else 1)
