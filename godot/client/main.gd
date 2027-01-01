# Going Down, the Godot client. Draws and plays what the host says; computes no rule itself. It talks
# to ONE thing, alone or with friends: the network client, through play_link.gd. Playing alone is a
# room on this machine (net/local_room.gd: the server's host code over in-memory pipes); playing
# together is the same client over a WebSocket to the server (net/room_client.gd). Per frame:
#   input -> link.step (moves your own body with the rules, the client's frame with the real camera)
#   -> events (doors, chimes, the announcer, the slip, being taken, the end) -> the picture, the
#   other players, their emotes and footsteps.
# Before the game: the start screen (start_screen.gd): Play alone, Join friends, draw your face, the
# orientation tape (the first time on this PC), Ready-up (the controls card and the crew; findables-and-day.md
# section 2, FD6). Nobody is in the car until their own READY is pressed and the room has put them in the run
# (run_view_on): with friends the run starts for everyone at once; alone READY starts it at once. On entering,
# the desktop captures the mouse (so the Esc menu does not show; in the browser one line, CLICK TO LOOK), and
# the announcer's welcome is held WELCOME_HOLD seconds, so the car and the crew come first, then the voice.
# The face drawn goes in the join (net/protocol.gd); every crewmate wears the face their player
# drew on their mask (others_view.gd), and the lift's monitor shows the whole crew's (lift.gd). In the
# prison, F at the face kiosk (client/face_kiosk.gd) opens the same editor on your face; Done sends the
# new face to everyone in the run (net/room_client.gd set_face).
# Caught means down, not out (client/down_view.gd): down, your view is on the floor, you crawl, your timer
# counts down and a crewmate can hold F beside you to get you up; out, the screen goes dark until the car
# next moves; everyone sees the downed lying, the resident bent over them, and a red spot where one went out.
# The 3D is drawn at 480x270 in a SubViewport and shown through the tape shader; the on-screen
# display, name tags, subtitles, menus and end screen are drawn crisp on top.
#
# URL parameters (browser) / user args after `--` (desktop):
#   seed=<text> (default alpha; playing alone)  quality=light|full (browser default light, desktop full)
#   auto=1 (never capture the mouse; also when navigator.webdriver or testport=)  props=0  entity=0
#     Under automation the orientation tape never plays unless tape=1; playing alone READY is pressed at once
#     (ready=0: wait on the card for `ui ready`); with friends a test presses READY with the `ready` command.
#   join=<address> name=<text>: open the join form filled in (quick joining)
#   delay=<seconds>: FOR LOCAL TESTS ONLY. Every message to and from the server waits this long (a slow
#     link; play_hide runs one client at 0.3). hidebreak=arrival: play_hide's deliberate break (the count
#     timed from when its event arrived on this screen, client/hide_view.gd).
#   pass=<text>: FOR LOCAL TESTS ONLY. With join= and name= it joins at once, through the form's own
#     Join. It shows in the address bar, the browser history and the process list: never put a real
#     passphrase there.
#   server port=N ...: the Windows build starts the dedicated server instead (server/server.gd).
# Test hook (browser): window.gdCmd("<command>") -> window.gdResult; desktop: testport=N; see _command().
extends Node

const PlayLink = preload("res://client/play_link.gd")
## MOVE1: a hop's landing, as loud as a sprint step (client/others_view.gd STEP_DB sprint -3) and a touch heavier.
const HOP_LAND_DB := -1.0
## MOVE1 stage 2: a fall's landing, louder than a hop's.
const FALL_LAND_DB := 5.0
const ReelView = preload("res://client/night_reel_view.gd")
const AirSound = preload("res://client/air_sound.gd")
const Session = preload("res://net/session.gd")
const DoorShadow = preload("res://client/door_shadow.gd")
const Places = preload("res://sim/places.gd")
const Noises = preload("res://sim/noise.gd")
const Leap = preload("res://sim/leap.gd")
const GroundskeeperView = preload("res://client/groundskeeper_view.gd")
const GardenView = preload("res://client/arboretum_view.gd")
const OrientationView = preload("res://client/orientation_view.gd")
const MarksView = preload("res://client/marks_view.gd")
const MarkPeel = preload("res://client/mark_peel.gd")
const AnnexNotesView = preload("res://client/annex_notes_view.gd")
const EyeHeight = preload("res://client/eye_height.gd")
## WN1: the Hanging Ward as a normal level, hosted in this scene (client/ward/floor.gd).
const WardFloor = preload("res://client/ward/floor.gd")
## PL3: the test channel's route through the Ward (`wardroute`, tools/play_late.mjs).
const WardRoute = preload("res://client/ward/route.gd")
## WH1d: the homes' hides (the test commands wardhide and warddoor).
const WardHidesView = preload("res://client/ward/hides_view.gd")
## RW1: a walkway's path points (the test command wardat).
const WardFooting = preload("res://sim/ward/footing.gd")
const RoomClient = preload("res://net/room_client.gd")
const LocalRoom = preload("res://net/local_room.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const SoloDiagnostics = preload("res://client/solo_diagnostics.gd")
## The two floors drawn by their own scenes (FL1): the snapshot block that marks each, and the picker's name for it.
const FLOOR_PLACE_LABELS := {"ward": "HANGING WARD", "reactor": "REACTOR"}
const FLOOR_NAMES := {"ward": "the Hanging Ward", "reactor": "the Reactor"}
## IP1: the old swapped-in room each floor has in this build (`ward_place=0`). The Ward's is the repository's own
## scene on the game's own assets; the Reactor's old room is not in the game, so the Reactor is always the place the
## main game draws itself (net/host_rules.gd reactor_place_by_arg).
const FLOOR_SCENES := {"ward": "res://client/ward/review.tscn"}
## Two earlier prototypes, still opened from the picker when their file is beside the game.
const PLAYTEST_REVIEWS := {
	"ward": {
		"pack": "WardReview.pck", "scene": "res://ward_review.tscn",
		"label": "HANGING WARD (PROTOTYPE)", "title": "Going Down - Hanging Ward Prototype",
		"size": Vector2i(1040, 720),
	},
	"crew23": {
		"pack": "Crew23Review.pck", "scene": "res://review.tscn",
		"label": "RECOVERED TAPE (PROTOTYPE)", "title": "Going Down - Recovered Tape Prototype",
		"size": Vector2i(1120, 700),
	},
}
const Protocol = preload("res://net/protocol.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const Prison = preload("res://sim/prison.gd")
const PrisonView = preload("res://client/prison_view.gd")
## G1: the Recreation Room on screen (the bays' machine views, the allowance line, the award, a bay's prompt).
const RecView = preload("res://client/recreation/rec_view.gd")
var rec_view := RecView.new()
## G1: F at a bay: pressed at (s, -1 for none) and whether its request has gone. A tap sends &"use" on release, a hold
## of RecView.HOLD_SECONDS sends &"hold" (blackjack's DOUBLE); E at a bay sends &"alt".
var _rec_f_at := -1.0
var _rec_f_sent := false
const FaceKiosk = preload("res://client/face_kiosk.gd")
## Live settings (LS3): the host's panel and the notice line, F8.
const SettingsPanel = preload("res://client/settings_panel.gd")
const Run = preload("res://sim/run.gd")
const Day = preload("res://sim/day.gd")
const HideView = preload("res://client/hide_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const JobView = preload("res://client/job_view.gd")
const FirstSteps = preload("res://client/first_steps.gd")
const AllAboardView = preload("res://client/all_aboard_view.gd")
const DownView = preload("res://client/down_view.gd")
const CrewWatch = preload("res://client/crew_watch.gd")
## CAM1 (North Star F3): out, the building's security cameras (sim/cameras.gd where they hang, client/cam_feed.gd).
const CamFeed = preload("res://client/cam_feed.gd")
const Cameras = preload("res://sim/cameras.gd")
## LS1 (North Star B7): the last one standing's words and switches, and the wipe's scene.
const LastStandView = preload("res://client/last_stand_view.gd")
const WipeScene = preload("res://client/wipe_scene.gd")
const HintCues = preload("res://client/hint_cues.gd")
const DayView = preload("res://client/day_view.gd")
const PressureBoard = preload("res://client/pressure_board.gd")
const CallReach = preload("res://client/call_reach.gd")
# Findables on screen (FD10): client/search_view.gd (the prompt, the bar, what is open) and client/note_reader.gd.
const SearchView = preload("res://client/search_view.gd")
const NoteReaderScript = preload("res://client/note_reader.gd")
const REMISSION_NOTE_ID := "J2"
const FindablesRules = preload("res://sim/findables.gd")
# The four-slot inventory on screen (S1): client/inventory_view.gd.
const InventoryViewScript = preload("res://client/inventory_view.gd")
# The shop and the cabinet on screen (S2): client/cabinet_view.gd.
const CabinetViewScript = preload("res://client/cabinet_view.gd")
const ShopViewScript = preload("res://client/shop_view.gd")
const SkillsViewScript = preload("res://client/skills_view.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const FlareViewScript = preload("res://client/flare_view.gd")
const LampViewScript = preload("res://client/lamp_view.gd")
## ED1: the elevator deal's card, its answer and its marks (client/deal_view.gd).
const DealViewScript = preload("res://client/deal_view.gd")
## K2: the lift's terminal on screen and in the car (client/terminal_view.gd, client/terminal_kiosk.gd); only with its block.
const TerminalViewScript = preload("res://client/terminal_view.gd")
const TerminalKioskScript = preload("res://client/terminal_kiosk.gd")
## EM1: the Esc menu (RESUME, SETTINGS, CONTROLS, HOST TOOLS, LEAVE RUN, QUIT GAME), over the HUD.
const EscMenuScript = preload("res://client/esc_menu.gd")
## ED1: how dark a Lights Out floor is (a blackout's dark is 0.07), and how far a squeaky carrier walks between squeaks.
const DEAL_DARK := 0.09
const DEAL_SQUEAK_EVERY := 1.4
const SplitViewScript = preload("res://client/split_view.gd")
const Shop = preload("res://sim/shop.gd")
## Logs, crash and F9 reports for game night (client/telemetry.gd): read-only on this node.
const Telemetry = preload("res://client/telemetry.gd")
const BuildInfo = preload("res://net/build_info.gd")
## The player's brightness and its card (client/brightness.gd, client/brightness_card.gd).
const Brightness = preload("res://client/brightness.gd")
const BrightnessCard = preload("res://client/brightness_card.gd")
## The soundtrack and the player's own sound sliders (MU1: client/music.gd, client/volume.gd).
const Music = preload("res://client/music.gd")
const Volume = preload("res://client/volume.gd")
## The Tenant clock on screen (TT1, client/tenant_clock.gd).
const TenantClock = preload("res://client/tenant_clock.gd")
## CS1: each resident's caught scene on the caught player's screen, and the player's own FULL / SOFT for it.
const CaughtScene = preload("res://client/caught_scene.gd")
const CaughtPref = preload("res://client/caught_pref.gd")
const VoicePref = preload("res://client/voice_pref.gd")
const Mic = preload("res://client/mic.gd")
const MicHud = preload("res://client/mic_hud.gd")
## LOAD1: a new floor's materials drawn once while it is hidden, and the stand-by card.
const WarmUpScript = preload("res://client/warm_up.gd")
const CrewFour = preload("res://client/station_crew_view.gd")
const LoadCover = preload("res://client/load_cover.gd")
const BuildAhead = preload("res://client/build_ahead.gd")
const GustsViewScript = preload("res://client/dangers/gusts_view.gd")
const GustsSim = preload("res://sim/dangers/gusts.gd")
const DangersSim = preload("res://sim/dangers.gd")

const VFOV := 70.0
const SENS := 0.0022
const MAX_PITCH := 1.45
const NOISE_MS := 2000          # src/render/caughtFx.ts
const LINE_MS := 3200
const BLACK_MS := 250
const BELL_WARNINGS: Array[float] = [5.0, 3.0]
const ANNOUNCE_BELL_AT := 7.0
const EMERGENCY_DELAY := 0.8    # src/render/lighting.ts
const EMERGENCY_RISE := 0.8
const LEAVE_FLOORS := 5
const LEAVE_FLOOR_MS := 1300
## RN3: the Reactor's crawl stops a standing player at its mouth (the creep key, CTRL or C: client/hud.gd).
const CRAWL_PROMPT := "CTRL  CRAWL UNDER"
## TEXT2: the Annex's marks corner shows this long after it changes (ms).
const MARK_SHOW_MS := 6000
var _mark_text := ""
var _mark_at := -100000
const RIDE_TIME := 6.0
const BOARD_TIME := 20.0
## The car waits (FD4): "CAR WAITING FOR: ..." shows once the arrival doors have stood open this long (ms),
## so the ordinary step out of the car never flashes it.
const CAR_WAIT_SHOW_MS := 4000
## The car waits (FD4): the dark screen of a player the car left out for the day.
const LEFT_OUT_LINES: Array = ["LEFT BEHIND", "", "YOU WAKE IN THE PRISON", "NO PAY TODAY"]
## The emote wheel, clockwise from the top (Protocol.EMOTES order).
const EMOTE_LABELS: Array[String] = ["WAVE", "LOOK BEHIND", "PRAY", "DANCE SPIN", "DANCE SNAKE", "BUTTON", "POINT", "CHEER", "SCARED"]
## The wheel's dead zone (window pixels of mouse travel): letting go inside it cancels.
const WHEEL_DEAD := 40.0
## Name tags show only this close (m, body to body; 0 = never). Not knowing who is who further off is
## part of the fear (a teammate may wear the wrong face): ask, or walk up to them.
const TAG_RANGE := 2.0
## Giving up on a connection that never opens (seconds).
const CONNECT_TIMEOUT := 10.0
## The announcer's welcome waits this long after the run appears on screen (findables-and-day.md section 2).
const WELCOME_HOLD := 2.0

var link: PlayLink = null
var reactor_prison := false
var ward_room: Variant = null
var _ward_prison_pending := false
## FL1: a scene swap to the Ward (`ward_place=0`) is queued; the floor whose old room is not in this build (the
## player stays in the room and this screen says so).
var _floor_entry_pending := false
var _floor_media_missing := ""
## WN1: the Ward played as a normal level (net/host_rules.gd ward_place): its world in this scene's picture, or null.
var _ward_floor: WardFloor = null
## Where the two earlier prototypes' files are looked for (`-- packs=<dir>`; otherwise beside the executable).
var pack_dir := ""
var sub: SubViewport
var env: Environment
var cam: Camera3D
## The near light (the owner, 18 Nov: "When it's dark stuff in your immediate vicinity should have a little light
## like most games do"): in any darkness, on every floor, this player's own screen lights what is within about
## 3 m of them, dimly and coolly, gone by 4 m. A light at the player's eyes in their own view only: nobody else
## sees it, no rule reads it, and it adds nothing to any figure (it lights the world near the player).
var near_light: OmniLight3D
const NEAR_LIGHT_ENERGY := 1.1
const NEAR_LIGHT_REACH := 4.0
## DG0D: the near light in a danger's dark region: as strong as at the blink's first dark (1 - its 0.07 light).
const DANGER_DARK_NEAR := 0.93
var world: Node3D
var level: Level
var lift: Lift
## The resident's view on this floor: an OrderlyView, or a TempView in the Annex (_use_resident).
var orderly: Node3D
## A second Orderly (T9b; net/client.gd Frame.orderly2): its own view, made on the first floor that has one; the plan
## it was set up for; a catch by it turns the downed camera to it.
var orderly2: OrderlyView = null
var _orderly2_plan: Variant = null
var _orderly2_tpl: Run.Entity.OrderlyState = null
var _ahead2 := AirSound.Ahead.new()
var _turn_to2 := false
var _resident_kind := "orderly"
var others: OthersView
var sfx: Sfx
var announcer: Announcer
var hud: Hud
var start: StartScreen
var _playtest_active := false
var _playtest_selection := -1
var _playtest_orientation := false
var _orientation_campaign: Variant = null
var _badge_search := true
var _quick_fingers := true
var _long_burn := true
var _field_dressing := true
var _steady_gaze := true
var _throwing_arm := true
var _playtest_face := ""
var _playtest_hints: Dictionary = {}
var _playtest_hint_persist := true
var _playtest_review_pid := -1
## The face kiosk's editor over the game (client/face_kiosk.gd): opened by F at the prison's kiosk, or
## by the test hook. Done changes the face for everyone in the run.
var kiosk: FaceKiosk
var settings_panel: SettingsPanel
var inst_view: InstrumentView
## The Playroom's count and hiding on screen (client/hide_view.gd).
var hide_view: HideView
## The floor quota on screen: the call panel, a refused press, the line under the prompt (client/quota_view.gd).
var quota_view := QuotaView.new()
## BC1: the floor's required job (client/job_view.gd); until when my screen jolts for a blow or a start, and how hard.
var job_view := JobView.new()
var _jolt_until := -1
var _jolt := 0.0
## UX1: the one-time key prompts for a new player (client/first_steps.gd).
var first_steps := FirstSteps.new()
## Down first, then out on screen: your timer, the help prompt, the out screen, the red spots (client/down_view.gd).
var down_view := DownView.new()
## DG0: the floor's dangers on screen (client/dangers/dangers_view.gd), made under the level when a "dangers" block comes.
const DangersView = preload("res://client/dangers/dangers_view.gd")
var dangers_view: DangersView = null
## DV1: out, the camera looks through a crewmate's eyes (client/crew_watch.gd).
var crew_watch := CrewWatch.new()
var cam_feed := CamFeed.new()
## CAM1: this screen's ms when the feed last drew a frame (-1: no feed up), and the camera it drew.
var _feed_frame_ms := -1
var _feed_cam := -1
## LS1: the wipe's scene on this screen (client/wipe_scene.gd; made in the world when a wipe block plays), the host time
## of the wipe it plays, and whether it is on this frame.
var wipe_scene: WipeScene = null
var _wipe_at := -1.0
var wipe_on := false
## DV1: since when (msec) the native Ward has had this player on its caught list, or -1.
var _ward_caught_at := -1.0   # by _now, in seconds
## Findables (FD10): the search's prompt, bar and open pieces, and the reader over the HUD; the test's F for a
## search (null: the keyboard; "careful", "fast" or "off"); a find block has been seen in this run.
var search_view := SearchView.new()
var note_reader: NoteReaderScript
var t_search: Variant = null
var _finds_seen := false
## The four-slot inventory (S1): the squares, F's take and give, the refusals (client/inventory_view.gd); what the
## keys asked for since the last frame (a slot 0 to 3 or -1, a wheel step, a request and its argument); the slot
## last asked for and when (so a quick scroll counts from it, not from a snapshot that has not caught up).
var inv_view: InventoryViewScript
## The cabinet in your cell (S2b, client/cabinet_view.gd): F at it opens the card.
var cab_view: CabinetViewScript
## The shop's card at windows 1 and 2, and what bought items do on screen (S2, client/shop_view.gd).
var shop_view: ShopViewScript
var skills_view: SkillsViewScript
var flare_view: FlareViewScript
var lamp_view: LampViewScript
var warm_up: WarmUpScript
var load_cover: LoadCover
## LOAD1: frames until the warm-up starts after a floor is built (-1: none due), and the phase the last frame showed.
var _warm_wait := -1
## LOAD1 (test channel `warmup 0|1`): the warm-up on (the default) or off, to measure what it saves.
var _warm_on := true
var _seen_phase := ""
var deal_view: DealViewScript
var terminal_view: TerminalViewScript
var _terminal_kiosk: Node3D = null
## K2X: whether the panel showed the card still open last frame (its reading is closed with it).
var _term_card_open := false
var esc_menu: EscMenuScript
## EM1: a start-screen setting opened from the menu: the menu comes back when its card or page closes.
var _overlay_back := false
## ED1: the squeaky carrier's last place and walk since the last squeak; whether this screen asked to watch a crewmate
## for the Second Opinion.
var _squeak_at: Variant = null
var _squeak_walk := 0.0
var _pushing := [0.0, 0.0]  # RB1: how far each Orderly was in a push on the last frame
var _second_watch := false
## SR1: split reality on this screen only (client/split_view.gd): the tells and this player's own false sights.
var split_view: SplitViewScript
const NEAR_LIGHT_COLOR := Color(0.62, 0.72, 1.0)
const BEAM_COLOR := LampViewScript.BEAM_COLOR
var _testing_inventory_click := false
var pending_inv_sel := -1
var pending_inv_step := 0
var pending_inv_op := ""
var _sprint_was_held := false
var pending_inv_arg: Variant = null
var _inv_want := -1
var _inv_want_at := -100000
## The hints this screen triggers itself (client/hint_cues.gd; the gate is client/hints.gd, AH1).
var hint_cues := HintCues.new()
## The day quota on screen (FD3): the HUD's corner line, the lift's day monitor and BANK paint, CLOSED UNTIL MORNING (client/day_view.gd).
var day_view := DayView.new()
## Tests: the host tick of the snapshot the day view was last drawn from.
var _day_view_tick := -1
## The floor's red spots are drawn under this (rebuilt with each floor).
var spots_root: Node3D = null
## Caught and down: until when (msec) the camera turns to the resident bent over you (B6: "turns you
## round to face it").
var _turn_until := -1
## Seconds the camera takes to settle on the resident, and how long it is held there.
const TURN_RATE := 5.0
const TURN_MS := 3500
var screen: TextureRect
var tape_mat: ShaderMaterial
## The player's brightness (the tape's last step) and the card that sets it (Esc menu B; first launch).
var brightness := Brightness.new()
var bright_card: BrightnessCard
## MU1: the music node (on the root, see client/music.gd) and the player's MASTER, MUSIC and EFFECTS (Esc menu V, F8 S).
var music: Node
var volume := Volume.new()

var seed := "alpha"
var _solo_bots := 0
var _diagnostics_requested := false
var _solo_diagnostics: SoloDiagnostics
var quality := "light"
var props_on := true
var entity_on := true
var automated := false
var yaw := 0.0
var pitch := 0.0
## UX1: the mouse turned the view since the car last left (or the run began): an arrival then keeps the view.
var _looked_since_ride := false
var snap: Dictionary = {}
var built_depth := -1
## "title", "join", "connecting", "lobby", "game".
var mode := "title"
var join_arg := ""
var name_arg := ""
var pass_arg := ""
## Tests: tape=1 plays the orientation tape under automation; ready=0 keeps an automated lone player on the card.
var tape_arg := false
var ready_arg := true
## Ready-up: whether the tape has been decided for this room (once per join); the welcome waiting for its
## hold (armed at a new run), and when (seconds, _now) it is due: WELCOME_HOLD after the first frame of the car.
var _tape_decided := false
var _welcome_armed := false
var _welcome_due := -1.0
## Esc pressed in the game: the controls menu shows until the mouse is captured again.
var _esc_menu := false
## Tests (FD6): when this screen entered the run (unix ms), first drew the car, and the welcome started; whether
## the controls menu or a voice line showed in the first WELCOME_HOLD seconds.
var _entry := {}
var _t0_us := 0
var _connect_at := 0.0
var _ever_connected := false
var _leaving := false
var _client_seen: Object = null

# Test overrides (empty / null = from the keyboard and mouse).
var t_move: Array = []     # [f, r, sprint, creep]
## LAMP1 (test channel): a steady turn in radians a second (`spin`), and the per-frame lamp trace (`lamptrace`).
var t_spin := 0.0
# AV7F (test channel `film`, tools/film.mjs): the clock counts frames, and after `wait N` the game holds for the script.
var _film_fps := 0.0
var _film_t := 0.0
var _film_due := 0
var _film_wait := 0
var _film_peer: StreamPeerTCP = null
var _lamp_trace: Array = []
var _lamp_trace_on := false
## LOAD1 (test channel): every frame's time while `frametrace` is on, with what happened in it (a floor built, a phase).
var _frame_trace: Array = []
var _frame_trace_on := false
var _frame_trace_t0 := 0
var _frame_tags: Array = []
var _frame_phase := ""
var _frame_script_ms := 0.0
## PERF1 (test channel `perf`): while on, every frame's real interval (usec between two _process calls, not the
## engine's smoothed delta), its draw calls and primitives, main's own script ms and every node's process and physics
## ms (tools/perf_floors.mjs).
var _perf_on := false
var _perf_last_us := 0
var _perf_rows: Array = []
var _mark_us := 0
var _host_us_seen := 0
var t_raise: Variant = null
## Tests: show the menu although the mouse is never captured under automation.
var t_menu := false
var t_hold: Variant = null
## Tests: F held (the bunk), or null for the keyboard.
var t_use: Variant = null
var pending_call := false
var pending_mark := false
var marks_view: MarksView = null
var mark_peel := MarkPeel.new()
var peel_target := -1
var pending_peel := -1
var annex_notes_view: AnnexNotesView = null
var annex_note_focus: Dictionary = {}
var pending_pick := false
## F pressed for a hide (the Playroom); tests: W held in a hide (peek), or null for the keyboard.
var pending_hide := false
var pending_hide_fast := false
## MP1d: when F was pressed at a thing whose prompt says that a tap hides (-1: not), and how long a tap is.
var _tap_hide_at := -1
const TAP_MS := 250
## MOVE1: Space pressed this frame (a hop, when the host's move.leaps is on: client/play_link.gd, sim/leap.gd).
var pending_hop := false
## WH1d: F was pressed for a Ward home's hide and is still held (it then works no door: _game_input).
var _hide_f_held := false
## WA1: F was pressed for the call button and is still held: it works no door meanwhile. And a call from the test channel, which asks
## for no look.
var _call_f_held := false
## WA1c: when F was last asked for at a danger (ms), and how long until F kept down asks again.
var _press_sent := -100000
const PRESS_AGAIN := 250
var pending_call_asked := false
var _reel_skip_at: Variant
## Whether S was held in a desk last frame (a new press of S crawls out).
var _desk_back := false
var t_peek: Variant = null
## Tests: seconds of delay on the link to the server (delay=); bus peaks logged every frame (peaklog).
var delay_arg := 0.0
var _peaklog_on := false
var _peaklog: Array = []
## Tests: the seek block's health of every player in the last snapshots ([t, {id: health}]), so a test
## can compare one screen's bar with another screen's copy of the same host tick.
var _seek_hist: Array = []
## The instrument is out: E toggles it (the right mouse button still raises it while held).
var raise_latch := false
## The emote wheel (hold R): open, the aim (window pixels from the middle).
var wheel_open := false
var wheel_vec := Vector2.ZERO
var _note_until := 0
## The controls over the start screen (Esc).
var menu_overlay := false

# Presentation state.
var dark_since := -1
var emergency := 0.0
var light := 1.0
var caught_at := -1
## CS1: the caught scene (client/caught_scene.gd, under the picture's world), the player's FULL / SOFT, whether this
## screen's own catch at caught_at plays a scene and had the down rule then, and the Minder's take already shown.
var caught_scene: Node3D = null
var caught_pref := CaughtPref.new()
## ES1a: the player's own ANNOUNCER VOICE (client/voice_pref.gd; Brian until they choose).
var voice_pref := VoicePref.new()
## VC1: the microphone's loudness (client/mic.gd) and its meter and consent card (client/mic_hud.gd).
var mic: Mic = null
var mic_hud: MicHud = null
var _catch_scene := false
## WC2: the Rigger's own catch took this player (no fall): the web's scene (client/ward/web_view.gd: his hand, the pull along
## his arm) has the picture, not the cut and the static.
var _ward_catch := false
## Where this player looked from on the Ward before that catch.
var _ward_eye := Transform3D.IDENTITY
## The Ward's block as last sent while its lift was there, and the host's time of the catch.
var _ward_last := {}
var _ward_gone_at := -1
var _ward_catch_t := 0.0
var _catch_downs := false
var _minder_scene_shown := false
var _annex_note_at := -1
var ending: Dictionary = {}
var end_shown_at := -1
var left_at := -1
var ride_started := -1
## OC1: the ride's time left (the host's phase timer, s) when the car the terminal held moved on (-1 while it is held or
## before a ride): the indicator counts past the floor it does not stop at over the rest of the ride.
var _ride_moved_left := -1.0
var prev_bell_left := BOARD_TIME
## T6C: the bell already rang as the doors started to close ("doorsClosing"); the shut's "bell" stays quiet.
var _doors_rang := false
## The car waits (FD4): what the call panel says while the car waits for someone aboard ("" for nothing),
## and when (msec) the arrival doors were first seen open (-1 while they are not).
var car_waiting := ""
var _unload_since := -1
## HUD1: the Tenant clock's moments on this screen (client/tenant_clock.gd step), and a scripted run's held Tab.
var tenant_beats := TenantClock.new()
var t_display := false
## HUD1b: the minutes the lift's notice prints (the host's Tenant clock length; 0: no clock seen, no notice).
var _notice_minutes := 0
var lifetime := 0.0
var tick_acc := 0.0
var event_counts: Dictionary = {}
var event_log: Array = []
var emotes_seen: Array = []
## The camera's eye against the client's (main.gd _eye_check), for the tests.
var eye_stats: Dictionary = {}
var frames := 0
var game_frames := 0
var _ft_sum := 0.0
var _ft_n := 0
var _ft_max := 0.0
var rules_ms_sum := 0.0
var rules_ms_max := 0.0
var load_ms := 0
var _js_cb: JavaScriptObject
var error_text := ""
var _gesture := false
# Desktop test channel: commands as for window.gdCmd, one per line over TCP on 127.0.0.1.
var _test_port := 0
var _test_server: TCPServer
var _test_peers: Array[StreamPeerTCP] = []
var _test_bufs: Array[String] = []
var _welcome_pending := false
var _stats_t0 := 0.0
var _stats_bytes := [0, 0]
# The day loop on screen (_show_day): the prison has no resident; the morning's note until this time;
# the report board's lines as shown; whether it is lights out on this screen.
var _no_resident := false
var _day_note_until := -1
## PO1: how many more times a friend can get this player up, kept until the downed view has the picture (_show_down):
## never over the catch or the black after it. "" for none waiting.
var _down_note := ""
var _board: Array[String] = []
var _remission_index := -1
var _remission_readable := false
var _lights_out := false
## PN1: this player's items as the lights went out (inventory_view.gd carried), named on waking if the night cleared them.
var _night_bag: Array[String] = []

## A Windows review child mounts only the fixed sibling pack and skips all game setup and networking.
func _owner_review_requested() -> bool:
	if ward_room != null: return false
	if not OS.has_feature("windows") or OS.has_feature("editor"):
		return false
	var args := OS.get_cmdline_user_args()
	if args.has("server"):
		return false
	for id: String in PLAYTEST_REVIEWS:
		if args.has("owner_review=" + id):
			process_mode = Node.PROCESS_MODE_DISABLED
			_start_owner_review.call_deferred(id)
			return true
	return false

## FL1: which of the two own-scene floors this snapshot is on ("ward", "reactor" or ""). The Ward from its
## block until its lift has gone; the Reactor while its crew is below (its block stays home with `lift` on).
static func floor_handover(latest: Variant) -> String:
	if not latest is Dictionary or int(latest.get("depth", 0)) <= 0:
		return ""
	var ward: Variant = latest.get("ward")
	if ward is Dictionary and str(ward.get("phase", "")) != "departed":
		# WN1: a Ward the host plays as a normal level stays in this scene (_ward_frame).
		return "" if ward.get("native", false) == true else "ward"
	var reactor: Variant = latest.get("reactor")
	# RN2: a station the main game draws itself (the place "reactor", its block `native`) is never handed over.
	if reactor is Dictionary and not bool(reactor.get("lift", false)) and not bool(reactor.get("native", false)):
		return "reactor"
	return ""

## The solo floor picker's name for a place: the two own-scene floors by name, the rest as the place reads.
static func playtest_area(place: Variant) -> String:
	return str(FLOOR_PLACE_LABELS.get(str(place), str(place).replace("_", " ").to_upper()))

## The line shown when a floor's old swapped-in room is not in this build (only the Reactor's; a host built
## before the Reactor became a place can still send one). The player stays in the room.
static func floor_media_line(into: String) -> String:
	return "%s's old room is not in this build. You are still in the room." % str(FLOOR_NAMES[into]).capitalize()

## IP1: whether the floor's old swapped-in room is in this build (everything it needs ships in the game).
func _floor_media(into: String) -> bool:
	return FLOOR_SCENES.has(into) and ResourceLoader.exists(str(FLOOR_SCENES[into]))

## The floor's scene, holding the room this screen already plays in (no second room is opened).
## The Ward: client/ward/review.tscn, given the room before it enters the tree.
func _floor_scene(into: String, room: Variant) -> Node:
	var scene := (load(str(FLOOR_SCENES[into])) as PackedScene).instantiate()
	scene.set("room", room)
	scene.set("handed", true)
	return scene


func _enter_floor(into: String, room: Variant) -> void:
	_floor_entry_pending = false
	if link == null or link.rc != room:
		return
	if not _floor_media(into):
		# Stay in the room: the run carries on (the floor's rules run on the host) and the ride home brings this
		# player back to the prison with everyone else. Only the floor's own pictures are missing.
		_floor_media_missing = into
		_show_floor_media_line()
		print("FLOOR MEDIA MISSING %s: its old room is not in this build" % into)
		return
	var scene := _floor_scene(into, room)
	var tree := Engine.get_main_loop() as SceneTree
	link = null
	tree.root.add_child(scene)
	tree.current_scene = scene
	print("FLOOR ENTERED %s local=%s" % [into, room is LocalRoom])
	if is_inside_tree():
		queue_free()

func _show_floor_media_line() -> void:
	hud.note = floor_media_line(_floor_media_missing)
	_note_until = _ticks() + 1000

func _review_pack_path(review: Dictionary) -> String:
	var dir := pack_dir
	if dir.is_empty():
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("packs="):
				dir = arg.trim_prefix("packs=")
	if dir.is_empty():
		dir = OS.get_executable_path().get_base_dir()
	return dir.path_join(str(review["pack"]))

func _start_owner_review(id: String) -> void:
	var review: Dictionary = PLAYTEST_REVIEWS[id]
	if not ProjectSettings.load_resource_pack(_review_pack_path(review), false):
		printerr("Could not load owner review pack: ", id)
		get_tree().quit(1)
		return
	var window := get_window()
	var view_size: Vector2i = review["size"]
	window.title = str(review["title"])
	window.content_scale_size = view_size
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	if DisplayServer.get_name() != "headless":
		window.size = view_size
	var scene := str(review["scene"])
	var result := get_tree().change_scene_to_file(scene)
	if result != OK:
		printerr("Could not open owner review scene: ", id, " (", result, ")")
		get_tree().quit(1)
		return
	print("Owner review opened: ", id, " (", scene, ")")

func _ready() -> void:
	if _owner_review_requested():
		return
	for arg: String in OS.get_cmdline_user_args():
		if ward_room == null and arg.begins_with("ward_review_url="):
			process_mode = Node.PROCESS_MODE_DISABLED
			get_tree().change_scene_to_file.call_deferred("res://client/ward/review.tscn")
			return
	if OS.get_cmdline_user_args().has("scene=annex_demo"):
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().change_scene_to_file.call_deferred("res://client/annex_demo.tscn")
		return
	if OS.get_cmdline_user_args().has("scene=playroom_demo"):  # the Playroom's look and the Minder (client/playroom_demo.gd)
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().change_scene_to_file.call_deferred("res://client/playroom_demo.tscn")
		return
	# The Windows build doubles as the dedicated server: `GoingDown.exe --headless -- server port=N`.
	if "server" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://server/server.tscn")
		return
	if OS.get_cmdline_user_args().has("scene=prison_demo"):  # the Prison hub look, no day loop (client/prison_demo.gd)
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().change_scene_to_file.call_deferred("res://client/prison_demo.tscn")
		return
	if OS.get_cmdline_user_args().has("scene=tape"):  # the orientation tape on its own (client/tape_demo.gd)
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().change_scene_to_file.call_deferred("res://client/tape_demo.tscn")
		return
	var t0 := Time.get_ticks_msec()
	_t0_us = Time.get_ticks_usec() if ward_room == null else 0
	# Where the client makes its plans: every floor from the game's deck (the third floor down is the
	# Annex, the fourth the Playroom), the same deck the room it plays in gives the run (sim/places.gd).
	Session.deck = Places.FULL
	_reset_eye_stats()
	_read_options()
	_add_actions()
	_build_view()
	if OS.has_feature("web"):
		_js_cb = JavaScriptBridge.create_callback(_on_js)
		var window: JavaScriptObject = JavaScriptBridge.get_interface("window")
		window.set("gdCmd", _js_cb)
	_audio_options()
	if _test_port > 0 and not OS.has_feature("web"):
		automated = true
		_test_server = TCPServer.new()
		var err := _test_server.listen(_test_port, "127.0.0.1")
		print("test channel on 127.0.0.1:%d %s" % [_test_port, "ready" if err == OK else "FAILED %d" % err])
	add_child(Telemetry.new(self))
	start.remember = not automated
	# A test never reads or writes the player's tape record (user://tape.cfg), like the hints' record.
	start.persist_tape = not automated
	if automated:
		start.tape_seen = false
		# A test starts with no hint record and never writes the player's (user://hints.cfg).
		announcer.persist = false
		announcer.hints.from_save({})
		# A test draws its own faces and must never change the player's saved one.
		FaceCodec.save_path = "user://face/test_last_face.txt"
	# The player's brightness: read from their settings file (a test plays at the default, never touching it).
	brightness.persist = not automated
	brightness.load_saved()
	_apply_brightness(brightness.level)
	# MU1: the player's own sound levels, the same way (a test plays at 100 %), and the soundtrack.
	volume.persist = not automated
	volume.load_saved()
	volume.apply()
	# CS1: the player's own CAUGHT SCENES (a test plays FULL).
	caught_pref.persist = not automated
	caught_pref.load_saved()
	# ES1a: the player's own ANNOUNCER VOICE, told to the announcer at once (a test hears the default, Brian).
	voice_pref.persist = not automated
	voice_pref.target = announcer
	voice_pref.load_saved()
	settings_panel.voice_pref = voice_pref
	# The orientation tape is read in the same voice (client/orientation_tape.gd use_voice).
	start.voice_pref = voice_pref
	# VC1: the microphone, opened only after the player says yes, never in a scripted run or the browser.
	mic = Mic.new()
	mic.name = "Mic"
	add_child(mic)
	mic.setup(automated)
	settings_panel.set(&"mic", mic)
	var mic_layer := CanvasLayer.new()
	mic_layer.layer = 49
	add_child(mic_layer)
	mic_hud = MicHud.new()
	mic_hud.mic = mic
	mic_layer.add_child(mic_hud)
	music = Music.on(get_tree())
	# A scripted run (auto=1) hears the game as its mix checks measured it, without music, unless it asks (music=1).
	var music_asked := OS.get_cmdline_user_args().has("music=1") or (OS.has_feature("web") and _url("music", "0") == "1")
	if automated and not music_asked:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(Music.BUS), true)
	# IV1: the prison's cassette deck in every game (it shows nothing unless this is the prison and the Reactor's tape
	# came home), not only after the old swapped-in Reactor scene: the native Reactor brings the crew home here too.
	var station := preload("res://client/reactor_station.gd").new()
	station.name = "ReactorStation"
	add_child(station)
	if ward_room != null:
		link = PlayLink.new(ward_room, ward_room is LocalRoom)
		link.continue_joined_run()
		_ever_connected = true
		_ward_prison_pending = not reactor_prison
		ward_room = null
		if reactor_prison:
			# The station scene may already have acknowledged the host placement before handing us the room.
			var client := link.client()
			for row: Dictionary in client.latest.players:
				if row.id == client.id:
					link.body = row.body
					break
		_enter_game()
		return
	if not join_arg.is_empty():
		start.address = join_arg
	if not name_arg.is_empty():
		start.player_name = name_arg.left(StartScreen.MAX_NAME)
	if not join_arg.is_empty():
		start.passphrase = pass_arg
		pass_arg = ""
		# Quick joining: the face step first, then the form (pressed at once when it is filled in).
		_show_start("join")
		var filled := not start.address.is_empty() and not start.player_name.is_empty() and not start.passphrase.is_empty()
		start.open_face("join_submit" if filled else "join")
	else:
		_show_start("title")
	# THE BRIGHTNESS HOOK: the card once on a PC's first launch, over the title, before any game is joined and
	# so before the orientation tape (_pre_run also holds the tape while the card is open). Never under auto=1.
	# FT1: one card at a time: it opens once the microphone's is answered.
	_bright_due = not automated and not brightness.saved
	_bright_when_free()
	load_ms = Time.get_ticks_msec() - t0
	print("client ready in %d ms; quality %s" % [load_ms, quality])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bench="):
			_bench(float(a.substr(8)))

## FT1: the first launch's brightness card is still to come (after the microphone's cards).
var _bright_due := false

func _bright_when_free() -> void:
	if _bright_due and not (mic_hud != null and (mic_hud.consent_open() or mic_hud.calib_open())):
		_bright_due = false
		bright_card.start()

# Desktop measurement: play alone, stand in the clean corridor nearest the lift for `secs`, print frame
# times (and the in-process room's cost per frame), quit.
func _bench(secs: float) -> void:
	automated = true
	_play_alone()
	await get_tree().create_timer(1.5).timeout
	var pl := link.plan_dict
	var best: Dictionary = {}
	var best_d := INF
	var lift_dist: Array = pl["liftDist"]
	var w := int(pl["width"])
	for sl: Dictionary in pl["sightlines"]:
		if int(sl["level"]) != 0 or int(sl["length"]) < 6:
			continue
		var d := float(lift_dist[int(sl["y1"]) * w + int(sl["x1"])]) + float(lift_dist[int(sl["y2"]) * w + int(sl["x2"])])
		if d < best_d and d >= 0.0:
			best_d = d
			best = sl
	if not best.is_empty():
		link.teleport(0, int(best["x1"]), int(best["y1"]))
		yaw = atan2(-(float(best["x2"]) - float(best["x1"])), -(float(best["y2"]) - float(best["y1"])))
	await get_tree().create_timer(1.5).timeout
	_reset_stats()
	var f0 := game_frames
	await get_tree().create_timer(secs).timeout
	print("bench (%s): %d frames, mean %.2f ms, max %.2f ms, rules (in-process room) %.3f ms/frame, draw calls %d" % [quality, _ft_n, 1000.0 * _ft_sum / maxi(_ft_n, 1), 1000.0 * _ft_max,
		rules_ms_sum / maxi(game_frames - f0, 1), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit(0)

# Sound diagnostics (URL parameters / user args): playback=stream|sample forces every player's
# playback type, bus=master sends everything to Master, mute=1 mutes Master (the sound check must
# then fail).
func _audio_options() -> void:
	var playback := ""
	var bus := ""
	var mute := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--playback=") or a.begins_with("playback="): playback = a.get_slice("=", 1)
		if a.begins_with("--bus=") or a.begins_with("bus="): bus = a.get_slice("=", 1)
		if a == "--mute=1" or a == "mute=1": mute = true
	if OS.has_feature("web"):
		playback = _url("playback", playback)
		bus = _url("bus", bus)
		mute = _url("mute", "0") == "1"
	for n: Node in find_children("*", "", true, false):
		if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
			if playback == "stream":
				n.set("playback_type", AudioServer.PLAYBACK_TYPE_STREAM)
			elif playback == "sample":
				n.set("playback_type", AudioServer.PLAYBACK_TYPE_SAMPLE)
			if bus == "master":
				n.set("bus", "Master")
	AudioServer.set_bus_mute(0, mute)

func _url(key: String, fallback: String) -> String:
	return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s') ?? '%s'" % [key, fallback.replace("\\", "").replace("'", "")], true))

func _read_options() -> void:
	var args := OS.get_cmdline_user_args()
	quality = "light" if OS.has_feature("web") else "full"
	# Desktop: `-- seed=x quality=full auto=1 props=0 entity=0 testport=4460 join=... name=...` (a leading -- is fine too).
	for raw in args:
		var a := raw.trim_prefix("--")
		var key := a.get_slice("=", 0)
		var val := a.substr(key.length() + 1) if a.contains("=") else "1"
		match key:
			"seed": seed = val
			"bots": _solo_bots = clampi(int(val), 0, LocalRoom.BOT_NAMES.size())
			"debug": _diagnostics_requested = val == "1"
			"quality": quality = val
			"auto": automated = val != "0"
			"props": props_on = val != "0"
			"entity": entity_on = val != "0"
			"testport": _test_port = int(val)
			"join": join_arg = val
			"name": name_arg = val
			"pass": pass_arg = val
			"delay": delay_arg = clampf(float(val), 0.0, 2.0)
			"hidebreak": HideView.test_break = val
			"searchbreak": SearchView.test_break = val
			"tape": tape_arg = val != "0"
			"ready": ready_arg = val != "0"
			"orientation_campaign": _orientation_campaign = val == "1"
			"badge_search": _badge_search = val == "1"
			"quick_fingers": _quick_fingers = val == "1"
			"long_burn": _long_burn = val == "1"
			"field_dressing": _field_dressing = val == "1"
			"steady_gaze": _steady_gaze = val == "1"
			"throwing_arm": _throwing_arm = val == "1"
	if OS.has_feature("web"):
		seed = _url("seed", seed)
		_solo_bots = clampi(int(_url("bots", "0")), 0, LocalRoom.BOT_NAMES.size())
		_diagnostics_requested = _url("debug", "0") == "1"
		quality = _url("quality", quality)
		props_on = _url("props", "1") != "0"
		entity_on = _url("entity", "1") != "0"
		join_arg = _url("join", "")
		name_arg = _url("name", "")
		pass_arg = _url("pass", "")
		tape_arg = _url("tape", "0") == "1"
		ready_arg = _url("ready", "1") != "0"
		automated = str(JavaScriptBridge.eval("(navigator.webdriver || /[?&]auto=1/.test(location.search)) ? 'y' : 'n'", true)) == "y"

## Static: the Hanging Ward's scene (client/ward/review.gd) adds the same keys when it opens on its own.
static func _add_actions() -> void:
	var keys := {"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "creep": [KEY_CTRL, KEY_C], "use": [KEY_F]}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k: Key in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)

## The tape picture every floor is drawn at (shared with the Hanging Ward's scene, client/ward/review.gd WF3).
static func make_picture() -> SubViewport:
	var picture := SubViewport.new()
	picture.size = Vector2i(480, 270)
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	picture.msaa_3d = Viewport.MSAA_DISABLED
	picture.positional_shadow_atlas_size = 2048
	picture.audio_listener_enable_3d = true
	return picture

## The screen that shows the picture through client/tape.gdshader (its material is the tape look's settings).
static func make_screen(picture: SubViewport) -> TextureRect:
	var shown := TextureRect.new()
	shown.texture = picture.get_texture()
	shown.set_anchors_preset(Control.PRESET_FULL_RECT)
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := ShaderMaterial.new()
	mat.shader = load("res://client/tape.gdshader")
	shown.material = mat
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shown

## The player's brightness on a tape screen's material: the tape's last step (client/tape.gdshader).
static func brightness_on(mat: ShaderMaterial, lv: int) -> void:
	var p := Brightness.params(lv)
	mat.set_shader_parameter("bright_lift", p["lift"])
	mat.set_shader_parameter("bright_gamma", p["gamma"])

func _build_view() -> void:
	sub = make_picture()
	add_child(sub)
	get_viewport().disable_3d = true
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.6)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.06, 0.06)
	env.fog_density = 0.035
	env.glow_enabled = quality == "full"
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 0.9
	we.environment = env
	sub.add_child(we)
	world = Node3D.new()
	world.name = "World"
	sub.add_child(world)
	cam = Camera3D.new()
	cam.fov = VFOV
	cam.near = 0.05
	cam.far = 60.0
	sub.add_child(cam)
	cam.current = true
	near_light = OmniLight3D.new()
	near_light.name = "NearLight"
	near_light.light_color = NEAR_LIGHT_COLOR
	near_light.omni_range = NEAR_LIGHT_REACH
	near_light.omni_attenuation = 1.6
	near_light.light_energy = 0.0
	near_light.light_specular = 0.2
	near_light.shadow_enabled = false
	near_light.visible = false
	cam.add_child(near_light)
	orderly = OrderlyView.new()
	orderly.name = "Orderly"
	sub.add_child(orderly)
	others = OthersView.new()
	others.name = "Others"
	sub.add_child(others)
	# The instrument, drawn into the picture so the tape lies over it.
	var layer := CanvasLayer.new()
	sub.add_child(layer)
	inst_view = InstrumentView.new()
	inst_view.size = Vector2(480, 270)
	layer.add_child(inst_view)
	screen = make_screen(sub)
	tape_mat = screen.material as ShaderMaterial
	add_child(screen)
	hide_view = HideView.new()
	hide_view.name = "HideView"
	add_child(hide_view)
	hide_view.setup(self, sub)
	# CS1: the caught scene's figure in the picture's world, its black, flash and bar over the picture, under the HUD.
	caught_scene = CaughtScene.new()
	sub.add_child(caught_scene)
	add_child(caught_scene.overlay)
	hud = Hud.new()
	add_child(hud)
	# Findables (FD10): the reader and the search's HUD bits, over the HUD.
	note_reader = NoteReaderScript.new()
	note_reader.name = "NoteReader"
	hud.add_child(note_reader)
	# The four-slot inventory (S1): the squares at the bottom, over the HUD.
	inv_view = InventoryViewScript.new()
	inv_view.name = "InventoryView"
	hud.add_child(inv_view)
	# The cabinet's card (S2b), over the squares.
	cab_view = CabinetViewScript.new()
	cab_view.name = "CabinetView"
	hud.add_child(cab_view)
	shop_view = ShopViewScript.new()
	shop_view.name = "ShopView"
	hud.add_child(shop_view)
	skills_view = SkillsViewScript.new()
	skills_view.name = "SkillsView"
	hud.add_child(skills_view)
	flare_view = FlareViewScript.new()
	add_child(flare_view)
	lamp_view = LampViewScript.new()
	hud.add_child(lamp_view)
	deal_view = DealViewScript.new()
	deal_view.name = "DealView"
	hud.add_child(deal_view)
	terminal_view = TerminalViewScript.new()
	terminal_view.name = "TerminalView"
	terminal_view.deal_view = deal_view
	terminal_view.hud_node = hud
	hud.add_child(terminal_view)
	# LOAD1: the warm-up's small picture shares the floor's world; the stand-by card lies over the picture and the HUD.
	warm_up = WarmUpScript.new()
	warm_up.name = "WarmUp"
	sub.add_child(warm_up)
	warm_up.setup(sub.find_world_3d())
	load_cover = LoadCover.new()
	load_cover.name = "LoadCover"
	add_child(load_cover)
	# LK1: the Esc menu on its own layer, above the HUD's counters, the noise meter and the host's panel.
	var menu_layer := CanvasLayer.new()
	menu_layer.name = "EscMenuLayer"
	menu_layer.layer = EscMenuScript.LAYER
	add_child(menu_layer)
	esc_menu = EscMenuScript.new()
	esc_menu.name = "EscMenu"
	menu_layer.add_child(esc_menu)
	esc_menu.chose.connect(_esc_chose)
	# HU2: the settings' tabs change the hints, the tape look and the brightness through the game's own calls.
	esc_menu.tabs.hints_get = func() -> bool: return announcer.hints.enabled
	esc_menu.tabs.hints_set = _set_hints
	esc_menu.tabs.tape_get = func() -> bool: return tape_look_on(tape_mat)
	esc_menu.tabs.tape_set = func(on: bool) -> void: tape_mat.set_shader_parameter("strength", 1.0 if on else 0.0)
	esc_menu.tabs.bright_apply = _apply_brightness
	split_view = SplitViewScript.new()
	split_view.name = "SplitView"
	sub.add_child(split_view)
	split_view.setup(hud)
	start = StartScreen.new()
	start.name = "StartScreen"
	add_child(start)
	start.alone_pressed.connect(_play_alone)
	start.playtest_available = OS.has_feature("windows")
	start.playtest_pressed.connect(_open_playtest)
	start.playtest_selected.connect(_select_playtest)
	start.join_pressed.connect(_join)
	start.back_pressed.connect(_back_to_title)
	start.start_pressed.connect(_lobby_start)
	start.leave_pressed.connect(_leave_room)
	start.screen_shown.connect(_on_screen_shown)
	start.ready_pressed.connect(_on_ready_pressed)
	start.start_on_pressed.connect(_on_start_on_pressed)
	start.watch_tape_pressed.connect(_watch_tape)
	start.tape_finished.connect(_on_tape_finished)
	kiosk = FaceKiosk.new()
	kiosk.name = "FaceKiosk"
	kiosk.remember = true
	add_child(kiosk)
	kiosk.changed.connect(_kiosk_changed)
	bright_card = BrightnessCard.new()
	bright_card.name = "BrightnessCard"
	bright_card.setting = brightness
	add_child(bright_card)
	bright_card.changed.connect(_apply_brightness)
	# Live settings (LS3): over everything, the game going on underneath.
	var panel_layer := CanvasLayer.new()
	panel_layer.layer = 50
	add_child(panel_layer)
	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	settings_panel.volume = volume
	settings_panel.caught_pref = caught_pref
	panel_layer.add_child(settings_panel)
	sfx = Sfx.new()
	add_child(sfx)
	var audio3d := Node3D.new()
	audio3d.name = "Audio3D"
	sub.add_child(audio3d)
	sfx.setup(audio3d)
	others.sfx = sfx
	announcer = Announcer.new()
	add_child(announcer)
	if terminal_view != null:
		terminal_view.voice = announcer

func _now() -> float:
	if _film_fps > 0.0:
		return _film_t
	return (Time.get_ticks_usec() - _t0_us) / 1000000.0

## This screen's clock in ms for what is shown for a while (notes, a catch's scene). AV7V: filmed (`film` on the test
## channel) it goes by the film's frames, as _now does: a scene of a second is a second of the film, however slowly the
## engine writes it.
func _ticks() -> int:
	if _film_fps > 0.0:
		return _film_ms0 + roundi((_film_t - _film_from) * 1000.0)
	return Time.get_ticks_msec()

var _film_ms0 := 0
var _film_from := 0.0

# --- the start screen and the room ----------------------------------------------------------------

func _show_start(which: String) -> void:
	_clear_solo_diagnostics()
	mode = which
	start.show_screen(which)
	hud.end_lines = []
	hud.tags = []
	hud.prompt = ""
	hud.subtitle = ""
	hud.osd_on = false
	hud.wheel_on = false
	hud.click_to_look = false
	wheel_open = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## The start screen moved on by itself (the face step to the form): keep the mode in step.
func _on_screen_shown(which: String) -> void:
	if which != "" and mode != "game":
		mode = which

## The host's tools (PT6): what F6 and F8 do, said once to the host of a shared room as a game starts. FT1: alone they
## are only on the controls card (F6 and F8 work there as ever).
const HOST_KEYS_ROOM := "YOU ARE THE HOST. F6 MOVES THE CREW, F8 CHANGES SETTINGS"
const F6_IN_ROOM := "THE FLOOR PICKER IS IN THE LOBBY: START ON"
const HOST_KEYS_MS := 6000

## A game played alone on this machine (Play Alone, with or without bots, or the sandbox), in a run.
func _solo_game() -> bool:
	return link != null and link.local and mode == "game"

## The host's line as a game starts: the host of a shared room; alone, or anyone else, nothing.
func _host_keys_line() -> String:
	if link == null or link.local or not bool(link.rc.is_host()):
		return ""
	return HOST_KEYS_ROOM

func _host_keys_notice() -> void:
	var line := _host_keys_line()
	if not line.is_empty():
		hud.note = line
		_note_until = _ticks() + HOST_KEYS_MS

## The controls card's F6 and F8 rows follow where they work (client/hud.gd menu_rows).
func _host_tools_hud() -> void:
	hud.f6_row = start.playtest_available and _solo_game()
	hud.f8_row = "" if link == null else ("host" if bool(link.rc.is_host()) else "guest")
	hud.hop_row = _hops_on()
	hud.lamp_row = mode == "game" and snap.get("lamps") != null   # FT1: only in a run with lamps

## F6: alone, the floor picker (a solo game becomes the sandbox when a floor is chosen); in a shared room, the
## host's MOVE THE CREW during a run (PT4-HOST: the whole crew rides to the floor chosen, the same run goes on); a
## guest, or anyone in the lobby, is told where the floor choice is.
func _f6_pressed() -> void:
	if link != null and not link.local:
		if mode == "game" and bool(link.rc.is_host()):
			_open_move_picker()
			return
		hud.note = F6_IN_ROOM if mode != "game" else F6_GUEST
		_note_until = _ticks() + 4000
		return
	_open_playtest()

# ---- PT4-HOST: the host moves the crew in a shared room (server/room.gd "moveTo"; sim/host_move.gd). ----------
const F6_GUEST := "ONLY THE HOST CAN MOVE THE CREW"
const MOVE_TITLE := "MOVE THE CREW"
const MOVE_SUBTITLE := "EVERYONE RIDES THERE NOW, DOWNED AND OUT TOO"
const MOVE_REFUSED := {"here": "THE CREW IS ALREADY ON THAT FLOOR", "ended": "THE RUN IS OVER", "practice": "NOT DURING PRACTICE",
	"off": "THIS SERVER DOES NOT ALLOW MOVING THE CREW", "host": "ONLY THE HOST CAN MOVE THE CREW"}
## Whether the picker on screen is the host's MOVE THE CREW (not the solo sandbox's).
var _move_picker := false
var _move_refusals_seen := 0
var _move_client: Object = null
var _move_seen := 0
## How long the move's line stays up (ms), and until when it does.
const MOVE_NOTE_MS := 6000
var _move_note_until := 0

## The floors the host can send the crew to from `here` (not the floor the crew is on), named as this run draws
## them: its deck and the day's seed. Floors 6 and 7 are the late floors (the Ward, the Reactor) when the run has
## them; from floor 8 all of cycle two when it has cycles. Each {"id", "label"} for the picker.
static func move_choices(seed_: String, deck: Array, here: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var late := deck.has(Places.REACTOR)
	var last := (LocalRoom.LAST_CYCLE_FLOOR if Places.cycles_in(deck) else Places.CYCLE_FLOORS) if late else Places.FIXED.size() - 1
	for depth in range(1, last + 1):
		if depth != here:
			out.append({"id": str(depth), "label": move_label(seed_, deck, depth)})
	return out

## "FLOOR 3 - THE ANNEX": floor `depth` as this run draws it.
static func move_label(seed_: String, deck: Array, depth: int) -> String:
	var place: Variant = &"ward" if deck.has(Places.REACTOR) and Places.local_depth(depth, deck) == 6 else Places.place_at(seed_, depth, deck)
	return "FLOOR %d - %s" % [depth, playtest_area(place)]

func _open_move_picker() -> void:
	var lc := link.client()
	if lc == null or lc.seed == null:
		return
	var w: Variant = lc.latest
	var here := int((w as Dictionary).get("depth", -1)) if w is Dictionary and str((w as Dictionary).get("phase", "")) != "riding" else -1
	start.playtest_choices.clear()
	start.playtest_choices.append({"id": "resume", "label": "RESUME"})
	start.playtest_choices.append_array(move_choices(str(lc.seed), lc.floor_deck, here))
	start.playtest_title = MOVE_TITLE
	start.playtest_subtitle = MOVE_SUBTITLE
	_move_picker = true
	hud.menu_on = false
	start.error = ""
	start.show_screen("playtest")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## A choice on the host's picker: RESUME, or a floor (the room is asked; everyone sees the line once it is taken).
func _move_chosen(id: String) -> void:
	_move_picker = false
	start.playtest_title = "HOST PLAYTEST"
	start.playtest_subtitle = StartScreen.PLAYTEST_SUBTITLE
	if id.is_valid_int() and link != null and not link.local:
		link.rc.move_to(int(id))
	_resume_playtest()

## The line every screen shows as the host's move is made ("hostMoved"), and the host's refusals.
func _host_moved_note(e: Dictionary, now: int) -> void:
	var lc := link.client() if link != null else null
	var to := int(e.get("depth", 0))
	var where := move_label(str(lc.seed), lc.floor_deck, to) if lc != null and lc.seed != null else "FLOOR %d" % to
	# Its own line high on the screen (hud.gd move_note_rect), never under a subtitle, for MOVE_NOTE_MS.
	hud.move_note = host_moved_line(where, link != null and bool(link.rc.is_host()))
	_move_note_until = now + MOVE_NOTE_MS

static func host_moved_line(where: String, mine: bool) -> String:
	return ("MOVING THE CREW TO " if mine else "THE HOST IS MOVING THE CREW TO ") + where

## Every frame in a shared room: the host's refusals, and the move's event read straight from the run's client (the
## frame that carries a new floor is not presented while the floor is built, so the line never waits on it).
func _host_move_tick() -> void:
	if hud.move_note != "" and _ticks() > _move_note_until:
		hud.move_note = ""
	if link == null or link.local or link.rc.get("move_refusals") == null:
		return
	var refusals: Array = link.rc.move_refusals
	if refusals.size() > _move_refusals_seen:
		_move_refusals_seen = refusals.size()
		hud.note = str(MOVE_REFUSED.get(str(refusals[-1]["why"]), "THE CREW CANNOT BE MOVED THERE NOW"))
		_note_until = _ticks() + 4000
	var lc := link.client()
	if lc == null:
		return
	if lc != _move_client:
		_move_client = lc
		_move_seen = lc.events.size()
	while _move_seen < lc.events.size():
		var e: Dictionary = lc.events[_move_seen]
		_move_seen += 1
		if str(e.get("type", "")) == "hostMoved":
			_host_moved_note(e, _ticks())
# ---- end of PT4-HOST ---------------------------------------------------------------------------------------

func _open_playtest() -> void:
	var from_game := _playtest_active or _solo_game()
	if not start.playtest_available or (mode != "title" and not from_game):
		return
	_move_picker = false
	start.playtest_title = "HOST PLAYTEST"
	start.playtest_subtitle = StartScreen.PLAYTEST_SUBTITLE
	start.playtest_choices.clear()
	if from_game:
		start.playtest_choices.append({"id": "resume", "label": "RESUME"})
	if _playtest_active:
		start.playtest_choices.append({"id": "restart", "label": "RESTART SELECTED AREA"})
	start.playtest_choices.append({"id": "orientation", "label": "CONTINUANCE PRACTICE"})
	for destination in LocalRoom.playtest_destinations(seed, Session.deck):
		var depth := int(destination["depth"])
		var area := playtest_area(destination["place"])
		var label := area if depth == 0 else "FLOOR %d - %s" % [depth, area]
		start.playtest_choices.append({"id": str(depth), "label": label})
	if not OS.has_feature("editor"):
		for id: String in PLAYTEST_REVIEWS:
			var review: Dictionary = PLAYTEST_REVIEWS[id]
			if FileAccess.file_exists(_review_pack_path(review)):
				start.playtest_choices.append({"id": id, "label": review["label"]})
	var exit_label := "END SANDBOX" if _playtest_active else "BACK TO TITLE"
	start.playtest_choices.append({"id": "title", "label": exit_label})
	menu_overlay = false
	hud.menu_on = false
	start.error = ""
	start.show_screen("playtest")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _resume_playtest() -> void:
	start.show_screen("")
	_esc_menu = false
	if not automated:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _select_playtest(id: String) -> void:
	if start.screen != "playtest":
		return
	if _move_picker:
		_move_chosen(id)
		return
	match id:
		"title":
			_back_to_title()
			return
		"resume":
			_resume_playtest()
			return
	if PLAYTEST_REVIEWS.has(id) and not OS.has_feature("editor"):
		if _playtest_review_pid > 0 and OS.is_process_running(_playtest_review_pid):
			start.error = "CLOSE THE OPEN PROTOTYPE FIRST"
			return
		var exe := OS.get_executable_path()
		var review: Dictionary = PLAYTEST_REVIEWS[id]
		start.error = ""
		if FileAccess.file_exists(_review_pack_path(review)):
			_playtest_review_pid = OS.create_process(exe, PackedStringArray(["--", "owner_review=" + id]))
		else:
			_playtest_review_pid = -1
		if _playtest_review_pid < 0:
			start.error = "COULD NOT OPEN PROTOTYPE"
		return
	var practice := id == "orientation" or (id == "restart" and _playtest_orientation)
	if not practice and not id.is_valid_int() and id != "restart":
		return
	var depth := 1 if practice else (_playtest_selection if id == "restart" else int(id))
	var lr := LocalRoom.new()
	var face := start.face_code
	var player_name := start.player_name if not start.player_name.is_empty() else "YOU"
	# DG0: with the test channel (testport=) a floor picked here gets the crew bots asked for (bots=N), so a look
	# script can stand a friend (`standin`); a real game's floor picker stays alone.
	lr.open_local(seed, player_name, entity_on, face, _solo_bots if _test_port > 0 and not practice else 0)
	if not practice:
		_configure_campaign_trades(lr)
	# The host's changed settings go with the jump (in memory: the sandbox saves none).
	var carried: Dictionary = (link.rc as LocalRoom).desk.asked if link != null and link.rc is LocalRoom else {}
	if practice:
		lr.start_orientation(carried)
	elif not lr.start_playtest(depth, carried):
		start.error = "THAT FLOOR IS UNAVAILABLE"
		return
	if not _playtest_active:
		_playtest_face = face
		_playtest_hints = announcer.hints.to_save().duplicate(true)
		_playtest_hint_persist = announcer.persist
		announcer.persist = false
		kiosk.remember = false
	if link != null:
		link.rc.leave()
	_clear_world()
	_playtest_active = true
	_playtest_selection = depth
	_playtest_orientation = practice
	link = PlayLink.new(lr, true)
	_enter_game()
	if practice:
		hud.note = "CONTINUANCE PRACTICE"
		_note_until = _ticks() + 4000

func _configure_campaign_trades(lr: LocalRoom) -> void:
	var full_deck := Session.deck == Places.FULL
	lr.badge_search = full_deck and _badge_search
	lr.quick_fingers = full_deck and _quick_fingers
	lr.long_burn = full_deck and _long_burn
	lr.field_dressing = full_deck and _field_dressing
	lr.steady_gaze = full_deck and _steady_gaze
	lr.throwing_arm = full_deck and _throwing_arm

## "Play alone": a room on this machine, a run at once.
func _play_alone() -> void:
	var lr := LocalRoom.new()
	var nm := start.player_name if not start.player_name.is_empty() else "YOU"
	lr.open_local(seed, nm, entity_on, start.face_code, _solo_bots)
	# The game's run is a run of days: BANK rides up to the prison, bed starts the next day.
	lr.days = true
	lr.orientation_campaign = not automated if _orientation_campaign == null else bool(_orientation_campaign)
	_configure_campaign_trades(lr)
	# Live settings: alone, the player's own changes are kept in user://settings.json (none under automation).
	lr.open_settings("" if automated else LocalRoom.SETTINGS_FILE)
	if not automated:
		lr.solo_profile_path = LocalRoom.PROFILE_FILE
	link = PlayLink.new(lr, true)
	start.error = ""
	_tape_decided = false
	if automated and ready_arg and not tape_arg:
		# Under automation READY is pressed at once (the scripted playthroughs start in the car as before).
		lr.set_ready(true)
		_enter_game()

## "Join friends": the form's Join.
func _join(address: String, player_name: String, passphrase: String) -> void:
	var url := ws_url(address)
	var rc := RoomClient.new()
	if automated:
		rc.profile_directory = ""
	var err := rc.connect_to(url, passphrase, player_name, start.face_code)
	if err != OK:
		start.error = "THAT ADDRESS DOES NOT LOOK RIGHT: " + url.to_upper()
		_show_start("join")
		return
	print("joining %s as %s" % [url, player_name])
	rc.delay = delay_arg
	link = PlayLink.new(rc, false)
	_tape_decided = false
	_connect_at = _now()
	_ever_connected = false
	_leaving = false
	_show_start("connecting")

## An address as a friend types it: ws:// or wss:// kept; http(s):// turned into ws(s)://; a bare host
## gets ws:// on a home network (localhost, 127.x, 10.x, 192.168.x, 172.16-31.x, a name with no dot)
## and wss:// otherwise.
static func ws_url(address: String) -> String:
	var a := address.strip_edges()
	if a.begins_with("http://"):
		return "ws://" + a.substr(7)
	if a.begins_with("https://"):
		return "wss://" + a.substr(8)
	if a.contains("://"):
		return a
	var host := a.get_slice("/", 0).get_slice(":", 0)
	var home := host == "localhost" or host.begins_with("127.") or host.begins_with("10.") or host.begins_with("192.168.") or not host.contains(".")
	if host.begins_with("172.") and host.get_slice(".", 1).is_valid_int():
		var b := int(host.get_slice(".", 1))
		home = home or (b >= 16 and b <= 31)
	return ("ws://" if home else "wss://") + a

func _back_to_title() -> void:
	if _playtest_active:
		_playtest_active = false
		_playtest_selection = -1
		_playtest_orientation = false
		start.face_code = _playtest_face
		kiosk.remember = true
		announcer.hints.from_save(_playtest_hints)
		announcer.persist = _playtest_hint_persist
	if link != null:
		_leaving = true
		link.rc.leave()
		link = null
	_drop_first()
	_clear_world()
	start.error = ""   # the error belonged to the join form the player just left
	_show_start("title")

## The host's START WITHOUT (the room ignores it from anyone else, or before 30 s).
func _lobby_start() -> void:
	if link != null:
		link.rc.start_run()

## HP1: the host's START ON in a shared room (the room checks it is the host's and a floor it offers).
func _on_start_on_pressed(depth: int) -> void:
	if link != null and not link.local:
		link.rc.set_start_on(depth)

## HP1: START ON's choices: the normal start, then the solo picker's floors for the game's deck
## (net/local_room.gd playtest_destinations, so the two never drift), labelled as the solo picker labels them.
static func start_on_choices() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"depth": -1, "label": "THE NORMAL START"}]
	for destination in LocalRoom.playtest_destinations("", Places.FULL):
		var depth := int(destination["depth"])
		out.append({"depth": depth, "label": "THE " + playtest_area(destination["place"])})
	return out

## I'M READY (or undone) on the card.
func _on_ready_pressed(on: bool) -> void:
	if link != null:
		link.rc.set_ready(on)

## WATCH THE TAPE on Ready-up: not ready while it plays (the others see WATCHING THE TAPE).
func _watch_tape() -> void:
	if link == null:
		return
	start.my_ready = false
	link.rc.set_ready(false, true)
	mode = "tape"
	start.play_tape()

func _on_tape_finished(_skipped: bool) -> void:
	if link != null:
		link.rc.set_ready(false)
		start.my_ready = false
		_show_start("lobby")

## FD6: whether this screen shows the run: only after this player's own READY, and once the room has put
## them in it (a late joiner waits on Ready-up for the next stop). Never on the room's running flag alone.
static func run_view_on(my_ready: bool, _run_on: bool, playing: bool) -> bool:
	return my_ready and playing

## Before the run: the tape the first time, then Ready-up, kept in step with the room.
func _pre_run(rc: RoomClient, now: float) -> void:
	if not _tape_decided:
		# The brightness card first (a first launch), then the tape: it waits until the card is done.
		if _bright_due or bright_card.is_open():
			return
		_tape_decided = true
		if StartScreen.wants_tape(start.tape_seen, automated, tape_arg):
			rc.set_ready(false, true)
			_clear_world()
			menu_overlay = false
			mode = "tape"
			start.play_tape()
			return
	if mode == "tape":
		return
	if mode != "lobby":
		_clear_world()
		menu_overlay = false
		_first_over = false
		_show_start("lobby")
	start.people = rc.people
	start.my_id = rc.my_id
	start.run_on = rc.run_on
	start.host_id = rc.host_id
	start.my_ready = rc.my_ready
	start.count_left = rc.start_at - now if rc.start_at >= 0.0 and not rc.run_on else -1.0
	start.without_ok = rc.host_id == rc.my_id and rc.without_at >= 0.0 and now >= rc.without_at and not rc.run_on
	start.run_depth = rc.run_depth if rc.run_on else -1
	start.run_practice = rc.run_on and rc.orientation_active
	# HP1: a shared room's START ON (a solo room has the title's HOST PLAYTEST instead).
	var shared := link != null and not link.local
	if shared and start.start_on_choices.is_empty():
		start.start_on_choices = start_on_choices()
	start.start_on = int(rc.get("start_on")) if shared and rc.get("start_on") != null else -1
	start.start_on_host = shared and rc.host_id == rc.my_id and not rc.run_on
	_warm_first(AHEAD_LOBBY_US)

func _leave_room() -> void:
	_back_to_title()

func _enter_game() -> void:
	# The tape and the controls card came before this (_pre_run, start_screen.gd); the run is on for this player.
	mode = "game"
	start.show_screen("")
	menu_overlay = false
	hud.osd_on = true
	if link != null and SoloDiagnostics.allowed(_diagnostics_requested, link.rc) and _solo_diagnostics == null:
		_solo_diagnostics = SoloDiagnostics.new()
		_solo_diagnostics.name = "SoloDiagnostics"
		hud.add_child(_solo_diagnostics)
	snap = {}
	_reel_skip_at = null
	_remission_index = -1
	_remission_readable = false
	_client_seen = null
	_esc_menu = false
	_entry = {"enteredUnix": Time.get_unix_time_from_system() * 1000.0, "enteredAt": _now(), "menuEarly": false, "voiceEarly": false}
	# The desktop takes the mouse on entering, so the controls menu does not cover the car (it stays on Esc).
	# The browser needs a click for that: CLICK TO LOOK shows instead. Never under automation.
	if not automated and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_host_keys_notice()

## Plain words for why the connection closed.
func _close_words(code: int) -> String:
	match code:
		4001:
			return "WRONG PASSPHRASE. ASK WHOEVER RUNS THE SERVER FOR TONIGHT'S."
		4002:
			return "THE ROOM IS FULL: 8 PLAYERS ARE IN."
		4003, 4004, 4005, 4006:
			return "THE SERVER DROPPED THIS GAME: CODE %d." % code
		4007:
			return BuildInfo.OUT_OF_DATE.to_upper()
	if not _ever_connected:
		return "CANNOT REACH THE SERVER. CHECK THE ADDRESS. AFTER WRONG PASSPHRASES IT REFUSES THIS PC FOR UP TO A MINUTE."
	if code == 1001:
		return "THE SERVER STOPPED."
	return "CONNECTION LOST."

func _clear_solo_diagnostics() -> void:
	if _solo_diagnostics != null:
		_solo_diagnostics.hide()
		_solo_diagnostics.queue_free()
		_solo_diagnostics = null

func _clear_world() -> void:
	_drop_ahead()
	_held = {}
	kiosk.close()
	_clear_solo_diagnostics()
	for c: Node in world.get_children():
		c.queue_free()
	level = null
	lift = null
	built_depth = -1
	orderly.call(&"reset")
	others.clear()
	if split_view != null:
		split_view.clear()
	snap = {}
	_reel_skip_at = null
	_remission_readable = false
	sfx.ride(false)
	sfx.set_hum(0.0)
	sfx.update(0.0, {}, null, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO)
	sfx.clear_floor()
	hide_view.reset()
	down_view.reset()
	_down_note = ""
	crew_watch.clear()
	cam_feed.reset()
	_ward_caught_at = -1.0
	_stop_caught_scene()
	announcer.drop_grab()
	search_view.reset()
	note_reader.close()
	inv_view.reset()
	_night_bag = []
	spots_root = null
	marks_view = null
	annex_notes_view = null
	annex_note_focus = {}
	mark_peel.reset()
	peel_target = -1
	pending_peel = -1
	pending_mark = false
	hud.mark_line = ""
	_warm_wait = -1
	_seen_phase = ""
	warm_up.stop()
	_drop_next_resident()
	load_cover.drop()

# --- runs and floors ----------------------------------------------------------------------------

## A run has begun on this screen (alone or with friends): the presentation starts fresh.
func _on_new_run() -> void:
	_drop_ahead()
	_drop_next_resident()
	_held = {}
	_ward_wire_seen = null
	hint_cues.reset()
	pitch = 0.0
	_looked_since_ride = false
	raise_latch = false
	ending = {}
	end_shown_at = -1
	hud.end_lines = []
	caught_at = -1
	_annex_note_at = -1
	left_at = -1
	ride_started = -1
	prev_bell_left = BOARD_TIME
	built_depth = -1
	others.clear()
	sfx.ride(false)
	hud.set_seed(str(link.client().seed) if link.client().seed != null else seed)
	quota_view.reset()
	job_view.reset()
	announcer.brief("")   # BC2: a run left before it was shown
	first_steps.reset()
	down_view.reset()
	_down_note = ""
	crew_watch.clear()
	cam_feed.reset()
	_ward_caught_at = -1.0
	search_view.reset()
	note_reader.close()
	inv_view.reset()
	_night_bag = []
	_inv_want = -1
	_finds_seen = false
	_turn_until = -1
	_stop_caught_scene()
	announcer.drop_grab()
	# LOAD1: the run's first floor gets the stand-by card (no ride hides it).
	_seen_phase = ""
	# The welcome is held WELCOME_HOLD seconds (the car and the crew first, then the voice). In a browser
	# nothing is heard before the first click or key (autoplay rules): it also waits for one.
	_welcome_armed = true
	_welcome_due = -1.0
	_welcome_pending = not _gesture and OS.has_feature("web")

## Alone: a new run (the end screen's key, the test hook).
func _new_run() -> void:
	if link == null or not link.local:
		return
	link.rc.start_run()

func _build_floor(plan: Dictionary) -> void:
	var build_us := Time.get_ticks_usec()
	# SPD3: the floor made on the ride, if it is this very one and all of it stands; else it is made here, as ever.
	var ready := _ahead_is(plan) and (_ahead["job"] as BuildAhead).done
	if not ready:
		_drop_ahead()
	for c: Node in world.get_children():
		if not ready or c != _ahead.get("ward"):
			c.queue_free()
	var made_cams: Variant = _ahead.get("cams")
	if ready:
		level = _ahead["level"]
		_ahead.erase("level")
		if _ahead.get("ward") == null:
			_drop_ahead()
		world.add_child(level)
	else:
		level = _new_level()
		world.add_child(level)
		if _on_native_ward():
			level.build_bare(plan, str(snap.get("seed", seed)))
		else:
			level.build(plan, str(snap.get("seed", seed)), link.plan, link.hides)
	# CAM1: the floor's security cameras, drawn for everyone (under the level: hidden where it is, as on the Ward).
	var cams: Array[Dictionary] = []
	if not level.bare and link.plan != null and str(link.plan.place) == str(plan.get("place", "")):
		cams = made_cams if ready and made_cams != null else Cameras.for_plan(link.plan)
	cam_feed.use_plan(level, cams, int(plan["depth"]))
	if level.has_meta(&"station"):
		level.get_meta(&"station").call(&"follow", link, sfx)
	marks_view = null
	annex_notes_view = null
	annex_note_focus = {}
	mark_peel.reset()
	peel_target = -1
	pending_peel = -1
	if note_reader.wall_text != "":
		note_reader.close()
	if str(plan.get("place", "")) == "annex":
		marks_view = MarksView.new()
		level.add_child(marks_view)
		annex_notes_view = AnnexNotesView.new()
		level.add_child(annex_notes_view)
	sfx.set_floor(plan, str(snap.get("seed", seed)))
	# A place's own fog and footsteps (the Arboretum's: client/arboretum_view.gd).
	env.fog_light_color = level.get_meta(&"fog_color", Color(0.05, 0.06, 0.06))
	env.fog_density = float(level.get_meta(&"fog_density", 0.035))
	sfx.step_hook = Callable(level.get_meta(&"arboretum"), "step_at") if level.has_meta(&"arboretum") else Callable()
	lift = Lift.new()
	lift.name = "Lift"
	world.add_child(lift)
	lift.build(plan["car"], level.lift_left_wall())
	lift.set_doors(false, true)
	lift.set_faces(link.crew_faces())
	_use_resident(plan)
	hide_view.reset()
	spots_root = Node3D.new()
	spots_root.name = "RedSpots"
	world.add_child(spots_root)
	built_depth = int(plan["depth"])
	level.set_emergency(0.0)
	level.set_light_level(1.0)
	_frame_tag("build:%s:%d" % [str(plan.get("place", "")), (Time.get_ticks_usec() - build_us) / 1000])
	_load_begin(int(plan["depth"]), str(plan.get("place", "")))
	if str(plan.get("place", "")) != "orientation":
		_first_over = true
		_drop_first()
	print("floor %d built: %d lights, %d flickering, %d emergency, %d props (%d overturned)" % [built_depth, level.main_lights.size(), level.flickers.size(), level.emergency_lights.size(), level.props_placed, level.props_overturned])

# --- SPD3: a floor made ahead (client/build_ahead.gd) --------------------------------------------
#
# The floor the car is riding to is made while it rides, a few milliseconds a frame, outside the tree (_ahead_on_ride);
# _build_floor puts it up when the host says the crew is there. A floor that no ride led to (the run's first, the host's
# move), or one the ride was too short for, is made behind the shut doors (_arrive). The doors keep the host's time: once
# they open, what is left is done in that frame, as all of it always was.

## How long a frame may work at it, in microseconds: on the ride, on the ride once it is nearly over, there, and there
## under the stand-by card (no ride led here, so all of it is still to do and the doors open in a second).
const AHEAD_US := 8000
const AHEAD_LATE_US := 16000
const AHEAD_THERE_US := 40000
const AHEAD_CARD_US := 150000
const AHEAD_LATE_MS := 3500
## The same on Ready-up, at a floor like the first one (_warm_first), and at the first one under practice's card.
const AHEAD_LOBBY_US := 6000
const AHEAD_PRACTICE_US := 80000
## {key, since, job, floor (play_link.gd next_floor), level, looks, text, cams, and on a Ward ward (its WardFloor)}, or empty.
var _ahead := {}
## What the host said once (the plan, a placement, events) while the floor is still being made behind the shut doors.
var _held := {}
## The layout options of the last Ward here (WG1), the best guess for the next one's.
var _ward_wire_seen: Variant = null
## The throwaway floor of _warm_first: {link, job, floor, level}, or empty; over for this run once a real one stands.
var _first := {}
var _first_over := false

func _new_level() -> Level:
	var lv := Level.new()
	lv.name = "Level"
	lv.shadows = quality == "full"
	lv.props_on = props_on
	return lv

func _on_native_ward() -> bool:
	var c := link.client() if link != null else null
	return c != null and ward_native_on(c.latest)

## Whether what is made ahead is the floor of `plan` as it would be made now.
func _ahead_is(plan: Dictionary) -> bool:
	if _ahead.is_empty() or not _ahead.has("floor") or not is_same((_ahead["floor"] as Dictionary)["dict"], plan):
		return false
	var lv: Level = _ahead.get("level")
	return lv != null and lv.bare == _on_native_ward() and _ahead["looks"] == [quality, props_on] and str(_ahead["text"]) == str(snap.get("seed", seed))

func _drop_ahead() -> void:
	if _ahead.is_empty():
		return
	var lv: Variant = _ahead.get("level")
	var wf: Variant = _ahead.get("ward")
	# The work first: with its signal gone, no function that waits on it ever goes on. (The steps hold this dictionary.)
	_ahead.clear()
	_ahead = {}
	if is_instance_valid(lv):
		(lv as Node).free()
	if is_instance_valid(wf):
		if (wf as Node).is_inside_tree():
			(wf as Node).queue_free()
		else:
			(wf as Node).free()

## Begins a floor: `first` puts play_link.gd's next_floor in the dictionary it is given; `ward` is [seed, layout wire] of
## the Hanging Ward played there, whose floor plan is not drawn, or empty.
func _begin_ahead(key: Array, first: Callable, ward: Array) -> void:
	_drop_ahead()
	var a := {"key": key, "since": _now()}
	_ahead = a
	var steps: Array[Callable] = [first.bind(a), _ahead_level.bind(a, not ward.is_empty()), _ahead_dangers.bind(a, not ward.is_empty())]
	if not ward.is_empty():
		steps.append(_ahead_ward.bind(a, int(ward[0]), ward[1]))
	a["job"] = BuildAhead.new(steps)

func _ahead_floor(a: Dictionary, seed_text: String, depth: int, solid: bool, layout: bool, floor_deck: Array[StringName], dense: bool) -> void:
	await link.make_next(seed_text, depth, solid, layout, floor_deck, dense)
	a["floor"] = link.next_floor

func _ahead_level(a: Dictionary, bare: bool) -> void:
	var made: Dictionary = a["floor"]
	var lv := _new_level()
	a["level"] = lv
	a["looks"] = [quality, props_on]
	a["text"] = str(snap.get("seed", seed))
	if bare:
		lv.build_bare(made["dict"], a["text"])
		return
	await lv.build(made["dict"], a["text"], made["plan"], made["hides"])
	if BuildAhead.due(): await BuildAhead.next()
	# CAM1: its security cameras, room by room.
	var its: Dictionary = {}
	var p: Object = made["plan"]
	if p.place != &"prison" and p.place != &"orientation":
		var blocks := Cameras._blocks(p, [])
		for i: int in p.rooms.size():
			if BuildAhead.due(): await BuildAhead.next()
			its[i] = Cameras.room_at(p, blocks, i)
	a["cams"] = Cameras.for_plan(p, [], its)

## The scripts and models of what can live there, read from disk one kind a frame; the views themselves are made once the
## host has said what does (client/dangers/dangers_view.gd). Only while there is time: once the crew is there, the rest waits
## for what the host says.
func _ahead_dangers(a: Dictionary, on_ward: bool) -> void:
	var place := "ward" if on_ward else str((a["floor"]["dict"] as Dictionary).get("place", ""))
	for kind: StringName in DangersView.Registry.VIEWS:
		var info: Dictionary = DangersSim.info(kind)
		if not bool(info.get("test_only", false)) and (info.get("places", []) as Array).has(place):
			if BuildAhead.due(): await BuildAhead.next()
			if a.has("there"):
				return
			DangersView.Registry.script_of(kind)
			for sound: String in DangersView.Registry.sounds_of(kind):
				if BuildAhead.due(): await BuildAhead.next()
				if a.has("there"):
					return
				DangersView.Registry.script_of(kind).call(&"_sound", sound)

## A run's own first floor cannot be made before the run: its seed is drawn when the run begins (server/room.gd), and the
## doors open a second later, or three after the practice floor's ride. But half of what it takes is reading files and
## painting pictures that every such floor uses. So while the crew stands on Ready-up a floor of the same place is made from
## a seed of its own, shown to nobody, and kept until the real one stands: what it has read, the real one finds.
func _warm_first(us: int) -> void:
	if _first_over or link == null:
		return
	if _first.get("link") != link:
		_drop_first()
		var a := {"link": link}
		_first = a
		a["job"] = BuildAhead.new([_ahead_floor.bind(a, "first", 1, true, true, [] as Array[StringName], false), _ahead_level.bind(a, false), _ahead_dangers.bind(a, false)] as Array[Callable])
	(_first["job"] as BuildAhead).work(us)

func _drop_first() -> void:
	var lv: Variant = _first.get("level")
	_first.clear()
	_first = {}
	if is_instance_valid(lv):
		(lv as Node).free()

## The Ward's world is made in the tree (it reads its own places there), unseen and standing still until it is taken.
func _ahead_ward(a: Dictionary, seed_value: int, wire: Array) -> void:
	var wf := WardFloor.new()
	wf.name = "WardFloor"
	wf.visible = false
	wf.process_mode = Node.PROCESS_MODE_DISABLED
	a["ward"] = wf
	wf.depth = int((a["floor"]["dict"] as Dictionary).get("depth", 0))   # WEAR4: how worn its houses are
	wf.setup(seed_value, ResourceLoader.exists(WardFloor.View.RIGGER_PATH), 0, wire)
	if BuildAhead.due(): await BuildAhead.next()
	world.add_child(wf)
	while wf.view != null and not wf.view.made:
		await BuildAhead.next()

## Every frame of a ride: the next few milliseconds of the floor it goes to. The practice floor's own ride is short, and
## the floor after it is known from the start: that one is begun under the stand-by card, before practice can be seen.
func _ahead_on_ride() -> void:
	var phase := str(snap.get("phase", ""))
	var practice := phase == "arriving" and level != null and link != null and str(link.plan_dict.get("place", "")) == "orientation" \
		and load_cover.covering()
	if (phase != "riding" and not practice) or not _held.is_empty():
		return
	var c := link.client() if link != null else null
	if c == null or not c.latest is Dictionary:
		return
	var latest: Dictionary = c.latest
	# (The newest snapshot may be there already while the picture still rides.)
	if str(latest.get("phase", "")) == phase and int(latest.get("depth", 0)) == int(snap.get("depth", 0)) and (not practice or c.orientation_prelude):
		var depth := 0 if bool(snap.get("goingUp", false)) else ride_next(latest, int(latest.get("depth", 0)))
		var floor_deck := c.placed_deck()
		var solid: Variant = latest.get("solid")
		if c.orientation_prelude:
			# Practice has no furniture; the floors after it have what every room has (server/room.gd). Guessed wrong, the
			# floor is made on arrival.
			floor_deck = c.floor_deck
			solid = Protocol.SOLID_RESTORED
		var ward: Array = []
		if depth > 0 and Places.local_depth(depth, floor_deck if not floor_deck.is_empty() else Session.deck) == LocalRoom.HostRules.WARD_DEPTH:
			ward = [str(c.seed).hash(), _ward_wire_guess(c)]
		var key := [str(c.seed), depth, solid, floor_deck, c.garden_dense, quality, props_on, ward]
		if _ahead.is_empty() or _ahead["key"] != key:
			_begin_ahead(key, _ahead_floor.bind(str(c.seed), depth, solid != null, solid == Protocol.SOLID_RESTORED, floor_deck, c.garden_dense), ward)
	if practice and not _ahead.is_empty():
		(_ahead["job"] as BuildAhead).work(AHEAD_PRACTICE_US)
	elif not _ahead.is_empty():
		# (The ride from the practice floor is half as long as the others.)
		(_ahead["job"] as BuildAhead).work(AHEAD_US if _now() - int(_ahead["since"]) < AHEAD_LATE_MS and not c.orientation_prelude else AHEAD_LATE_US)

## ENTRY2: once all of the floor ahead stands, the materials of who lives there are drawn while the doors are shut
## (client/warm_up.gd start_ahead), or the first look at it would stop the picture on the open floor while they compile.
## The figure for it is one of its own, hidden and standing still beside the warm-up's boxes far under every floor: never
## in the car's picture, and it makes no sound. It is kept until the floor's own is made, so that what was compiled stays.
var _next_resident: Node3D = null

func _resident_on_ride() -> void:
	if not _warm_on or str(snap.get("phase", "")) != "riding" or load_cover.covering() or _ahead.is_empty() or _ahead.has("drawn") \
			or not (_ahead["job"] as BuildAhead).done:
		return
	_ahead["drawn"] = true
	_drop_next_resident()
	var who := _resident_of_ahead()
	if who != null:
		warm_up.start_ahead(who)

## Who lives on the floor made ahead: the Ward's Rigger stands in what was made; for anyone else a view is
## made (the Reactor's crew make their figures only in the tree). Null where nobody lives.
func _resident_of_ahead() -> Node:
	var ward: Variant = _ahead.get("ward")
	if is_instance_valid(ward):
		return (ward as WardFloor).view.rigger
	var place := str((_ahead["floor"]["dict"] as Dictionary).get("place", ""))
	if place != "reactor":
		if Places.resident(StringName(place)).name == "":
			return null
		if resident_kind(place) == _resident_kind:
			return orderly
	_next_resident = Node3D.new()
	_next_resident.name = "NextResident"
	_next_resident.visible = false
	_next_resident.process_mode = Node.PROCESS_MODE_DISABLED
	_next_resident.add_child(CrewFour.new() if place == "reactor" else _new_resident(resident_kind(place)))
	warm_up.stage.add_child(_next_resident)
	return _next_resident

func _drop_next_resident() -> void:
	if is_instance_valid(_next_resident):
		if warm_up.riding:
			warm_up.stop()
		_next_resident.queue_free()
	_next_resident = null

## The figures that live on the floor that stands, each where it is.
func _residents_here() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if is_instance_valid(_ward_floor):
		if _ward_floor.view != null and is_instance_valid(_ward_floor.view.rigger):
			out.append(_ward_floor.view.rigger)
		return out
	var four := level.find_child("StationCrew", true, false) if level != null else null
	if four != null:
		for f: Node in four.get_children():
			if f is Node3D:
				out.append(f)
	elif not _no_resident:
		out.append(orderly)
		if orderly2 != null:
			out.append(orderly2)
	return out

func _ward_wire_guess(c: Variant) -> Array:
	if _ward_wire_seen is Array:
		return _ward_wire_seen
	var options := WardFloor.Layout.options(c.tuning, true)
	options["homes"] = 1
	options["stairs"] = 1
	return WardFloor.Layout.to_wire(options)

## The host says the crew is at a new floor (`s.plan`), or was a moment ago: true once the floor can be put up. Until then
## the old picture stays (the shut car, or the stand-by card), and what the host says only once is kept.
func _arrive(s: Dictionary) -> bool:
	for k: String in ["plan", "placed"]:
		if s.has(k) and s[k] != null:
			_held[k] = s[k]
	for k: String in ["events", "emotes"]:
		_held[k] = (_held.get(k, []) as Array) + (s.get(k, []) as Array)
	var plan: Dictionary = _held.get("plan", link.plan_dict)
	var ward: Array = []
	if _on_native_ward():
		var block: Dictionary = link.client().latest["ward"]
		ward = [int(block["seed"]), block["layout"] if block.get("layout") is Array else []]
	if not _ahead_is(plan) or (_ahead["key"] as Array).back() != ward:
		var made := {"dict": plan, "plan": link.plan, "hides": link.hides}
		_begin_ahead([ward], func(a: Dictionary) -> void: a["floor"] = made, ward)
	_ahead["there"] = true
	var job: BuildAhead = _ahead["job"]
	if LoadCover.allowed(str(s.get("phase", "")), true):
		var card := _seen_phase != "riding"
		if not job.work(AHEAD_CARD_US if card else AHEAD_THERE_US):
			if card:
				load_cover.raise(_now(), LoadCover.words_for(int(plan["depth"]), str(plan.get("place", ""))), true)
			return false
	else:
		job.finish()   # the doors are open
	s.merge(_held, true)
	s["plan"] = plan
	_held = {}
	return true

## THE one place the resident's view is chosen, by the plan's place: the Annex's is the Temp
## (client/temp_view.gd, with its own stapler click, so the trolley squeak stays the Orderly's), anywhere
## else the Orderly. The Playroom's Minder gets its own line here.
## LOAD1: a floor was just built (or the Ward's scene made): its warm-up starts in two frames (once the dangers' views
## and the first poses exist), and the stand-by card goes up unless a ride brought the crew here (its doors hide it).
func _load_begin(depth: int, place: String) -> void:
	_warm_wait = 2 if _warm_on else -1
	warm_up.stop()
	if _seen_phase != "riding":
		load_cover.raise(_now(), LoadCover.words_for(depth, place), LoadCover.allowed(str(snap.get("phase", "")), true))
		_frame_tag("cover:up")

## LOAD1, every drawn game frame: the warm-up's next batch, and the card's state (lifted when the warm-up is done, at its
## cap, or at once when the doors open).
func _load_frame() -> void:
	var phase := str(snap.get("phase", ""))
	if _warm_wait > 0:
		_warm_wait -= 1
		if _warm_wait == 0:
			warm_up.start(sub, cam.global_transform, _residents_here())
			_frame_tag("warm:%d" % warm_up.left())
	# Never past the doors: once the floor can be seen and walked, what is left is drawn as it comes into view.
	if not LoadCover.allowed(phase, true) and (not warm_up.done or _warm_wait > 0):
		warm_up.stop()
		_warm_wait = -1
		_frame_tag("warm:stopped")
	warm_up.step()
	# The tape look's strength (null until a setting changes it: the shader's own 1.0).
	load_cover.tape = tape_look_on(tape_mat)
	var was := load_cover.state
	load_cover.tick(_now(), LoadCover.allowed(phase, true), _warm_wait > 0 or not warm_up.done or not _held.is_empty())
	if was != load_cover.state:
		_frame_tag("cover:" + load_cover.state)
	if _held.is_empty():
		_seen_phase = phase

static func resident_kind(place: String) -> String:
	match place:
		"annex":
			return "temp"
		"playroom":  # the Minder (client/minder_view.gd): not Stillness, so it follows the un-held pose
			return "minder"
		"arboretum":  # the Groundskeeper (client/groundskeeper_view.gd): it hears; looking does nothing
			return "groundskeeper"
		"orientation":
			return "orientation"
	return "orderly"

static func _new_resident(kind: String) -> Node3D:
	match kind:
		"temp": return TempView.new()
		"minder": return MinderView.new()
		"groundskeeper": return GroundskeeperView.new()
		"orientation": return OrientationView.new()
	return OrderlyView.new()

func _use_resident(plan: Dictionary) -> void:
	_annex_note_at = -1
	var kind := resident_kind(str(plan.get("place", "")))
	# The prison has no resident (Places.resident names none): nothing is drawn there.
	_no_resident = Places.resident(StringName(str(plan.get("place", "")))).name == "" or str(plan.get("place", "")) == "reactor"
	if kind != _resident_kind:
		var view := _new_resident(kind)
		view.name = kind.capitalize()
		orderly.queue_free()
		orderly = view
		sub.add_child(view)
		_resident_kind = kind
	_drop_next_resident()
	orderly.call(&"reset")
	if orderly is OrderlyView:
		(orderly as OrderlyView).set_floor(link.plan, level.pieces)
	if orderly is TempView:
		(orderly as TempView).set_crew(str(snap.get("seed", seed)), link.crew_faces())
		(orderly as TempView).set_floor(link.plan, level)
	if orderly is MinderView:
		(orderly as MinderView).set_floor(link.plan, level)
		(orderly as MinderView).follow(link)
	if kind == "groundskeeper":
		orderly.call(&"set_floor", level)
	# CS1: this floor's caught scene, built now so a catch never waits for a model to load.
	if caught_scene != null:
		_stop_caught_scene()
		var scene_kind := CaughtScene.kind_for(str(plan.get("place", "")))
		var paper: Variant = (orderly as TempView).paper_image if orderly is TempView else null
		caught_scene.call(&"prepare", scene_kind, {"paper": paper, "seed": str(snap.get("seed", seed))})

# --- input --------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed() and not _gesture:
		_gesture = true
		_welcome_pending = false
	# VC1: the microphone's consent card, the first time, takes every key until it is answered.
	if mic_hud != null and event is InputEventKey and mic_hud.key(event as InputEventKey):
		get_viewport().set_input_as_handled()
		return
	if bright_card.is_open():
		# The brightness card has the keys (its slider, Enter done) and its own mouse.
		if event is InputEventKey:
			bright_card.key(event as InputEventKey)
			get_viewport().set_input_as_handled()
		return
	if start.screen == "playtest":
		if event is InputEventKey:
			var key := event as InputEventKey
			if key.pressed and not key.echo and (key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_F6):
				if _move_picker:
					_move_chosen("resume")
				elif _playtest_active or _solo_game():
					_resume_playtest()
				else:
					_back_to_title()
			else:
				start.key(key)
			get_viewport().set_input_as_handled()
		return
	if _settings_input(event):
		return
	if (_playtest_active or mode == "game") and event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.physical_keycode == KEY_F6:
			_f6_pressed()
			get_viewport().set_input_as_handled()
			return
	if _esc_menu_input(event):
		return
	if mode != "game":
		# The start screen: Esc shows the controls (not on the face step, the tape or Ready-up, whose card is
		# the controls); everything else is the screen's.
		if event is InputEventKey:
			var k0 := event as InputEventKey
			if k0.pressed and not k0.echo and k0.physical_keycode == KEY_ESCAPE and not start.screen in ["face", "tape", "lobby"]:
				menu_overlay = not menu_overlay
				esc_menu.open_menu()
			elif menu_overlay and k0.pressed and not k0.echo and k0.physical_keycode == KEY_H:
				_set_hints(not announcer.hints.enabled)
			elif menu_overlay and k0.pressed and not k0.echo and k0.physical_keycode == KEY_B:
				_open_brightness()
			elif menu_overlay and k0.pressed and not k0.echo and k0.physical_keycode == KEY_V:
				_open_sound()
			elif not menu_overlay:
				start.key(k0)
			get_viewport().set_input_as_handled()
		return
	if kiosk.is_open():
		# The kiosk's editor has the keys (Enter done, Esc cancel) and its own mouse.
		if event is InputEventKey:
			kiosk.key(event as InputEventKey)
			get_viewport().set_input_as_handled()
		return
	if _card_input(event):
		return
	# MOVE2: struggling in the Ward's web, E is the struggle's and nothing else's (not the next crewmate, not the latch).
	if _struggling and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo 			and (event as InputEventKey).physical_keycode == KEY_E and not _esc_menu and link != null and link.client() != null:
		link.client().struggle_press()
		get_viewport().set_input_as_handled()
		return
	if crew_watch.watching and not wheel_open and watch_next_input(event, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		# DV1: out and watching, LEFT CLICK or E is the next crewmate (and nothing else); CAM1: the next feed.
		if cam_feed.active():
			cam_feed.step(1)
		else:
			crew_watch.next()
		get_viewport().set_input_as_handled()
		return
	if cam_feed.active() and not wheel_open and watch_back_input(event, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		# CAM1: Q or RIGHT CLICK, the feed before.
		cam_feed.step(-1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# The mouse is captured only after a real click, never under automation.
		if mb.pressed and not automated and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not wheel_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_esc_menu = false
		elif mb.pressed and not wheel_open and mb.button_index == MOUSE_BUTTON_LEFT and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _testing_inventory_click):
			# The shop's items (S2): the left mouse button uses the one in your hand (it does nothing else in play).
			inv_key("use")
		elif mb.pressed and not wheel_open and not hud.menu_on and mb.button_index == MOUSE_BUTTON_MIDDLE:
			if inv_key("throw"):
				get_viewport().set_input_as_handled()
		elif mb.pressed and not wheel_open and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			# The four-slot inventory (S1): the wheel steps through the squares.
			inv_key("down" if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else "up")
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if wheel_open:
			# The wheel takes the mouse: captured, its travel; free, where it points from the middle.
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				wheel_vec = (wheel_vec + mm.relative).limit_length(300.0)
			else:
				wheel_vec = mm.position - get_viewport().get_visible_rect().size * 0.5
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if mm.relative.length_squared() > 0.0:
				down_view.keep_drag_look()
			yaw -= mm.relative.x * SENS
			pitch = clampf(pitch - mm.relative.y * SENS, -MAX_PITCH, MAX_PITCH)
			if mm.relative.length_squared() > 0.0:
				_looked_since_ride = true
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_R and not k.echo:
			if k.pressed:
				_wheel_open()
			else:
				_wheel_release()
			return
		if not k.pressed:
			return
		if k.echo:
			# G4B: E held at the wheel steps on (its view sets the pace); every other key's repeat is ignored as before.
			if k.physical_keycode == KEY_E and not _esc_menu and not wheel_open:
				_rec_send(&"alt_repeat")
			return
		# Findables (FD10): the reader takes F (put it down), N in the Esc menu (the notes read), 1 to 9 in the list.
		if k.physical_keycode != KEY_ESCAPE and note_reader.key(k):
			return
		# PN1: Esc puts a note or the list down first. Opened from the menu, that is all, and the menu is back;
		# otherwise the menu opens as before.
		if k.physical_keycode == KEY_ESCAPE and note_reader.escape() and hud.menu_on:
			_sync_esc_menu()
			return
		# MOVE2: with hops on, Space pressed as the reel appears is a hop that was already on its way, not a vote.
		var reel_votes := k.physical_keycode != KEY_SPACE or space_votes(_reel_seen_ms(), _hops_on())
		if k.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and reel_votes and _vote_reel():
			get_viewport().set_input_as_handled()
			return
		# MOVE1: Space hops (only when the host's move.leaps is on; play_link.gd decides, by the host's rule).
		# MOVE2: never behind the lift terminal's contract card, the deal card or a Recreation Room bay.
		if k.physical_keycode == KEY_SPACE and space_hops(_esc_menu, wheel_open, _terminal_card_up(), _deal_card_up(), _rec_bay_up()):
			pending_hop = true
		# K2: the terminal's contract keys while one is open (K, J, the arrows); never the card's.
		if terminal_view != null and not _esc_menu and not wheel_open and terminal_view.key(k):
			get_viewport().set_input_as_handled()
			return
		# ED1: the deal's keys while its card is up (Y, N, 1 to 8), and O for a Second Opinion.
		if deal_view != null and not _esc_menu and not wheel_open and deal_view.key(k):
			get_viewport().set_input_as_handled()
			return
		if k.physical_keycode == KEY_F:
			if dangers_view != null and is_instance_valid(dangers_view):
				dangers_view.let_go()
			# WR7: in a hide F is the way out, whatever else is in reach there (an item that no hand is free for, a friend).
			if _in_hide():
				pending_hide = true
				pending_hide_fast = Input.is_action_pressed("sprint")
				return
			if not (hides_on_tap() and Input.is_action_pressed("sprint")) and press_lock():
				dangers_view.went_down()
				return
		if k.physical_keycode == KEY_F and hud.prompt == AnnexNotesView.PROMPT and not annex_note_focus.is_empty() and not _esc_menu and not wheel_open:
			note_reader.open_wall(int(annex_note_focus["id"]), str(annex_note_focus["text"]))
			sfx.play("search_paper")
			return
		if k.physical_keycode == KEY_F and _remission_readable:
			note_reader.open(REMISSION_NOTE_ID)
			return
		if k.physical_keycode == KEY_F and search_view.read_id != "":
			note_reader.open(search_view.read_id)
			sfx.play("search_paper")
			return
		if k.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			wheel_open = false
			_esc_menu = true
			esc_menu.open_menu()
		elif not hud.end_lines.is_empty() and _ticks() - end_shown_at > 1200:
			if _playtest_orientation:
				_back_to_title()
			else:
				_new_run()
		elif k.physical_keycode == KEY_E and _rec_send(&"alt"):
			pass   # G1: E at a bay of the Recreation Room is the machine's
		elif k.physical_keycode == KEY_E:
			raise_latch = not raise_latch
		elif k.physical_keycode == KEY_M and mic != null:
			# VC1: the microphone on or off at once.
			mic.toggle()
		elif k.physical_keycode == KEY_Q and snap.get("annexPad") != null and not _esc_menu and not wheel_open:
			pending_mark = true
		elif k.physical_keycode == KEY_L and not lamp_view.own.is_empty():
			pending_inv_op = "lamp"
			pending_inv_arg = 0 if lamp_view.own.on else 1
		elif k.physical_keycode == KEY_F and _station() == "kiosk":
			_open_kiosk()
		elif k.physical_keycode == KEY_F and _station() == "shop" and snap.get("shop") != null:
			_open_card("shop")
		elif k.physical_keycode == KEY_F and _station() == "skills" and snap.get("skills") != null:
			_open_card("skills")
		elif k.physical_keycode == KEY_F and _at_my_cabinet():
			_open_card("cabinet")
		elif k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_4:
			inv_key(str(k.physical_keycode - KEY_1 + 1))
		elif k.physical_keycode == KEY_G:
			inv_key("g")
		elif k.physical_keycode == KEY_F and inv_key("f"):
			pass
		elif k.physical_keycode == KEY_F and hud.prompt == MarkPeel.PROMPT and peel_target >= 0:
			mark_peel.begin(peel_target, _ticks())
		elif k.physical_keycode == KEY_F:
			pending_call = true
			pending_pick = true
			pending_hide = true
			pending_hide_fast = Input.is_action_pressed("sprint")
		elif k.physical_keycode == KEY_H:
			_set_hints(not announcer.hints.enabled)
		elif k.physical_keycode == KEY_B and hud.menu_on:
			_open_brightness()
		elif k.physical_keycode == KEY_V and hud.menu_on:
			_open_sound()
		elif k.physical_keycode == KEY_T:
			tape_mat.set_shader_parameter("strength", 0.0 if tape_look_on(tape_mat) else 1.0)

## ED1: the deal's answer for this input; K2: with the terminal's contract answer after it (net/protocol.gd: nine values).
func _deal_answer() -> Variant:
	var da: Variant = deal_view.answer() if deal_view != null else null
	var ca: Array = terminal_view.contract_answer() if terminal_view != null else []
	if ca.is_empty():
		return da
	var out: Array = (da as Array).duplicate() if da is Array else [0, 0, "", 0, -1]
	out.append_array(ca)
	return out

## K2: the terminal's block of the newest snapshot (Protocol "term"), or null (the flag off: never one).
func _terminal_block() -> Variant:
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	return latest.get("terminal") if latest is Dictionary else null

## K2 this frame: the panel, the floor line, the kiosk in the car (made the first time a block shows), the hum.
func _terminal_frame(s: Dictionary) -> void:
	if terminal_view == null:
		return
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	var riding := str(s.get("phase", "")) == "riding"
	var crew_ids: Array[String] = []
	var seat: Array[String] = []
	var me_status := "out"
	var me_aboard := false
	if latest is Dictionary:
		for row: Dictionary in latest["players"]:
			seat.append(str(link.names().get(str(row["id"]), str(row["id"]))))
			if str(row["status"]) == "ok" and bool(row.get("aboard", false)):
				crew_ids.append(str(row["id"]))
			if str(row["id"]) == link.my_id():
				me_status = str(row["status"])
				me_aboard = bool(row.get("aboard", false))
	terminal_view.me_status = me_status
	terminal_view.me_aboard = me_aboard
	var tn: Variant = c.tuning if c != null else null
	terminal_view.card_choice = deal_view._choice if deal_view != null else 0
	terminal_view.floor_line_y = floorf(hud.size.y * 0.30) + deal_view.floor_line_count() * 10.0 * maxf(2.0, floorf(hud.size.y / 320.0)) if deal_view != null else -1.0
	terminal_view.update(_terminal_block(), _deal_block(), link.my_id(), crew_ids, seat, link.names(), tn, float(s.get("hostNow", 0.0)),
		_deal_depth(), _deal_day(), riding, bool(s.get("goingUp", false)))
	# The card moves onto the panel only while the panel is up (a ride with a contract): with nothing offered the card is
	# the deal's own, exactly as with the terminal off.
	if deal_view != null:
		deal_view.hide_card = terminal_view.panel_up()
	# K2X: once the panel's card is decided, or the panel closes (the crew moved), its reading is not said on over it.
	if terminal_view.on:
		var cb: Variant = terminal_view.card_offer()
		var card_open: bool = terminal_view.panel_up() and cb is Dictionary and int(cb["state"]) == 0
		if _term_card_open and not card_open and announcer != null:
			announcer.drop_deal_offer()
		_term_card_open = card_open
	if not terminal_view.on or not terminal_view.ever_offered():
		return
	if lift != null and is_instance_valid(lift) and (_terminal_kiosk == null or not is_instance_valid(_terminal_kiosk) or _terminal_kiosk.get_parent() != lift) and lift.half >= 1.6:
		_terminal_kiosk = TerminalKioskScript.new()
		lift.add_child(_terminal_kiosk)
		_terminal_kiosk.call(&"place", lift.half, lift.depth)
	if _terminal_kiosk != null and is_instance_valid(_terminal_kiosk):
		_terminal_kiosk.call(&"show_screen", terminal_view.screen())
	# The car held between floors: no ride rumble (the terminal's hum instead). Only on a ride with a contract.
	if riding and terminal_view.contract_offer() != null:
		sfx.ride(not terminal_view.halted())

## ED1: the deal's block of the newest snapshot (Protocol "deal"), or null; the floor and the day it is shown on.
func _deal_block() -> Variant:
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	return latest.get("deal") if latest is Dictionary else null

func _deal_depth() -> int:
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	return int(latest.get("depth", -1)) if latest is Dictionary else -1

func _deal_day() -> int:
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	if latest is Dictionary and latest.get("day") is Dictionary:
		return int(latest["day"]["index"])
	return 1

## The Novelty Torch's light at host time `t` (client/deal_view.gd: strength, flicker).
func _torch_factor(t: float) -> float:
	var c: Variant = link.client() if link != null else null
	return DealViewScript.torch_strength(c.tuning if c != null else null) * DealViewScript.torch_flicker(t)

## ED1 this frame: the card and the floor's marks, the intercom's lines, the Second Opinion's look and the squeak.
func _deal_frame(s: Dictionary) -> void:
	if deal_view == null:
		return
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	var block: Variant = _deal_block()
	var me := link.my_id()
	var host_now := float(s.get("hostNow", 0.0))
	var riding := str(s.get("phase", "")) == "riding"
	var crew_ids: Array[String] = []
	if latest is Dictionary:
		for row: Dictionary in latest["players"]:
			if str(row["status"]) == "ok" and bool(row.get("aboard", false)):
				crew_ids.append(str(row["id"]))
	var tn: Variant = c.tuning if c != null else null
	deal_view.update(block, me, crew_ids, link.names(), tn, host_now, _deal_depth(), _deal_day(), riding)
	for line in deal_view.said:
		announcer.deal_say(line)
	deal_view.said.clear()
	# The Second Opinion: this player's one look through a crewmate's eyes (client/crew_watch.gd chooses whom; E moves on).
	if DealViewScript.second_watching(block, me, host_now, tn):
		crew_watch.watch_crewmate()
		_second_watch = true
	elif _second_watch:
		_second_watch = false
		crew_watch.stop_watching()
	# Squeaky Soles: the carrier's walking squeaks, heard by everyone where they are.
	var squeaker := DealViewScript.carrier_here(block, &"squeak", _deal_depth(), _deal_day()) if not riding else ""
	if squeaker == "":
		_squeak_at = null
		_squeak_walk = 0.0
		return
	var at: Variant = null
	var gait := "walk"
	if squeaker == me:
		var m: Dictionary = s.get("me", {})
		if str(m.get("status", "")) == "ok":
			at = Vector3(float(m.get("x", 0.0)), float(m.get("y", 0.0)), float(m.get("z", 0.0)))
			gait = str(m.get("gait", "walk"))
	else:
		for o: Dictionary in s.get("others", []):
			if str(o["id"]) == squeaker and str(o["status"]) == "ok":
				at = Vector3(float(o["x"]), float(o["y"]), float(o["z"]))
				gait = str(o.get("gait", "walk"))
	if at == null:
		_squeak_at = null
		return
	if _squeak_at is Vector3 and gait != "creep":
		_squeak_walk += Vector2((at as Vector3).x - (_squeak_at as Vector3).x, (at as Vector3).z - (_squeak_at as Vector3).z).length()
	_squeak_at = at
	if _squeak_walk >= DEAL_SQUEAK_EVERY:
		_squeak_walk = 0.0
		sfx.squeaker(null if squeaker == me else at)

## DV1: whether an input is the watching view's "next crewmate": E pressed, or a left click with the mouse already
## held by the game (the first click, with the mouse free, still only takes the mouse).
## CAM1: Q or RIGHT CLICK (captured) while watching the cameras: the feed before.
static func watch_back_input(event: InputEvent, captured: bool) -> bool:
	if event is InputEventKey:
		var k := event as InputEventKey
		return k.pressed and not k.echo and k.physical_keycode == KEY_Q
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and captured
	return false

static func watch_next_input(event: InputEvent, captured: bool) -> bool:
	if event is InputEventKey:
		var k := event as InputEventKey
		return k.pressed and not k.echo and k.physical_keycode == KEY_E
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and captured
	return false

## The four-slot inventory's keys (S1): "1" to "4", "up" / "down" (the wheel), "g" (drop what you hold), "f" (take or
## give, only while the inventory's prompt is the one on screen: heal, the bunk, the lift, a tape and a hide come
## first). Returns whether the key was the inventory's. The host decides everything; this only asks.
func inv_key(key: String) -> bool:
	if mode != "game" or snap.is_empty() or snap.get("inv") == null or kiosk.is_open() or settings_panel.is_open():
		return false
	match key:
		"1", "2", "3", "4":
			pending_inv_sel = int(key) - 1
			pending_inv_step = 0
		"up":
			pending_inv_step -= 1
		"down":
			pending_inv_step += 1
		"throw":
			var active := pending_inv_sel if pending_inv_sel >= 0 else inv_view.sel
			if active >= inv_view.slots.size():
				return false
			var item := str(inv_view.slots[active][0])
			if item != "pinecone":
				var listener: Dictionary = snap.get("listener", {})
				var trade := int(listener.get(link.my_id(), Upgrades.TradeOffer.AVAILABLE))
				if item != "toy" or trade not in [Upgrades.TradeOffer.LEARNED, Upgrades.TradeOffer.UNDO]:
					return false
			pending_inv_op = "throw"
			pending_inv_arg = 0
		"g":
			pending_inv_op = "drop"
			pending_inv_arg = 0
		"use":
			# The shop's items (S2): use the one in your hand. The host decides whether it can be used here.
			if snap.get("shop") == null and snap.get("flares") == null:
				return false
			pending_inv_op = "use"
			pending_inv_arg = 0
		"f":
			# G1: at a bay of the Recreation Room, F is the machine's: a tap or a hold, decided as F is let go or held.
			if rec_view.prompt != "" and hud.prompt == rec_view.prompt:
				_rec_f_at = _ticks() / 1000.0
				_rec_f_sent = false
				return true
			if inv_view.prompt == "" or hud.prompt != inv_view.prompt:
				return false
			pending_inv_op = inv_view.f_op
			pending_inv_arg = inv_view.f_arg
		"e":
			# G4: the test channel's E at a bay of the Recreation Room, as the key does (the next stake, or the machine's E).
			return _rec_send(&"alt")
		_:
			return false
	return true

## BC2: whether a danger beside this player gives its warning now (client/dangers/dangers_view.gd warning).
func warned() -> bool:
	return dangers_view != null and is_instance_valid(dangers_view) and dangers_view.warning

## AV7A: whether the Groundskeeper is on a charge this player hears (client/groundskeeper_view.gd charge), on their feet:
## like a danger's warning it has the voice's place, and only that: the prompt and the list stay. Every line waits, the
## ones the reel lets through as well (announcer.gd HOLD_EXEMPT): they are the same voice, as loud. Once the player is
## down it is over for them, and what the voice tells the downed is said.
func charge_heard() -> bool:
	return orderly is GroundskeeperView and (orderly as GroundskeeperView).charge and str((snap.get("me", {}) as Dictionary).get("status", "")) == "ok"

## PO1: whether the host has him coming for this player, clink or no clink yet: no chatter begins (announcer.gd
## hold_start). Taken from the host's newest word, a little ahead of what is drawn. Nothing on screen reads it.
func charge_near() -> bool:
	var c: Variant = link.client() if link != null else null
	var me: Dictionary = snap.get("me", {})
	if not orderly is GroundskeeperView or c == null or not c.latest is Dictionary or str(me.get("status", "")) != "ok":
		return false
	var o: Dictionary = c.latest.get("orderly", {})
	if not str(o.get("mode", "")) in GroundskeeperView.COMING_MODES:
		return false   # nothing to look for while he only listens
	var heard := {}
	for i in range(c.events.size() - 1, maxi(-1, c.events.size() - 400), -1):
		if str(c.events[i].get("type", "")) == "keeperTilt":
			heard = c.events[i]
			break
	return GroundskeeperView.comes_for(o, heard, link.my_id(), Vector3(float(me["x"]), 0.0, float(me["z"])))

## PO2: whether this player keeps F down on something a hand works, or stands before a thing of the floor's open job.
func job_at_hand() -> bool:
	if dangers_view == null or not is_instance_valid(dangers_view):
		return false
	return dangers_view.holding and dangers_view.press >= 0 \
		or HintCues.at_a_job(job_view.job, snap.get("me", {}), null if announcer.late_floor == "ward" else link.plan)

## PZ1: F at the two-view lock: asks the host to work the thing the prompt is about (sim/dangers/lens_lock.gd). False when
## the prompt on screen is not the lock's. MP1d: where a tap of F still hides, let go within TAP_MS it does (_game_input).
func press_lock() -> bool:
	if mode != "game" or _esc_menu or wheel_open or dangers_view == null or not is_instance_valid(dangers_view) or dangers_view.press < 0 \
			or hud.prompt != dangers_view.press_prompt:
		return false
	pending_inv_op = "lock"
	pending_inv_arg = dangers_view.press
	_press_sent = _ticks()
	_tap_hide_at = _ticks() if dangers_view.tap_hides else -1
	return true

## MP1d: whether F tapped gets into the hide here while F held works what the prompt is about (with SHIFT it hides at once).
func hides_on_tap() -> bool:
	return dangers_view != null and is_instance_valid(dangers_view) and dangers_view.tap_hides

## BRIGHTNESS (the Esc menu's B): the card over whatever is on screen; the game goes on behind it.
func _open_brightness() -> void:
	menu_overlay = false
	wheel_open = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	bright_card.start()

## MU1: the Esc menu's V: the settings panel open on the player's own sound page.
func _open_sound() -> void:
	menu_overlay = false
	wheel_open = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	settings_panel.open()
	settings_panel.show_sound(true)

## MU1: where this player is, for the soundtrack (client/music.gd), every frame: the start screens and the lobby,
## the car between floors, the prison, a floor, the end screen; the report's key; and the duck (the announcer's
## voice, a catch's scene, the ride-up reel or the prison's cassette: the same hold as the announcer's chatter).
func _music_frame() -> void:
	if music == null:
		return
	var in_game := link != null and mode == "game" and not snap.is_empty()
	var ended := in_game and (not hud.end_lines.is_empty() or str(snap.get("phase", "")) == "ended")
	var prison := level != null and is_instance_valid(level) and level.has_meta(&"prison")
	var st := Music.state_of(in_game, str(snap.get("phase", "")) if in_game else "", prison, ended)
	var catch := in_game and (_noise_on() or Music.catch_recent(sfx.played, _ticks()))
	var duck := Music.duck_wanted(announcer.speaking(), catch, in_game and announcer.hold_chatter)
	# LS1: the music cuts for the last one standing and for the wipe's scene (the Playroom's tune too, client/sfx.gd).
	var quiet := in_game and LastStandView.music_quiet(snap, float(snap.get("hostNow", 0.0)))
	sfx.tune_hushed = quiet
	music.drive(st, Music.report_key_of(snap, ended) if in_game else "", duck, quiet)

## The player's brightness on the picture: the tape's last step (client/tape.gdshader).
func _apply_brightness(lv: int) -> void:
	brightness_on(tape_mat, lv)

## Tests: the window's mean brightness (every 4th pixel each way).
func _window_luma() -> Dictionary:
	var img := get_viewport().get_texture().get_image()
	var y_sum := 0.0
	var l_sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			y_sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			var l := c.srgb_to_linear()
			l_sum += 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
			n += 1
	return {"mean": y_sum / maxi(n, 1), "linear": l_sum / maxi(n, 1), "level": brightness.level}

## HINTS: ON / OFF (the Esc menu's H): the announcer's hints, kept for this player in user://hints.cfg.
func _set_hints(on: bool) -> void:
	announcer.set_hints_on(on)
	hud.hints_on = on
	hud.note = "HINTS ON" if on else "HINTS OFF"
	_note_until = _ticks() + 1500

func _wheel_open() -> void:
	if mode != "game" or snap.is_empty() or snap.has("waiting"):
		return
	wheel_open = true
	wheel_vec = Vector2.ZERO

## The emote aimed at (-1 inside the dead zone).
func _wheel_sel() -> int:
	if wheel_vec.length() < WHEEL_DEAD:
		return -1
	var n := EMOTE_LABELS.size()
	var a := atan2(wheel_vec.y, wheel_vec.x) + PI / 2.0
	return posmod(int(roundf(a / (TAU / n))), n)

## Letting go of R: the emote aimed at, or nothing (a tap closes the wheel).
func _wheel_release() -> String:
	if not wheel_open:
		return ""
	wheel_open = false
	var sel := _wheel_sel()
	if sel < 0:
		return ""
	var which: String = Protocol.EMOTES[sel]
	_send_emote(which)
	return which

func _send_emote(which: String) -> void:
	if link == null or link.client() == null:
		return
	link.client().emote(which)
	hud.note = "> " + EMOTE_LABELS[Protocol.EMOTES.find(which)]
	_note_until = _ticks() + 1500

## The shop's and the cabinet's cards (S2): keys and clicks while one is open. True when the event was the card's.
## The card closes with F or Esc; the host decides every move (sent as the inventory's requests).
func _card_input(event: InputEvent) -> bool:
	if not cab_view.is_open() and not shop_view.is_open() and not skills_view.is_open():
		return false
	var card: Object = shop_view if shop_view.is_open() else cab_view
	if skills_view.is_open():
		card = skills_view
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return false
		var r: Array = card.call("key", k)
		if r.is_empty():
			return false
		if r[0] == "close":
			card.call("close")
		elif r[0] != "pick":
			pending_inv_op = r[0]
			pending_inv_arg = r[1]
		get_viewport().set_input_as_handled()
		return true
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var r: Array = card.call("click", (event as InputEventMouseButton).position)
		if not r.is_empty() and r[0] != "pick":
			pending_inv_op = r[0]
			pending_inv_arg = r[1]
		get_viewport().set_input_as_handled()
		return true
	return false

## Opens a card (S2): "cabinet". The mouse is let go so the card's squares can be clicked.
func _open_card(which: String) -> bool:
	if mode != "game" or snap.get("shop") == null:
		return false
	if which == "cabinet":
		if not cab_view.is_open():
			sfx.play("shop_cabinet")
		cab_view.show_card()
	elif which == "shop":
		shop_view.show_card()
		sfx.play("teller_window")
	elif which == "skills":
		if snap.get("skills") == null or not snap.get("bed") is Dictionary or _wake_left(snap) >= 0.0 or _lights_out:
			return false
		skills_view.show_card()
		sfx.play("teller_window")
	wheel_open = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_esc_menu = false
	return true

## The ids of the run's players in its order (the shop block lists every one), for the bunks and the cabinets.
func _run_ids() -> Array[String]:
	var ids: Array[String] = []
	var sb: Variant = snap.get("shop")
	if sb is Dictionary:
		for r: Dictionary in (sb as Dictionary)["credits"]:
			ids.append(str(r["playerId"]))
	return ids

## Whether this player stands at their own cabinet in the prison (sim/shop.gd cabinet_cell), with the shop on.
func _at_my_cabinet() -> bool:
	if link == null or snap.get("shop") == null or str(link.plan_dict.get("place", "")) != String(Prison.PLACE) or not snap.has("me"):
		return false
	var me: Dictionary = snap["me"]
	if int(me["level"]) != 0:
		return false
	return Vector2i(floori(float(me["x"]) / Prison.CELL_SIZE), floori(float(me["z"]) / Prison.CELL_SIZE)) == Shop.cabinet_cell(_run_ids(), link.my_id())

## The morning in the cells (S2): seconds until the car takes the crew down, or -1.
func _wake_left(s: Dictionary) -> float:
	var sb: Variant = s.get("shop")
	if not sb is Dictionary or float((sb as Dictionary)["wake"]) < 0.0:
		return -1.0
	return maxf(0.0, float((sb as Dictionary)["wake"]) - float(s.get("hostNow", 0.0)))

## What the player stands at in the prison (Prison.station_at: "shop", "skills", "kiosk"), "" elsewhere
## or on any other floor.
func _station() -> String:
	if link == null or str(link.plan_dict.get("place", "")) != String(Prison.PLACE) or snap.is_empty() or not snap.has("me"):
		return ""
	var me: Dictionary = snap["me"]
	if int(me["level"]) != 0:
		return ""
	return String(Prison.station_at(Vector2i(floori(float(me["x"]) / Prison.CELL_SIZE), floori(float(me["z"]) / Prison.CELL_SIZE))))

## The face kiosk: the editor over the game, on this player's current face. False when not in a run.
func _open_kiosk() -> bool:
	if mode != "game" or link == null or link.client() == null:
		return false
	wheel_open = false
	kiosk.open(start.face_code)
	return true

## The kiosk's Done: the new face is this player's from now on, on every screen in the run (the host
## passes it on) and in every later run's join.
func _kiosk_changed(code: String) -> void:
	start.face_code = code
	if link != null:
		link.rc.set_face(code)
	hud.note = "> FACE CHANGED"
	_note_until = _ticks() + 1500

func _noise_on() -> bool:
	var now := _ticks()
	return caught_at >= 0 and now - caught_at < catch_window_ms(_catch_scene, _catch_downs)

## CS1: starts `kind`'s caught scene now; `mine` for this screen's own player (else a crewmate watched through their
## eyes); `op` the resident's pose as the snapshot has it. FULL on your own screen snaps the camera round to it.
func _start_caught_scene(kind: String, now: int, mine: bool, op: Variant) -> void:
	var ctx := {}
	var at: Variant = Vector3(float(op["x"]), float(op["y"]) + 1.4, float(op["z"])) if op is Dictionary else null
	if kind == "crew":
		# The Reactor: the nearest of the four as they are drawn, and its seat (its face and number).
		var four: Node = level.find_child("StationCrew", true, false) if level != null else null
		if four != null:
			var best := INF
			var figs: Array = four.get(&"figures")
			var seats_of: Array = four.get(&"seats")
			for i in figs.size():
				var d := (figs[i] as Node3D).global_position.distance_to(cam.global_position)
				if d < best:
					best = d
					ctx["seat"] = int(seats_of[i]) if i < seats_of.size() else i + 1
					at = (figs[i] as Node3D).global_position + Vector3(0.0, 0.4, 0.0)
	caught_scene.set(&"soft", caught_pref.soft)
	if not bool(caught_scene.call(&"start", kind, now, mine, ctx)):
		return
	if mine:
		_catch_scene = true
	if mine and kind == "crew":
		# AV7V: the one who struck stands over you from then on: your view goes along the open floor instead of up at
		# his legs, once, and is yours from the next frame. SOFT turns there gently, until you look round yourself.
		_clear_yaw = _clear_floor_yaw()
		_clear_last = Vector2(yaw, pitch)
		if bool(caught_scene.call(&"snaps")):
			yaw = float(_clear_yaw)
			pitch = DownView.CLEAR_PITCH
			_clear_yaw = null
			cam.rotation = Vector3(pitch, yaw, 0.0)
	elif bool(caught_scene.call(&"snaps")) and at is Vector3:
		var lv: Vector3 = at
		yaw = atan2(-(lv.x - cam.position.x), -(lv.z - cam.position.z))
		pitch = clampf(atan2(lv.y - cam.position.y, Vector2(lv.x - cam.position.x, lv.z - cam.position.z).length()), -MAX_PITCH, MAX_PITCH)
		cam.rotation = Vector3(pitch, yaw, 0.0)

## AV7V: SOFT's gentle turn along the floor (null: none under way) and the view it last left; any other view is the
## player's own, and ends it.
var _clear_yaw: Variant = null
var _clear_last := Vector2.ZERO

func _clear_floor_yaw() -> float:
	var me: Dictionary = snap.get("me", {})
	var level_i := int(me.get("level", 0))
	var bodies: Array[Vector2] = []
	var four: Node = level.find_child("StationCrew", true, false) if level != null else null
	if four != null:
		for i in (four.get(&"figures") as Array).size():
			if str(four.get(&"states")[i]) != "lying":
				var p: Vector3 = four.get(&"_last")[i]
				bodies.append(Vector2(p.x, p.z))
	var solids: Variant = link.floor_solids()
	return DownView.clear_look(Vector2(cam.position.x, cam.position.z), bodies,
		func(q: Vector2) -> bool: return Move.clear_at(link.plan, solids, level_i, q.x, q.y, PlayLink.PLAYER_RADIUS))

func _stop_caught_scene() -> void:
	_catch_scene = false
	_catch_downs = false
	_minder_scene_shown = false
	if caught_scene != null:
		caught_scene.call(&"stop")
	if cam != null:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
	if hide_view != null:
		hide_view.scene_mask = false

## CS1: the Minder's take starts its scene. AV7V: before anything of the frame is drawn, so that neither its flat card
## mask nor a security camera has the picture for that one frame.
func _minder_comes(s: Dictionary, now: int) -> void:
	if caught_scene == null or CaughtScene.kind_for(str(link.plan_dict.get("place", ""))) != "minder":
		return
	if minder_takes_now(s) and not _minder_scene_shown:
		_minder_scene_shown = true
		_smile_at = now
		_start_caught_scene("minder", now, true, (s.get("orderly", {}) as Dictionary).get("pose"))
	elif not minder_takes_now(s) and str(((s.get("mySeek", {}) if s.get("mySeek") is Dictionary else {}) as Dictionary).get("status", "")) != "found":
		_minder_scene_shown = false
	# Its flat card mask is not drawn once the figure itself has come for you.
	hide_view.scene_mask = _minder_scene_shown

## AV7V: the player the Minder takes is out by the rules at once, and alone the run is over at once: this screen holds
## the player's own view, with the smile in it, until its scene is over (and, alone, until the wipe's scene comes on).
## The rules and what the keys do go on meanwhile; the watched camera chosen under it is there when the picture is.
var _smile_at := -1

func _picture_held(now: int) -> bool:
	if _smile_at < 0 or not _minder_scene_shown or now - _smile_at > CATCH_KEEP_MS + 200:
		return false
	if bool(caught_scene.call(&"playing", now)):
		return true
	return snap.get("wipe") is Dictionary and not wipe_on

## CS1, each frame after the camera is placed: the scene's figure, its overlay, the tape's noise pushed and the camera's
## shove (FULL).
func _step_caught_scene(s: Dictionary, now: int) -> void:
	if caught_scene == null:
		return
	var r: Dictionary = caught_scene.call(&"step", now, cam)
	hud.first_beat = _picture_held(now)
	if hud.first_beat:
		# The floor's own Minder stands right here, its head in the lens: only the scene's is drawn.
		orderly.visible = false
	if bool(r.get("on", false)):
		# The scene sets the picture noise itself (its own build-up; SOFT halves it), over the catch's flat noise.
		tape_mat.set_shader_parameter("snow", float(r["snow"]))
		tape_mat.set_shader_parameter("glitch", float(r["glitch"]))
		var sh: Vector2 = r["shove"]
		cam.h_offset = sh.x
		cam.v_offset = sh.y
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0

## CS1: how long (ms) the catch keeps the picture (the noise, the resident hidden, the down timer not yet shown). With
## a resident's own caught scene and the down rule, the scene's own length (about a second, then the ring and the
## crawl); otherwise the black cut and the noise as before.
static func catch_window_ms(scene: bool, downs: bool) -> int:
	return CaughtScene.LENGTH_MS if scene and downs else BLACK_MS + NOISE_MS

## MOVE2: whether a "caught" event `e` plays the catch's roar from the resident: not for a fall into the Ward's web
## (no resident caught them; its landing and the web's lines are heard instead: "ward_fell", "ward_hung").
static func caught_roar(e: Dictionary) -> bool:
	return e.get("fall", false) != true

## CS1: which resident's caught scene a "caught" event `e` starts on this screen ("" for none): only for this screen's
## own player `my` or, out and watching through a crewmate's eyes, for `watched` (client/crew_watch.gd), on a floor whose
## place has one (client/caught_scene.gd kind_for). Never on the Hanging Ward played here (its web is the Rigger's catch,
## client/ward/web_view.gd): `latest` the newest snapshot as net/client.gd holds it.
static func caught_scene_kind(e: Dictionary, my: String, watched: String, place: String, latest: Variant) -> String:
	var who := str(e.get("playerId", ""))
	if who == "" or (who != my and (watched == "" or who != watched)):
		return ""
	if ward_native_on(latest) or late_floor_of(latest) == "ward":
		return ""
	return CaughtScene.kind_for(place)

## CS1: the Playroom's Minder takes a found player when it reaches them (its catch, or the grab outside a count): the
## snapshot's own row says found and the Minder's mode is catch or grab. The found event itself can come from 12 m away.
static func minder_takes_now(s: Dictionary) -> bool:
	var row: Variant = s.get("mySeek")
	if not row is Dictionary or str((row as Dictionary).get("status", "")) != "found":
		return false
	var mode := str((s.get("orderly", {}) as Dictionary).get("mode", ""))
	return mode == "catch" or mode == "grab"

# --- the frame ----------------------------------------------------------------------------------

func _poll_test() -> void:
	if _test_server == null:
		return
	while _test_server.is_connection_available():
		_test_peers.append(_test_server.take_connection())
		_test_bufs.append("")
	for i in _test_peers.size():
		var peer := _test_peers[i]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			continue
		var n := peer.get_available_bytes()
		if n > 0:
			_test_bufs[i] += peer.get_utf8_string(n)
		while _test_bufs[i].contains("\n"):
			var line := _test_bufs[i].get_slice("\n", 0)
			_test_bufs[i] = _test_bufs[i].substr(line.length() + 1)
			if _film_fps > 0.0 and line.begins_with("wait "):
				_film_wait = maxi(1, int(line.substr(5)))
				_film_peer = peer
				break
			var reply := _command(line.strip_edges())
			peer.put_data((reply + "\n").to_utf8_buffer())

## AV7F: once the frames of `wait N` have run, answers with the frame number and serves the script until its next wait.
func _film_step() -> void:
	_film_wait -= 1
	if _film_wait > 0:
		return
	var peer := _film_peer
	_film_peer = null
	peer.put_data(("%d\n" % Engine.get_process_frames()).to_utf8_buffer())
	var t0 := Time.get_ticks_msec()
	while _film_peer == null and peer.get_status() == StreamPeerTCP.STATUS_CONNECTED and Time.get_ticks_msec() - t0 < 10000:
		OS.delay_usec(200)
		_poll_test()

## AV7G (test channel `filmsees`, tools/film.mjs; only while filming): each resident figure drawn on this floor (the Temp, the
## Rigger, each of the station's four...): how far its head is, whether that is inside the picture and with no wall, floor
## or house between; and which of its sounds the speakers have now. Looks only.
func _film_sees() -> Dictionary:
	if _film_fps <= 0.0 or cam == null:
		return {}
	var heads := {}
	var sounds: Array = []
	var ward_view: Variant = _ward_floor.view if _ward_floor != null and is_instance_valid(_ward_floor) else null
	var station: Object = level.get_meta(&"station") if level != null and level.has_meta(&"station") else null
	if ward_view != null:
		if ward_view.rigger != null and ward_view.rigger.is_visible_in_tree():
			heads["rigger"] = ward_view.rigger_head()
		sounds = [ward_view.load_sound] + ward_view.find_children("*", "AudioStreamPlayer3D", true, false).filter(
			func(p: Node) -> bool: return ward_view.watch != null and p == ward_view.watch.fracture)
	elif station != null and station.get("crew") != null:
		var four: Node = station.get("crew")
		for i: int in (four.get("figures") as Array).size():
			var d: Dictionary = four.call(&"describe", i)
			if bool(d.get("visible", false)):
				heads["seat %s: %s" % [d.seat, d.state]] = (d.at as Vector3) + Vector3.UP * (1.5 if d.state in ["standing", "pursuing", "searching"] else 0.3)
		sounds = four.find_children("*", "AudioStreamPlayer3D", true, false)
	elif orderly != null:
		if orderly.is_visible_in_tree():
			heads[_resident_kind] = orderly.global_position + Vector3.UP * 1.5
		sounds = orderly.find_children("*", "AudioStreamPlayer3D", true, false)
		if _resident_kind == "orderly":
			# HEAR1: the first Orderly's sounds are the mixer's, not its figure's; between the cues nobody hears the roll.
			sounds += [sfx.squeak, sfx.orderly_breath] + ([sfx.roll] if sfx.wheels.level > 0.0 else [])
			if orderly2 != null and is_instance_valid(orderly2):
				if orderly2.is_visible_in_tree():
					heads["orderly 2"] = orderly2.global_position + Vector3.UP * 1.5
				sounds += orderly2.voices_heard()
	var ear := cam.global_position
	var out := {"figures": [], "heard": []}
	for who: String in heads:
		var at: Vector3 = heads[who]
		var clear := true
		if ward_view != null:
			var solids: Variant = ward_view.feet.get("solids") if ward_view.feet != null else null
			for k: int in (solids.ob_o.size() if solids != null else 0):
				var what := str(solids.ob_what[k][0])
				if what in ["house", "gallery", "lift", "span", "joint"]:
					# A walkway's box reaches to the top of its rails, which one sees through: only its boards hide him.
					var size: Vector3 = solids.ob_h[k] * 2.0
					if what in ["span", "joint"]:
						size.y = 0.24
					var turned := Transform3D(solids.ob_b[k], solids.ob_o[k]).affine_inverse()
					if AABB(-solids.ob_h[k], size).intersects_segment(turned * ear, turned * at):
						clear = false
		elif link != null and link.plan != null:
			clear = Sight.has_line_of_sight(link.plan, Sight.Point3.make(ear.x, ear.y, ear.z, 1 if ear.y >= Move.LEVEL_HEIGHT else 0),
				Sight.Point3.make(at.x, at.y, at.z, 1 if at.y >= Move.LEVEL_HEIGHT else 0))
		out.figures.append({"who": who, "at": _late_plain(at), "d": snappedf(ear.distance_to(at), 0.1), "inFrame": cam.is_position_in_frustum(at), "clear": clear})
	for p: AudioStreamPlayer3D in sounds:
		var far := p.max_distance if p.max_distance > 0.0 else INF
		if p.playing and p.volume_db > -45.0 and ear.distance_to(p.global_position) < far:
			out.heard.append({"name": str(p.stream.resource_path).get_file() if p.stream != null else "", "d": snappedf(ear.distance_to(p.global_position), 0.1), "db": snappedf(p.volume_db, 0.1)})
	return out

func _process(delta: float) -> void:
	if _film_fps > 0.0:
		# A frame is held to real time, so what reads the wall clock keeps step with the recording.
		_film_due = maxi(_film_due + int(1000000.0 / _film_fps), Time.get_ticks_usec() - 200000)
		OS.delay_usec(maxi(0, _film_due - Time.get_ticks_usec()))
		_film_t += 1.0 / _film_fps
	if _frame_trace_on and _frame_trace.size() < 30000:
		_frame_trace_row(delta)
	if _perf_on and _perf_rows.size() < 60000:
		var now_us := Time.get_ticks_usec()
		_perf_rows.append([snappedf((now_us - _perf_last_us) / 1000.0, 0.001), snappedf(_frame_script_ms, 0.01),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			str(snap.get("phase", "")) if not snap.is_empty() else "",
			snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01), snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
			# SM1: the link's poll (network, and the local host's rules when alone), the HUD's draw, every pixel-font draw.
			snappedf(link.poll_ms if link != null else 0.0, 0.01), snappedf(hud.draw_us / 1000.0, 0.001), snappedf(PixelFont.take_spent_us() / 1000.0, 0.001)])
		_perf_last_us = now_us
	var us := Time.get_ticks_usec()
	_mark_us = us
	_frame(delta)
	_frame_script_ms = (Time.get_ticks_usec() - us) / 1000.0

## SPD3: a floor half made when the game closes goes with it.
func _exit_tree() -> void:
	_drop_ahead()
	_drop_first()

func _frame(delta: float) -> void:
	_bright_when_free()
	_sync_esc_menu()
	_poll_test()
	if _film_peer != null:
		_film_step()
	_music_frame()
	if mic_hud != null:
		mic_hud.voice_on = mode == "game" and _mic_list() != null
		_feed_own_noise()
	if start.screen == "playtest":
		return
	frames += 1
	if frames > 5:
		_ft_sum += delta
		_ft_n += 1
		_ft_max = maxf(_ft_max, delta)
	if OS.has_feature("web") and frames == 3:
		JavaScriptBridge.eval("window.gdReady = true; window.gdFirstFrameMs = performance.now();", true)
	hud.menu_foot = "ESC: BACK" if esc_menu.page == "controls" else ("CLICK TO PLAY" if mode == "game" else "ESC TO GO BACK")
	hud.menu_note = hud.RUN_NOTE if mode == "game" else ""
	hud.hints_on = announcer.hints.enabled
	if _ticks() > _note_until:
		hud.note = ""
	settings_panel.rc = link.rc if link != null else null
	_host_tools_hud()
	_host_move_tick()
	StartScreen.menu_in_front(hud, start, menu_overlay, mode != "game")
	hide_view.tuning = link.client().tuning if link != null and link.client() != null else null
	if link == null:
		hud.menu_on = menu_overlay
		return
	var now := _now()
	if _peaklog_on and _peaklog.size() < 20000:
		var pk := _bus_peaks()
		_peaklog.append([now, snap.get("hostNow", 0.0), pk.get("Voice", -200.0), pk.get("Master", -200.0)])
	var dt := minf(delta, 0.1)
	if t_spin != 0.0:
		yaw = wrapf(yaw + t_spin * dt, -PI, PI)
	_mark("pre")
	var s := link.step(now, _game_input(dt))
	# MOVE1: this player's own hop landed this frame: a footstep as loud as a sprint's, at their feet.
	if link != null and link.hop_landed and s.get("me") is Dictionary:
		var hm: Dictionary = s["me"]
		sfx.step_at(Vector3(float(hm["x"]), float(hm["y"]) + 0.05, float(hm["z"])), HOP_LAND_DB)
	if link != null and link.poll_ms > 12.0:
		_frame_tag("poll:%d" % int(link.poll_ms))
		if link.rc is LocalRoom:
			_frame_tag("rules:%d" % int(((link.rc as LocalRoom).host_us - _host_us_seen) / 1000))
	if link != null and link.rc is LocalRoom:
		_host_us_seen = (link.rc as LocalRoom).host_us
	_mark("step")
	if link == null:
		return
	var rc := link.rc
	if rc.client != null and rc.client.latest != null:
		# FL1: the Ward and the Reactor are drawn by their own scenes, alone or joined, with this same room.
		var into := floor_handover(rc.client.latest)
		# WN1: a native Ward whose lift has gone leaves this scene first, even on a frame that swaps or draws nothing.
		if _ward_floor != null and not ward_native_on(rc.client.latest) and not _ward_held_on(rc.client.latest):
			_leave_ward_floor()
		if into.is_empty():
			_floor_media_missing = ""
		elif into == _floor_media_missing:
			_show_floor_media_line()
		else:
			if not _floor_entry_pending:
				_floor_entry_pending = true
				_enter_floor.call_deferred(into, rc)
			return
	if rc.status == "closed":
		var words := "" if _leaving else _close_words(rc.close_code)
		print("connection closed (code %d)" % rc.close_code)
		link = null
		_clear_world()
		start.error = words
		_show_start("join" if words != "" else "title")
		return
	if s.is_empty():
		# No run: connecting, or the lobby.
		if rc.status == "connecting":
			if mode != "connecting":
				_show_start("connecting")
			if now - _connect_at > CONNECT_TIMEOUT:
				rc.leave()
				link = null
				start.error = _close_words(-1)
				_show_start("join")
			return
		_ever_connected = true
		_pre_run(rc, now)
		hud.menu_on = menu_overlay
		return
	_ever_connected = true
	if mode != "game" and not run_view_on(rc.my_ready, rc.run_on, not s.has("waiting") and bool(s.get("playing", false))):
		# A run is on that this player is not in yet (still reading, watching the tape, or ready and waiting
		# for the next stop): Ready-up stays, with the late joiner's line.
		_pre_run(rc, now)
		hud.menu_on = menu_overlay
		return
	if mode != "game":
		_enter_game()
	if link.client() != _client_seen:
		_client_seen = link.client()
		_on_new_run()
	if s.has("waiting"):
		hud.center_note = "JOINING THE RUN..."
		return
	_game_frame(s, dt)
	_ward_on_ride()
	_ahead_on_ride()
	_resident_on_ride()
	_load_frame()
	if _lamp_trace_on and _lamp_trace.size() < 20000:
		_lamp_trace.append(_lamp_trace_row(delta))
	if _solo_diagnostics != null and frames % 6 == 0:
		var host_ms := (link.rc as LocalRoom).host_us / 1000.0 / maxi(game_frames, 1)
		_solo_diagnostics.present(link.plan, s, yaw, Engine.get_frames_per_second(), 1000.0 * _ft_sum / maxi(_ft_n, 1), host_ms)
	game_frames += 1
	var ms := link.last_ms
	rules_ms_sum += ms
	rules_ms_max = maxf(rules_ms_max, ms)

## The vote request names its ride and persists until the host sees it.
func _active_reel(s: Dictionary) -> Variant:
	var day: Variant = s.get("day")
	if not bool(s.get("goingUp", false)) or not day is Dictionary:
		return null
	var reel: Variant = day.get("reel")
	return reel if reel is Dictionary and not bool(reel.get("skipped", false)) else null

## MOVE2: struggling in the Ward's web this frame (E is the struggle's).
var _struggling := false

## MOVE2: the struggle's one line: the key as this keyboard prints it, one verb, the seconds left. FALL5: losing it
## ends the run, so it says it is the last chance.
static func struggle_line(key: String, left: float) -> String:
	return "%s  TEAR FREE  LAST CHANCE  %d" % [key, maxi(0, ceili(left))]

## The label of the key at a physical position on this keyboard's layout (E on QWERTY).
static func key_label(physical: Key) -> String:
	var k := DisplayServer.keyboard_get_keycode_from_physical(physical) if DisplayServer.get_name() != "headless" else KEY_NONE
	var s := OS.get_keycode_string(k if k != KEY_NONE else physical)
	return s.to_upper() if s != "" else "E"

## MOVE2: whether Space hops: not in the Esc menu or the wheel, not behind the lift terminal's contract card, the deal
## card or a Recreation Room bay (their keys are theirs).
static func space_hops(esc: bool, wheel: bool, terminal_card: bool, deal_card: bool, rec_bay: bool) -> bool:
	return not (esc or wheel or terminal_card or deal_card or rec_bay)

## MOVE2: whether Space votes to skip a reel this screen first showed `since_ms` ago: always with hops off; with them
## on, only after REEL_SPACE_GRACE_MS (Enter always votes).
const REEL_SPACE_GRACE_MS := 400
static func space_votes(since_ms: int, hops_on: bool) -> bool:
	return not hops_on or since_ms >= REEL_SPACE_GRACE_MS

func _hops_on() -> bool:
	var lc: Variant = link.client() if link != null else null
	return lc != null and Leap.on(PlayLink.leaps_flag(lc), lc.tuning)

func _terminal_card_up() -> bool:
	if terminal_view == null:
		return false
	var o: Variant = terminal_view.contract_offer()
	return o != null and int(o["state"]) == 0 and terminal_view.answering()

func _deal_card_up() -> bool:
	return deal_view != null and deal_view.riding and deal_view._offer() != null

func _rec_bay_up() -> bool:
	return rec_view != null and rec_view.prompt != "" and hud.prompt == rec_view.prompt

## MOVE2: how long ago (ms) this screen first saw the reel now running (a large number when none).
var _reel_seen := {"started": null, "ms": 0}
func _reel_seen_ms() -> int:
	var reel: Variant = _active_reel(snap)
	if reel == null:
		return 1 << 30
	if _reel_seen["started"] != reel["started"]:
		_reel_seen = {"started": reel["started"], "ms": _ticks()}
	return _ticks() - int(_reel_seen["ms"])

func _vote_reel() -> bool:
	var reel: Variant = _active_reel(snap)
	if reel == null or _esc_menu or wheel_open:
		return false
	_reel_skip_at = reel["started"]
	return true

func _ward_prompt_on() -> bool:
	return _ward_floor != null and is_instance_valid(_ward_floor)

## The Ward's own line under the crosshair as the player last saw it ("" where it has none, and on every other floor).
func _ward_prompt() -> String:
	return str(_ward_floor.prompt_line) if _ward_prompt_on() else ""

## WR7: whether this player sits in a hide, as the last frame drew it: a Ward home's (client/play_link.gd wardHide), or any
## other floor's (mySeek).
func _in_ward_hide() -> bool:
	var wh: Variant = snap.get("wardHide")
	return wh is Dictionary and bool((wh as Dictionary).get("in", false))

func _in_hide() -> bool:
	var my_seek: Variant = snap.get("mySeek")
	return _in_ward_hide() or my_seek is Dictionary and str((my_seek as Dictionary)["phase"]) == "inside"

## The player's intents this frame (keyboard and mouse, or the test's overrides).
func _game_input(dt: float) -> Dictionary:
	var ended := not hud.end_lines.is_empty() or str(snap.get("phase", "")) == "ended"
	var still := _noise_on() or ended
	var f := 0.0
	var r := 0.0
	var sprint := false
	var creep := false
	if not t_move.is_empty():
		f = t_move[0]
		r = t_move[1]
		sprint = t_move[2]
		creep = t_move[3]
	elif mode == "game" and not kiosk.is_open() and not settings_panel.is_open() and not bright_card.is_open() and not _esc_menu_shown():
		f = Input.get_action_strength("forward") - Input.get_action_strength("back")
		r = Input.get_action_strength("right") - Input.get_action_strength("left")
		sprint = Input.is_action_pressed("sprint")
		creep = Input.is_action_pressed("creep")
	var raised: bool = t_raise if t_raise != null else (raise_latch or (mode == "game" and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)))
	var me: Dictionary = snap.get("me", {})
	# The Reactor's crawl is creep-only: client/play_link.gd creeps a body inside it and stops a standing one at its
	# mouth (sim/station.gd crawl_step_ok, the host's own check), with the prompt below.
	var hold: bool = t_hold if t_hold != null else (mode == "game" and Input.is_action_pressed("use") and bool(me.get("nearHold", false)))
	var use: bool = t_use if t_use != null else (mode == "game" and not kiosk.is_open() and not settings_panel.is_open() and Input.is_action_pressed("use"))
	if _tap_hide_at >= 0 and not use:
		pending_hide = pending_hide or _ticks() - _tap_hide_at <= TAP_MS
		_tap_hide_at = -1
	var call: bool = (pending_call or pending_call_asked) and bool(me.get("canCall", false))
	# WA1: on the Ward F is what its line says: a door's, a winch's or a crewmate's, or else the button's, never two at once.
	if call and not pending_call_asked and _ward_prompt() != "":
		call = false
	if call and not pending_call_asked and _ward_prompt_on():
		_call_f_held = true
	if _call_f_held and use:
		use = false
	else:
		_call_f_held = false
	# The Playroom: F at a hide's front, or in a hide, is for the hide (the call wins at the lift).
	var my_seek: Variant = snap.get("mySeek")
	# WH1d: in a Ward home's hide (client/play_link.gd wardHide), F gets you out.
	var ward_hide: Variant = snap.get("wardHide")
	var in_hide := _in_hide()
	var seated := my_seek is Dictionary and str(my_seek.get("status", "")) == "taken"
	var hide: bool = pending_hide and not call and (int(snap.get("nearHide", -1)) >= 0 or in_hide or seated)
	# EV1: by a hide with a door, a winch, a crewmate or a crank under F too, F is what the line says (client/ward/view.gd at_the_hide).
	if hide and not in_hide and ward_hide is Dictionary and _ward_prompt_on() and (_ward_prompt() != "" or _ward_floor.f_taken):
		hide = false
	# WH1d: on the Ward F held also works a door; the press that got you into or out of a hide works none while held.
	if ward_hide is Dictionary:
		if hide:
			_hide_f_held = true
		if _hide_f_held and use:
			use = false
		else:
			_hide_f_held = false
	var hide_fast: bool = pending_hide_fast or sprint
	# A desk (the Annex, sim/hiding.gd): no key press. Ctrl held and walking forward at its kneehole crawls
	# under; inside one, S (a new press of it) or F crawls back out. Never fast: Ctrl is a creep.
	var hcam: Dictionary = snap.get("hideCam", {})
	var desk_out := in_hide and str(hcam.get("kind", "")) == "desk" and f < 0.0 and not _desk_back
	_desk_back = in_hide and f < 0.0
	if not in_hide and creep and f > 0.0 and str(snap.get("nearHideKind", "")) == "desk" and not (my_seek is Dictionary and str((my_seek as Dictionary)["phase"]) != "out"):
		hide = true
		hide_fast = false
	elif desk_out:
		hide = true
		hide_fast = false
		f = 0.0
	var pick: bool = pending_pick and not call and not hide
	var mark := pending_mark and not still and not in_hide
	var peel := pending_peel if not still and not in_hide else -1
	pending_mark = false
	pending_peel = -1
	pending_call = false
	pending_call_asked = false
	pending_pick = false
	pending_hide = false
	pending_hide_fast = false
	var hop := pending_hop and not still
	pending_hop = false
	var peek: bool = t_peek if t_peek != null else (in_hide and f > 0.0)
	# The four-slot inventory (S1): the slot asked for (a quick scroll counts on from the last one asked) and a request.
	var inv_sel := -1
	var now_ms := _ticks()
	if pending_inv_sel >= 0:
		inv_sel = pending_inv_sel
	elif pending_inv_step != 0:
		var base: int = _inv_want if (_inv_want >= 0 and now_ms - _inv_want_at < 800) else int(inv_view.sel)
		inv_sel = posmod(base + pending_inv_step, 4)
	if inv_sel >= 0:
		_inv_want = inv_sel
		_inv_want_at = now_ms
	# WA1c: F kept down on what nobody has in hand asks again, where it went down (dangers_view.gd here); anything else that waits goes first.
	if use and pending_inv_op == "" and now_ms - _press_sent >= PRESS_AGAIN and dangers_view != null and is_instance_valid(dangers_view) and dangers_view.press_again \
			and dangers_view.here:
		var tapped := _tap_hide_at   # (the tap that hides is still F's first moment)
		if press_lock():
			dangers_view.asked()
		_tap_hide_at = tapped
	var inv_op := pending_inv_op
	var inv_arg: Variant = pending_inv_arg
	if sprint and not _sprint_was_held and not still and inv_op == "" and snap.get("wind") is Dictionary and link != null:
		if int(snap.wind.get(link.my_id(), 0)) in [1, 2] and bool(me.get("winded", false)):
			inv_op = "skill"
			inv_arg = 3
	_sprint_was_held = sprint
	pending_inv_sel = -1
	pending_inv_step = 0
	pending_inv_op = ""
	pending_inv_arg = null
	var aspect := 480.0 / 270.0
	var hfov := rad_to_deg(2.0 * atan(tan(deg_to_rad(VFOV) * 0.5) * aspect))
	return {"dt": dt, "f": f, "r": r, "sprint": sprint, "creep": creep, "yaw": yaw, "pitch": pitch,
		"hfov": hfov, "vfov": VFOV, "raised": raised and not still, "call": call, "hold": hold, "pickUp": pick, "still": still, "use": use, "mark": mark, "peel": peel,
		"hide": hide, "hideFast": hide_fast, "peek": peek, "hop": hop,
		# Findables (FD10): F held for the search client/search_view.gd offered on the last frame.
		"search": search_view.want_search and not hide and not call, "searchFast": search_view.want_fast,
		"invSel": inv_sel, "invOp": inv_op, "invArg": inv_arg, "skipReelAt": _reel_skip_at,
		"deal": _deal_answer(),
		# VC1: how loud this player is (the loudest window since the last frame), and whether the microphone listens.
		"voice": mic.take() if mic != null else 0, "mic": mic != null and mic.listening()}

## DF1: the host's "pressure" block of the newest snapshot (Protocol "pressure"), or null (cycle 1, the pressures off).
func _pressure() -> Variant:
	if link == null:
		return null
	var lc := link.client()
	return (lc.latest as Dictionary).get("pressure") if lc != null and lc.latest is Dictionary else null

func _game_frame(s: Dictionary, dt: float) -> void:
	var now := _ticks()
	snap = s
	if s.get("autoYaw") != null:
		yaw = float(s["autoYaw"])
	var placed: Variant = s.get("placed")
	var placed_turn: Variant = placed_view_yaw(placed, _looked_since_ride)
	if placed_turn != null:
		yaw = float(placed_turn)
		pitch = 0.0
	if placed is Dictionary:
		_looked_since_ride = false
	# (The late visitor already received the practice floor's same-depth plan while still on Ready-up.)
	if s.has("plan") or not _held.is_empty() or (level == null and link.plan_dict.get("place") == "orientation"):
		if not _arrive(s):
			return
		_build_floor(s["plan"])
	if level == null:
		return
	_mark("build")
	if _ward_prison_pending and level.has_meta(&"prison"):
		_ward_prison_pending = false
		print("WARD REVIEW PRISON id=%s rendered=true" % link.my_id())
	announcer.place = str(link.plan_dict.get("place", ""))
	var quota_client := link.client()
	announcer.late_floor = late_floor_of(quota_client.latest if quota_client != null else null)
	announcer.ward_called = ward_called_on(quota_client.latest if quota_client != null else null)
	announcer.playroom_call_ready = announcer.place == "playroom" and str(s.get("phase", "")) == "away" \
		and quota_client != null and QuotaView.floor_met(quota_client.quota())
	announcer.days_on = s.get("day") != null
	announcer.day_lock_on = DayView.lock_of(s.get("day")) != null
	announcer.see(s)   # FT1: BANK open, the windows open, a friend standing
	announcer.my_id = link.my_id()
	hud.mark_line = ""
	var pad: Variant = s.get("annexPad")
	if marks_view != null and pad is Dictionary:
		# TEXT2: short, and shown only when it changes (and on arrival) for MARK_SHOW_MS, or while Tab is held.
		var ml := "MARKS %d/%d%s" % [int(pad["pad"]), int(pad["size"]), "   Q" if int(pad["pad"]) > 0 else ""]
		if ml != _mark_text:
			_mark_text = ml
			_mark_at = now
		if now - _mark_at < MARK_SHOW_MS or hud.display:
			hud.mark_line = ml
		marks_view.show_marks(s["annexMarks"], link.plan, link.names())
		annex_notes_view.show_notes(s.get("annexNotes", []))
	_present(s.get("events", []), now)
	_show_finds_events(s, now)
	inv_view.on_events(s.get("events", []), link.my_id(), link.names(), now, sfx)
	_mark("present")
	for em: Dictionary in s.get("emotes", []):
		others.play_emote(str(em["player"]), str(em["emote"]))
		emotes_seen.append({"player": em["player"], "emote": em["emote"]})
		if emotes_seen.size() > 40:
			emotes_seen.pop_front()
	var me: Dictionary = s["me"]
	var ended := not hud.end_lines.is_empty() or str(s.get("phase", "")) == "ended"
	var still := _noise_on() or ended

	# The camera: at this frame's eye height (standing, creeping, down; play_link.gd `eye`).
	_minder_comes(s, now)
	cam.position = PlayLink.camera_point(me)
	# The Playroom: in a hide the camera sits back in it or leans to the gap, turned only within the gap.
	var hc: Dictionary = s.get("hideCam", {})
	if not hc.is_empty():
		cam.position = Vector3(float(hc["x"]), float(me["y"]) + float(me["eye"]), float(hc["z"]))
		yaw = float(hc["yaw"])
		pitch = float(hc["pitch"])
	var my_seek: Variant = s.get("mySeek")
	var held := my_seek is Dictionary and (str((my_seek as Dictionary)["phase"]) != "out" or str((my_seek as Dictionary)["status"]) != "ok")
	# WH1d: in a Ward home's hide the camera is the hide's, as in every floor's.
	if hc.get("ward", false) == true:
		held = true
	cam.rotation = Vector3(pitch, yaw, 0)
	# DG0: the floor's dangers (client/dangers/dangers_view.gd): their views, prompts, a blinded screen, a stumble.
	_dangers_frame(s, me, dt)
	_mark("dangers")
	if dangers_view != null:
		cam.rotation.z = dangers_view.shake()
		# DG0R4: a kind's hold lurch tips the view (a positive dip looks down).
		cam.rotation.x -= dangers_view.lurch_now().y
	if not held:
		_eye_check(me)
	# DV1: out, the camera goes to a crewmate's eyes (before the crew is drawn, so their own figure is hidden).
	_update_watch(s, held)
	_mark("watch")

	# The Orderly: drawn from the frame (in the dark too: T20a), never while taken.
	var o: Dictionary = s["orderly"]
	# Two-watcher Stillness (T19a): the watched walk (set before the pose), and the eye marks. A run without a
	# count (solo, the rules bridge) has one mark, lit while it is seen.
	if orderly.has_method(&"set_watched"):
		orderly.call(&"set_watched", o.get("watchedAt"))
	if orderly is OrderlyView:
		var room_client := link.client()
		(orderly as OrderlyView).bellydance_on_catch = room_client != null and room_client.catch_dance_enabled()
		(orderly as OrderlyView).set_host(room_client)   # OH1: whom he caught, and where they lie
		var strain := room_client.drawn_strain if _resident_kind == "orderly" and room_client != null else 0.0
		(orderly as OrderlyView).set_held_hunt_strain(strain, bool(o.get("held", false)), bool(o.get("frozen", false)), str(o.get("mode", "")),
			room_client.drawn_pull if room_client != null else 0.0, room_client.drawn_at() if room_client != null else -1.0)
		var shove := room_client.drawn_shove if _resident_kind == "orderly" and room_client != null else 0.0
		var push := room_client.drawn_push if room_client != null else Vector2.ZERO
		_push_sounds(0, shove, push, orderly as OrderlyView, bool(o.get("visible", false)))
		(orderly as OrderlyView).set_shove(shove, str(o.get("mode", "")), push)
	if orderly is TempView: (orderly as TempView).host_clicks(link.client())   # TL1: the host says when the stapler clicks
	orderly.call(&"show_pose", o.get("pose"), bool(o.get("visible", false)) and not _noise_on() and not _no_resident)
	_mark("pose")
	var seen := bool(o.get("seeing", false)) and _resident_kind != "minder"
	hud.eyes = o.get("eyes", {"on": seen, "need": 1, "lit": 1, "all": true}) if not _noise_on() and not _no_resident else {}
	_show_second(s, dt, seen)

	# Everyone else, and their name tags (not through walls, fading with distance, not in the dark).
	var dark: bool = s["dark"]
	# DG0R4: the pinned players a kind's view draws itself are not drawn lying here too.
	others.drawn_elsewhere = dangers_view.self_drawn() if dangers_view != null else {}
	others.update(dt, _ward_unwrapped(s["others"]), cam.position)
	_show_split(s, dt)
	_name_tags(s, dark)
	_mark("others")

	# The lights: a blink's warning flickers, the dark is deep, the emergency lighting comes up.
	var warn: bool = s["warn"]
	if not dark:
		dark_since = -1
	elif dark_since < 0:
		dark_since = now
	emergency = _emergency_level((now - dark_since) / 1000.0) if dark else 0.0
	light = 1.0
	var blink: Variant = s.get("blink")
	if dark:
		light = 0.07 * (1.0 - 0.7 * emergency)
	elif warn and blink is Dictionary and bool((blink as Dictionary)["blackout"]):
		var left := maxf(0.0, float((blink as Dictionary)["at"]) - float(s["t"]))
		if float(blink["len"]) == 0.0:
			light = GardenView.failing_light(float(blink["warn"]), left)
		else:
			var period := 260 if left > 2.0 else (150 if left > 1.0 else 70)
			var sag := 0.55 if left > 2.0 else (0.4 if left > 1.0 else 0.28)
			light = 0.1 if ((now / period) % 2 == 0 or (now / 37) % 7 == 3) else sag
	elif warn:
		light = 0.18 if ((now / 55) % 4 == 1 or (now / 140) % 3 == 2) else 0.6
	var was_out := _lights_out
	_lights_out = _is_lights_out(s)
	if _lights_out:
		_looked_since_ride = false   # UX1: the morning's car faces its doors
	# PN1: what this player carries as the lights go out, to name on waking what the night cleared.
	if _lights_out and not was_out:
		_night_bag = InventoryViewScript.carried(inv_view.slots)
	if _lights_out:
		light = 0.0   # the prison at lights out: only the cells' night lights
	# ED1: Lights Out, taken on the ride down: this floor's lights stay out (the lift keeps its own).
	if str(s["phase"]) != "riding" and DealViewScript.lights_out(_deal_block(), _deal_depth(), _deal_day()):
		light = minf(light, DEAL_DARK)
	level.set_light_level(light)
	sfx.set_hum(light, dark or (dangers_view != null and is_instance_valid(dangers_view) and dangers_view.hush))
	sfx.world(dt, s, emergency)
	level.set_emergency(emergency)
	level.update_lights(dt, cam.global_position)
	_mark("lights")
	env.ambient_light_color = level.ambient_color(emergency)
	# LK1: a place may set its own lit fill (the Arboretum's cool dusk); it still goes with the lights.
	env.ambient_light_energy = lerpf(float(level.get_meta(&"ambient_energy", 0.12)), 0.05, emergency) * maxf(light, emergency)
	# LK1: a place whose fog is a lit dusk (the Arboretum's) gives a dark one too: the blackout's fog is not a glow.
	if level.has_meta(&"fog_color_dark"):
		env.fog_light_color = (level.get_meta(&"fog_color_dark") as Color).lerp(level.get_meta(&"fog_color") as Color, clampf(light, 0.0, 1.0))
	# The near light: as much as it is dark (a place that is dark with its lamps on says how much: the Arboretum).
	var near := clampf(maxf(1.0 - light, float(level.get_meta(&"near_light", 0.0))), 0.0, 1.0)
	# DG0D: a danger's dark region at the camera, or within the near light's reach of it, brings the near light on as
	# the blink's dark does (and nothing else of the blink: the floor's lamps, the hum and the name tags go by `dark`).
	var near_before := near
	if dangers_view != null and is_instance_valid(dangers_view):
		near = maxf(near, DANGER_DARK_NEAR * DangersView.near_dark(dangers_view.block, float(s.get("hostNow", 0.0)), int(me.get("level", 0)), cam.global_position, NEAR_LIGHT_REACH))
		# PZ2: on a floor with the breakers, only inside the cut block and its doorways, in place of the line above.
		if dangers_view.cut_near >= 0.0:
			near = maxf(near_before, DANGER_DARK_NEAR * dangers_view.cut_near)
	near_light.light_energy = NEAR_LIGHT_ENERGY * near * float(level.get_meta(&"near_light_gain", 1.0))
	near_light.visible = near > 0.02
	var steady: Dictionary = s.get("steady", {})
	var light_trade := int(steady.get(link.my_id(), Upgrades.TradeOffer.AVAILABLE))
	near_light.omni_range = NEAR_LIGHT_REACH + (0.5 if light_trade in [Upgrades.TradeOffer.LEARNED, Upgrades.TradeOffer.UNDO] else 0.0)
	# Dead lamps (DF1, the host's "pressure" block from floor 8): the near light reaches only so far, or not at all.
	var pressure: Variant = _pressure()
	if pressure is Dictionary and float(pressure["light"]) >= 0.0:
		var reach := minf(NEAR_LIGHT_REACH, float(pressure["light"]))
		if reach <= 0.0:
			near_light.visible = false
		else:
			near_light.omni_range = reach + (near_light.omni_range - NEAR_LIGHT_REACH)
	# ED1: the Novelty Torch: the carrier's own light is weaker and flickers (the same flicker on every screen).
	if str(s["phase"]) != "riding" and DealViewScript.carrier_here(_deal_block(), &"torch", _deal_depth(), _deal_day()) == link.my_id():
		near_light.light_energy *= _torch_factor(float(s.get("hostNow", 0.0)))
	if level.has_meta(&"arboretum"):
		var garden_view := level.get_meta(&"arboretum") as GardenView
		if garden_view != null:
			garden_view.show_footing(dark and blink is Dictionary and float(blink["len"]) == 0.0, cam.global_position, near_light)
	env.background_color = Color(0.02, 0.025, 0.025) * light
	# DG0D: the near light as the danger views read it (kind_view.gd near_light_reach / near_light_at).
	if dangers_view != null and is_instance_valid(dangers_view):
		dangers_view.near_at = cam.global_position
		dangers_view.near_reach = near_light.omni_range if near_light.visible else 0.0

	# The lift: doors, indicator, votes, buttons.
	var phase := str(s["phase"])
	var practice := _resident_kind == "orientation"
	if practice:
		OrientationView.show_standees(level, s.get("orientationStandees"), float(s["hostNow"]))
	# T6C: drawn shutting from the bell while the rules' doors close (Session.doors_drawn_open).
	lift.set_doors(bool(s["doorsOpen"]) and Session.doors_drawn_open(phase, s.get("bellLeft")))
	# LS1: the wipe's scene opens and closes the empty car's doors on its own clock.
	if wipe_on and wipe_scene != null:
		lift.set_doors(WipeScene.doors_open(float(s.get("hostNow", 0.0)) - _wipe_at))
	_show_indicator(now)
	lift.set_vote(str(me["side"]) if me.get("side") != null else "")
	lift.set_call_lit(phase == "coming")
	lift.set_hold_lit(bool(s["held"]))
	lift.set_light(1.0 if not dark else 0.1)
	var faces := link.crew_faces()
	lift.set_faces(faces)
	if orderly is OrientationView:
		(orderly as OrientationView).set_crew(faces)
	var reel: Variant = _active_reel(s)
	if reel == null or _reel_skip_at != reel["started"]:
		_reel_skip_at = null
	var reel_client: Variant = link.client() if link != null else null
	if reel is Dictionary and reel_client != null and reel_client.latest is Dictionary:
		# The reel's closing line counts who really went down and who came up (client text only).
		reel = ReelView.with_counts(reel, reel_client.latest["players"])
	lift.show_reel(reel, float(s.get("hostNow", 0.0)), link.my_id(), _reel_skip_at)
	lift.update(dt)
	_mark("lift")
	if level.has_meta(&"prison"):
		# The face kiosk's screen shows this player's own face.
		var pv: Object = level.get_meta(&"prison")
		if str(pv.get("kiosk_face")) != start.face_code:
			pv.call("set_kiosk_face", start.face_code)
	# WN1: the Ward's lift has its own calls (client/ward/view.gd play_event); not the plan's car's bell over them.
	if phase == "boarding" and (_ward_floor == null or announcer.ward_called):
		var bell_left := float(s["bellLeft"])
		for w: float in BELL_WARNINGS:
			if prev_bell_left > w and bell_left <= w:
				sfx.play("bell_warn")
		if prev_bell_left > ANNOUNCE_BELL_AT and bell_left <= ANNOUNCE_BELL_AT:
			announcer.bell_soon()
		prev_bell_left = bell_left

	# The instrument and the sounds.
	var inst: Variant = s.get("inst")
	var tick_hz := 0.0
	var loud := 0.0
	if inst is Dictionary:
		var id: Dictionary = inst
		tick_hz = float(id["tickHz"])
		loud = float(id["loudness"])
		tick_acc += tick_hz * dt
		var ticks := int(floorf(tick_acc))
		tick_acc -= ticks
		inst_view.update_view(dt, bool(id["raised"]), str(id["needle"]), float(id["value"]), id["distance"], tick_hz, ticks, float(me["speed"]))
	var cl: Variant = s.get("call")
	var machine := 0.0
	if phase == "coming" and cl is Dictionary:
		var cd: Dictionary = cl
		machine = (1.0 - float(cd["floorsAway"]) / maxf(1.0, float(cd["floors"]))) * (0.5 if bool(cd["falseStop"]) else 1.0) + 0.05
	var car: Dictionary = link.plan_dict["car"]
	var trolley_at: Variant = (orderly as OrderlyView).trolley_squeak_at() if orderly is OrderlyView else null
	var lc := link.client()
	var nerve: Variant = lc.latest.get("nerve") if lc != null and lc.latest is Dictionary else null
	hud.nerve = nerve if nerve is Array else []
	# NERVE3: Tab promises only what this floor gives.
	var nerve_place := StringName(str(link.plan_dict.get("place", "")))
	hud.nerve_returns = not _on_native_ward()
	hud.nerve_alone = not nerve_place in [Places.ANNEX, Places.ANNEX2] or not hud.nerve_apart_costs()
	# NERVE2: a carton is drunk only where the bar shows and the room has its shop and inventory (sim/run.gd "use");
	# the shaken hint offers CREW only while another crewmate is on their feet.
	var juice_here: bool = not hud.nerve.is_empty() and s.get("shop") != null and s.get("inv") != null
	inv_view.can_drink = juice_here
	hud.nerve_juice = juice_here
	var crew_up := false
	for x: Dictionary in s.get("others", []):
		if bool(x.get("active", true)) and str(x.get("status", "")) == "ok":
			crew_up = true
	hud.nerve_crew = crew_up
	hud.nerve_friend = crew_up or (s.get("others", []) as Array).any(func(x: Dictionary) -> bool: return str(x.get("status", "")) == "down")
	hud.nerve_drinking = link.drink_until > float(s.get("hostNow", 0.0))
	var shaken: bool = hud.nerve_shaken() and not still and me["status"] == "ok"
	var exertion := float(me["exertion"]) if not still else 0.0
	# GASP1: being shaken is no exertion: the breath of it comes and goes by itself (client/shaken_breath.gd).
	var breath_nerve := Sfx.ShakenBreath.SHAKEN if shaken else (Sfx.ShakenBreath.STEADY if not still and me["status"] == "ok" else Sfx.ShakenBreath.OUT)
	var wheels_say: Dictionary = o["squeak"] if _resident_kind in ["orderly", "orientation"] and not _no_resident else {}
	if _resident_kind == "orderly" and not _no_resident:
		wheels_say = AirSound.with_stand(wheels_say, sfx.wheels, link.plan, o.get("pose"), o, link.view_body(), float(me["eye"]))
	sfx.update(dt, wheels_say, o.get("pose"), tick_hz, loud, exertion, bool(me["winded"]), machine,
		Vector3(float(car["doorX"]), float(car["floorY"]) + 1.5, float(car["doorZ"])), float(o.get("speed", 0.0)), trolley_at, breath_nerve)
	_mark("sfx")
	if not _entry.has("carUnix"):
		_entry["carUnix"] = Time.get_unix_time_from_system() * 1000.0
	# The welcome's hold runs from the first frame of the car on this screen.
	if _welcome_armed and _welcome_due < 0.0:
		_welcome_due = _now() + WELCOME_HOLD
	if _welcome_armed and _now() >= _welcome_due and not _welcome_pending:
		_welcome_armed = false
		_welcome_due = -1.0
		_entry["welcomeUnix"] = Time.get_unix_time_from_system() * 1000.0
		announcer.start_run()
	# IV1: while the ride-up reel or the prison's cassette plays, the voice's chatter waits for it.
	var deck := get_node_or_null("ReactorStation")
	announcer.hold_chatter = reel != null or (deck != null and deck.has_method("playing") and deck.playing())
	announcer.hold_all = warned() or charge_heard()   # BC2, AV7A
	announcer.hold_start = charge_near()   # PO1
	announcer.at_a_job = job_at_hand()   # PO2
	_tell_of_trolleys(o)   # LISTEN1
	announcer.me_down = str(me.get("status", "ok")) != "ok"
	announcer.catch_on = _noise_on() or (caught_scene != null and bool(caught_scene.call(&"playing", now)))
	announcer.under_the_smile(_picture_held(now))   # AV7A
	# PO1: on the Hanging Ward the hand is over the lens as the run ends: the catch's static comes and goes before the
	# voice says so, with its caption.
	if snap.get("wipe") is Dictionary and _noise_on() and not wipe_on and announcer.late_floor == "ward":
		announcer.hold_lines(100)
	hud.warned = warned()
	# Nothing is said before the welcome (findables-and-day.md section 2: the car and the crew come first).
	if not _welcome_armed:
		announcer.update()
	if _now() - float(_entry.get("enteredAt", -INF)) < WELCOME_HOLD and announcer.speaking():
		_entry["voiceEarly"] = true
	sfx.duck(announcer.speaking(), dt)
	_mark("welcome")

	# The picture and the display.
	var noise := _noise_on() and not _ward_scene_on(now)
	# CS1: a resident's caught scene draws its own black (client/caught_scene.gd).
	var black := caught_at >= 0 and now - caught_at < BLACK_MS and not _catch_scene and not _ward_scene_on(now)
	tape_mat.set_shader_parameter("darkness", 1.0 if dark else 0.0)
	tape_mat.set_shader_parameter("tired", 0.85 * pow(exertion, 1.4))
	tape_mat.set_shader_parameter("shaken", 1.0 if shaken else 0.0)
	tape_mat.set_shader_parameter("snow", 1.0 if (noise and not black) else 0.0)
	tape_mat.set_shader_parameter("glitch", 1.0 if noise else 0.0)
	hud.black = black
	hud.annex_forehead_note = _annex_note_at >= 0 and now >= _annex_note_at and _resident_kind == "temp" and str(me.get("status", "")) == "down"
	# With the down rule the timer says it instead (client/down_view.gd).
	hud.went_down = caught_at >= 0 and now - caught_at >= BLACK_MS + NOISE_MS and now - caught_at < BLACK_MS + NOISE_MS + LINE_MS and ending.is_empty() and s.get("downs") == null
	var tapes: Dictionary = s["tapes"]
	hud.set_tapes(int(tapes["count"]), float(tapes["value"]))
	hud.subtitle = announcer.shown(lc.quota() if lc != null else null)
	hud.subtitle_solid = false
	hud.skip_line = ""
	hud.subtitle_cols = Hud.BRIEF_COLS if announcer.briefing() else Hud.SUBTITLE_COLS
	# The Tenant clock (TT1): the host's deadline against the newest snapshot's host time.
	var tenant := TenantClock.line(lc.latest if lc != null else null)
	hud.tenant_line = str(tenant["text"])
	hud.tenant_warn = bool(tenant["warn"])
	# HUD1: the clock on the glass only at its moments (doors, 5:00, 2:00, the last minute; always on Tab), and the
	# voice's caption at each, from the host's clock.
	var beat := tenant_beats.step(lc.latest if lc != null else null)
	hud.tenant_beat = bool(beat["show"])
	if str(beat["moment"]) != "" and not _welcome_armed:
		var tl: Dictionary = (lc.latest as Dictionary)["tenant"]
		announcer.tenant_beat(str(beat["moment"]), roundi(float(tl.get("len", 600.0)) / 60.0))
	hud.place = str(s.get("depth", "")) + str(s.get("place", ""))
	_sync_display()	# HUD1b: the lift's paper notice: the floor's minutes from the host's clock (kept through a ride), and the rates
	# printed on this floor (the Playroom's).
	if lc != null and lc.latest is Dictionary and (lc.latest as Dictionary).get("tenant") is Dictionary:
		_notice_minutes = roundi(float(((lc.latest as Dictionary)["tenant"] as Dictionary).get("len", 0.0)) / 60.0)
	if lift != null and is_instance_valid(lift):
		lift.show_notice(_notice_minutes, PackedStringArray([hud.anger_rates, hud.health_rates]))
		lift.show_stairs(lc.latest if lc != null else null)   # HU2: the Tenant's lamp row over the doors
	_deal_frame(s)
	_terminal_frame(s)
	_mark("terminal")
	if reel != null and bool(s.get("playing", true)):
		# The picture stays in the car. The subtitle remains legible through the camcorder
		# at any seat, and eligible crew outside the car still get a vote prompt.
		var view := lift._reel_view
		hud.skip_line = view.status_text   # AV7V: in its own place, never a caption's last row
		var spoken := hud.subtitle
		hud.subtitle = view.subtitle() if bool(me.get("aboard", false)) else ""
		# A line spoken over the reel keeps its words on screen, above the reel's (AV7A: whichever line it is: with nobody
		# left the reel already runs behind the Minder's smile, and what the voice said with it had no caption).
		if spoken != "":
			hud.subtitle = spoken + ("\n" + hud.subtitle if hud.subtitle != "" else "")
		hud.subtitle_solid = true
	hud.center_note = error_text if error_text != "" else ("WATCHING: YOU JOIN AT THE NEXT STOP" if not bool(s.get("playing", true)) else "")
	hud.wheel_on = wheel_open
	hud.wheel_labels = EMOTE_LABELS
	hud.wheel_sel = _wheel_sel() if wheel_open else -1
	# The menu (the controls) shows after Esc, while the mouse is free. Free without Esc (the browser on
	# entering, or the window lost the mouse): one line, CLICK TO LOOK, instead (findables-and-day.md section 2).
	var free := error_text == "" and not automated and not wheel_open and not kiosk.is_open() and not settings_panel.is_open() and not bright_card.is_open() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and hud.end_lines.is_empty()
	hud.menu_on = t_menu or (free and _esc_menu)
	hud.click_to_look = free and not _esc_menu and not t_menu
	if _now() - float(_entry.get("enteredAt", -INF)) < WELCOME_HOLD and hud.menu_on:
		_entry["menuEarly"] = true
	var prompt := ""
	var station := _station()
	_update_remission_notice(s)
	var bed: Variant = s.get("bed")
	var home := s.get("day") != null and int(s["depth"]) == 0 and bed is Dictionary
	hud.prompt_fill = -1.0
	hud.prompt_low = false
	# Down first, then out (client/down_view.gd): your own timer or the out screen, or a crewmate to help.
	var holding: bool = t_use if t_use != null else (mode == "game" and not kiosk.is_open() and not settings_panel.is_open() and Input.is_action_pressed("use"))
	down_view.update(s, link.my_id(), link.names(), holding, announcer.place, _pressure())
	_mark("down")
	# DG0: a crewmate pinned by a danger is cut down or pulled up by the heal's own hold; the words say which.
	if dangers_view != null:
		_danger_down_words(s, holding)
	var me_down := str(me["status"]) == "down" or str(me["status"]) == "out" or _left_out(s)
	# The four-slot inventory (S1): the squares and what F would take or give here, from the host's block.
	var lc0 := link.client()
	inv_view.update(s.get("inv"), link.my_id(), me if not (me_down or ended or noise or _lights_out) else {}, s.get("others", []), yaw, lc0.tuning if lc0 != null else null)
	# PN1: on waking in the cells, one line names what was carried at lights out and is gone (nothing if nothing).
	for e: Dictionary in s.get("events", []):
		if str(e.get("type", "")) == "wokeUp":
			var cleared := InventoryViewScript.cleared_line(_night_bag, inv_view.slots)
			if cleared != "":
				inv_view.say(cleared, now, InventoryViewScript.CLEARED_MS)
			_night_bag = []
	inv_view.hidden_now = hud.black or not hud.end_lines.is_empty() or hud.menu_on or hud.out_on or crew_watch.watching
	inv_view.show_pickups(spots_root)
	# The shop and the cabinet (S2): the card shows the host's blocks, and closes when you walk away or cannot use it.
	var at_cab := _at_my_cabinet()
	cab_view.update(s.get("shop"), s.get("inv"), link.my_id(), lc0.tuning if lc0 != null else null)
	if cab_view.is_open() and (not at_cab or me_down or ended or _lights_out):
		cab_view.close()
	shop_view.update(s.get("shop"), link.my_id(), lc0.tuning if lc0 != null else null, float(s.get("hostNow", 0.0)))
	skills_view.update(s.get("skills"), s.get("wind"), s.get("shoes"), link.my_id(), shop_view.credits, s.get("events", []), now, s.get("porter"), inv_view.slots, s.get("longBurn"), s.get("medic"), s.get("steady"), s.get("listener"))
	shop_view.on_events(s.get("events", []), link.my_id(), now, sfx)
	shop_view.show_world(spots_root, cam, s.get("shop"), float(s.get("hostNow", 0.0)), now, sfx)
	_mark("shop")
	# WN2: on the Ward the floor plan's level is hidden (_ward_frame); the lights hang in the Ward's world instead.
	var lights_in: Node3D = _ward_floor if _ward_floor != null and is_instance_valid(_ward_floor) else level
	flare_view.update(lights_in, s.get("flares"), link.my_id(), float(s.get("hostNow", 0.0)))
	shop_view.flare_blind = flare_view.blind
	# LAMP1: this player's own beam is posed every drawn frame from this screen's eye and aim (the rules' own formula,
	# sim/lamp.gd: the body's eye point, the view's yaw and pitch), not from the host's row 20 times a second, a round
	# trip late. Watching a crewmate or not on their feet, the row poses it.
	var own_eye := {}
	if str(me.get("status", "")) == "ok" and not crew_watch.watching:
		own_eye = {"at": PlayLink.camera_point(me), "yaw": yaw, "pitch": pitch}
	lamp_view.update(lights_in, s.get("lamps"), link.my_id(), own_eye, dt)
	_mark("lamp")
	# ED1: the Novelty Torch's carrier's carried lamp too, as everyone sees it.
	var torch_by := DealViewScript.carrier_here(_deal_block(), &"torch", _deal_depth(), _deal_day()) if str(s["phase"]) != "riding" else ""
	for lamp_id: String in lamp_view.beams:
		var beam: SpotLight3D = lamp_view.beams[lamp_id]
		if is_instance_valid(beam):
			beam.light_energy = LampViewScript.BEAM_ENERGY * (_torch_factor(float(s.get("hostNow", 0.0))) if lamp_id == torch_by else 1.0)
	if shop_view.is_open() and (station != "shop" or me_down or ended or _lights_out):
		shop_view.close()
	if skills_view.is_open() and (s.get("skills") == null or station != "skills" or me_down or ended or _lights_out or _wake_left(s) >= 0.0):
		skills_view.close()
	for e: Dictionary in s.get("events", []):
		if str(e.get("type", "")) == "bought" and str(e.get("playerId", "")) == link.my_id():
			sfx.play("shop_bought" if sfx.recorded.has("shop_bought") else "teller_ding")
		elif str(e.get("type", "")).begins_with("rec"):
			if str(e.get("type", "")) in ["recDecided", "recSettled", "recCue"]:
				rec_view.event(e, float(s.get("hostNow", 0.0)))
			# G1: the player's own stake ends with one line saying what it came to or where it went; a refusal, why.
			var rec_note := RecView.note_for(e, link.my_id(), link.names(), _lights_out, _wake_left(s) >= 0.0, _rec_savings(), rec_view.landed_of(e))
			if rec_note != "":
				inv_view.say(rec_note, now)
	var wake_left := _wake_left(s)
	var skills_open := s.get("skills") != null and s.get("bed") is Dictionary and not _lights_out and wake_left < 0.0
	if level.has_meta(&"prison"):
		level.get_meta(&"prison").call("set_shop_open", s.get("shop") != null, skills_open)
	annex_note_focus = {}
	if annex_notes_view != null and not (me_down or ended or noise or hud.menu_on or wheel_open or note_reader.is_open()) \
			and str(me.get("status", "")) == "ok" and not bool(me.get("aboard", false)):
		annex_note_focus = annex_notes_view.focus(link.plan, cam.position, -cam.basis.z, int(me["level"]))
	_update_search(s, me, home, station, me_down or ended or noise or kiosk.is_open() or _lights_out)
	_mark("search")
	if not ended and not noise and not kiosk.is_open() and not _lights_out and not me_down:
		if note_reader.wall_text != "":
			prompt = ""
		elif _in_hide():
			prompt = ""   # WR7: F is the way out, and the hide's own line says so (client/hide_view.gd seek_note). WR8: beside a downed friend too
		elif down_view.prompt != "":
			prompt = down_view.prompt
			hud.prompt_fill = down_view.fill
		elif dangers_view != null and dangers_view.prompt != "":
			prompt = dangers_view.prompt
		elif dangers_view != null and dangers_view.press >= 0:
			prompt = dangers_view.press_prompt   # PZ1: the drum, the handle or the find you look at
			hud.prompt_fill = dangers_view.press_fill
		elif cab_view.is_open() or shop_view.is_open() or skills_view.is_open():
			prompt = ""
		elif at_cab:
			prompt = "F  OPEN YOUR CABINET"
		elif home and wake_left < 0.0 and bool((bed as Dictionary)["inBed"]):
			prompt = "F TO GET UP"
		elif home and wake_left < 0.0 and bool((bed as Dictionary)["atBunk"]):
			prompt = InventoryViewScript.sleep_prompt(inv_view.slots)
			hud.prompt_fill = float((bed as Dictionary)["hold"])
		elif _remission_readable:
			prompt = "F  READ REMISSION NOTICE"
		elif home and wake_left < 0.0 and rec_view.prompt != "":
			prompt = rec_view.prompt   # G1: the bay of the Recreation Room the player stands at (not in the morning wake)
			# G2F: on the low row, and held back while the inventory's note (a result or a refusal) shows there.
			if inv_view.message_now(now) != "":
				prompt = ""
			hud.prompt_low = true
			if rec_view.wants_hold and _rec_f_at >= 0.0:
				hud.prompt_fill = clampf((_ticks() / 1000.0 - _rec_f_at) / RecView.HOLD_SECONDS, 0.0, 1.0)
		elif station != "":
			var here := Vector2i(floori(float(me["x"]) / Prison.CELL_SIZE), floori(float(me["z"]) / Prison.CELL_SIZE))
			if station == "skills" and skills_open:
				prompt = "F  OPEN SKILLS"
			else:
				prompt = PrisonView.prompt_for(here) if station == "shop" and s.get("shop") != null and wake_left < 0.0 else PrisonView.tonight_prompt_for(here)
		elif deck != null and deck.prompt_line() != "":
			prompt = deck.prompt_line()   # RF2: the prison's cassette deck in reach (client/reactor_station.gd, key E)
		elif wake_left >= 0.0:
			# The morning in the cells (S2): what is in your cabinet goes down with you only if you take it out.
			prompt = "LIFT LEAVES IN %d. CHECK YOUR CABINET" % ceili(wake_left)
		elif phase == "night":
			pass   # home for the night: the car cannot be called
		elif bool(me.get("canCall", false)):
			prompt = QuotaView.CALL_PROMPT
		elif not annex_note_focus.is_empty():
			prompt = AnnexNotesView.PROMPT
		elif practice and phase == "boarding":
			prompt = "ALL CREW ON BANK TO CONTINUE" if int(s["depth"]) == 0 else "ALL CREW ON BANK TO FINISH"
		elif bool(me.get("nearHold", false)):
			prompt = "F  <|> HOLD"
		elif bool(me.get("crawlRefused", false)):
			prompt = CRAWL_PROMPT   # RN3: the crawl's mouth stopped you standing
		elif level.has_meta(&"station") and str(level.get_meta(&"station").get(&"prompt")) != "":
			prompt = str(level.get_meta(&"station").get(&"prompt"))   # RN2: the fuse, the socket, the cassette
		elif _tape_in_reach(me):
			prompt = "F  PICK UP"
		elif inv_view.f_op == "take" and int(s.get("nearHide", -1)) < 0:
			# The four-slot inventory (S1): an item on the floor in reach.
			prompt = inv_view.prompt
		elif search_view.prompt != "":
			# Findables (FD10): the piece in reach, or your search under way with its bar.
			prompt = search_view.prompt
			hud.prompt_fill = search_view.fill
		elif inv_view.f_op == "give" and int(s.get("nearHide", -1)) < 0:
			# The four-slot inventory (S1): facing a crewmate with something in hand (a search in reach comes first).
			prompt = inv_view.prompt
		elif marks_view != null and not (hud.menu_on or _esc_menu or wheel_open or note_reader.is_open() or held) \
				and str(me.get("status", "")) == "ok" and not bool(me.get("aboard", false)) and int(s.get("nearHide", -1)) < 0:
			var feet := Vector3(float(me["x"]), float(me["y"]), float(me["z"]))
			peel_target = marks_view.peel_target(s.get("annexMarks", []), link.plan, feet, cam.position, -cam.basis.z, int(me["level"]))
			if peel_target >= 0:
				prompt = MarkPeel.PROMPT
	if prompt != MarkPeel.PROMPT:
		peel_target = -1
	pending_peel = mark_peel.advance(peel_target, holding, now)
	if prompt == MarkPeel.PROMPT:
		hud.prompt_fill = mark_peel.fill
	# UX1: a new player's one-time key prompts (client/first_steps.gd), only when no other prompt and no inventory note
	# is up: one line at a time. WR8: never in a hide, whose way out it would stand over.
	if prompt.is_empty() and not _in_hide() and not me_down and not ended and not noise and str(me.get("status", "")) == "ok" and inv_view.message_now(now) == "":
		prompt = _first_step_line(s, me)
	# BC2: a patient at the bed stirs: nothing under the crosshair takes the eye from the hand. Being down says its own.
	if warned() and down_view.prompt == "":
		prompt = ""
		hud.prompt_fill = -1.0
	# K2: while the terminal's panel is up its strip prints the prompt (client/terminal_view.gd), so the two never overlap.
	if terminal_view != null:
		terminal_view.prompt = prompt if terminal_view.panel_up() else ""
		if terminal_view.panel_up():
			prompt = ""
			hud.prompt_fill = -1.0
		# K2X: a crewmate's name tag never sits under the panel's border (client/hud.gd tag_at).
		var pr: Variant = terminal_view.last_layout.get("panel") if terminal_view.panel_up() else null
		var clear_of: Array[Rect2] = []
		if pr is Rect2:
			clear_of.append((pr as Rect2).grow(2.0))
		hud.tag_clear_rects = clear_of
	hud.prompt = prompt
	_mark("prompt")
	_show_finds(s, now)
	_show_day_lock(s)
	first_steps.note(inst is Dictionary and bool((inst as Dictionary)["raised"]), s.get("events", []), link.my_id(), bool(me.get("aboard", false)))
	_show_quota(s, now)
	if me_down:
		hud.quota_line = ""
	_show_day(s, now)
	_show_count(s, dt)
	_show_job(s, now)
	hint_cues.update(announcer, s, lc.latest if lc != null else null, lc.quota() if lc != null else null, car_waiting, now)
	_show_down(s, now, dt, noise)
	_mark("hudshow")
	var sk: Variant = s.get("seek")
	if sk is Dictionary and (_seek_hist.is_empty() or _seek_hist[-1][0] != s["t"]):
		var hs := {}
		for sp: Dictionary in (sk as Dictionary)["players"]:
			hs[str(sp["id"])] = sp["health"]
		# The tuned Playroom (T15m): the host's anger in that snapshot too, or null.
		_seek_hist.append([s["t"], hs, (sk as Dictionary).get("anger")])
		if _seek_hist.size() > 80:
			_seek_hist.pop_front()
	_show_end(now)
	_ward_frame(dt)
	_apply_watch()
	_step_caught_scene(s, now)
	_last_stand_frame(s, now)
	_mark("end")

## DV1: out (client/crew_watch.gd), the camera at a crewmate's eyes, looking where they look. Not on the Ward (its
## own watching camera), not at the Playroom's party table (a taken seek row), not during the catch's own scene or
## the end. The player's own `yaw` and `pitch` are left alone: nothing of this reaches the host.
func _update_watch(s: Dictionary, held: bool) -> void:
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	var me := link.my_id()
	# The native Ward: caught by its rule (not the run's status) is out too, after the Ward's own delay.
	var ward_out := false
	var ward_held: Array = []
	if ward_native_on(latest):
		ward_held = ((latest as Dictionary)["ward"] as Dictionary).get("caught", [])
		if ward_held.has(me):
			if _ward_caught_at < 0.0:
				_ward_caught_at = _now()
			ward_out = _now() - _ward_caught_at >= WardFloor.View.WATCH_DELAY
		else:
			_ward_caught_at = -1.0
	else:
		_ward_caught_at = -1.0
	var words: Array = LEFT_OUT_LINES if _left_out(s) else ([] if ward_held.has(me) else DownView.OUT_LINES)
	# LS1: a spotlight locks the view on the last one up.
	# AV7V: tearing free of the web with nobody to help is the player's own work: no other view while it lasts.
	var tearing := ward_native_on(latest) and _ward_floor != null and is_instance_valid(_ward_floor) and _ward_floor.struggle_of(me, 0.0) != null
	var allowed := watch_allowed(s, held, _noise_on(), hud.end_lines.is_empty()) and not tearing
	var lock := LastStandView.lock_for(s, me)
	# CAM1: out, the building's security cameras (client/cam_feed.gd); a crewmate's eyes are one more feed.
	_feed_cameras()
	var out_now := allowed and not crew_watch.deferred and not crew_watch.asked and (ward_out or CrewWatch.is_out(s))
	cam_feed.update(out_now, s, me, lock, _ticks(), _cam_shows)   # AV7V: ms, as its CYCLE_MS and HOLD_MS are
	if cam_feed.eyes_id != "":
		crew_watch.choose(cam_feed.eyes_id)
	crew_watch.update(s, me, link.names(), allowed, words, ward_out, ward_held, lock)
	if cam_feed.on_cam:
		crew_watch.show_camera(cam_feed.eye, cam_feed.yaw, cam_feed.pitch, cam_feed.caption, int(cam_feed.cams[cam_feed.index]["n"]), words, cam_feed.locked)
	_apply_watch()

## CAM1: the Hanging Ward played here has its own cameras (sim/cameras.gd for_ward, from its walk model); elsewhere the
## floor plan's.
func _feed_cameras() -> void:
	var c: Variant = link.client() if link != null else null
	if _ward_floor != null and is_instance_valid(_ward_floor) and c != null and ward_native_on(c.latest):
		if cam_feed.ward_seed() != _ward_floor.seed_value:
			cam_feed.use_ward(_ward_floor, Cameras.for_ward(_ward_floor.model, _ward_floor.seed_value), _ward_floor.seed_value)
	elif cam_feed.ward_seed() >= 0:
		cam_feed.leave_ward()

## CAM1: whether camera `c` shows feet `at` on `lv`: past the plan's walls (the rules' line of sight), or on the Ward past
## its walls as the screen has them.
func _cam_shows(c: Dictionary, at: Vector3, lv: int) -> bool:
	if cam_feed.ward_seed() >= 0 and _ward_floor != null and is_instance_valid(_ward_floor):
		return Cameras.shows(null, c, at, lv, Callable(_ward_floor, &"sees"))
	return link != null and link.plan != null and Cameras.shows(link.plan, c, at, lv)

## DV1, for other code (WC1's web cocoon on the Ward): look through a crewmate's eyes now, whatever the run's status;
## back to your own view; or not yet (your floor's own camera sequence plays). See client/crew_watch.gd.
func watch_crewmate() -> void:
	crew_watch.watch_crewmate()

func stop_watching() -> void:
	crew_watch.stop_watching()

func defer_watching() -> void:
	crew_watch.defer_watching()

## DV1: whether the crewmate's-eyes view may be used this frame (see _update_watch): not at the Playroom's party
## table (seated there, `held`), not in the catch's own noise, not on the end screen.
static func watch_allowed(s: Dictionary, held: bool, noise: bool, no_end: bool) -> bool:
	var my_seek: Variant = s.get("mySeek")
	var seated := held and my_seek is Dictionary and str((my_seek as Dictionary).get("status", "")) == "taken"
	return not seated and not noise and no_end and str(s.get("phase", "")) != "ended"

func _apply_watch() -> void:
	# AV7V: the smile has your own view (_picture_held), and the wipe's scene a camera of its own: neither is a feed.
	var watching := crew_watch.watching and not wipe_on and not _picture_held(_ticks())
	if watching:
		cam.position = crew_watch.eye
		cam.rotation = Vector3(crew_watch.pitch, crew_watch.yaw, 0.0)
	# CAM1: a security camera's picture: a little wider, coarse, grey and grainy (client/tape.gdshader cctv).
	var on_cam := watching and crew_watch.cam >= 0
	cam.fov = CamFeed.FOV if on_cam else VFOV
	if tape_mat != null:
		tape_mat.set_shader_parameter("cctv", 1.0 if on_cam and not cam_feed.raw else 0.0)
	# The feed is the one picture, drawn smaller and slower (CamFeed.SCALE, CamFeed.RATE_MS): a camera's own frame rate.
	if sub != null:
		if on_cam:
			sub.scaling_3d_scale = CamFeed.SCALE
			var now := _ticks()   # AV7V: in ms, as RATE_MS is: by the clock in seconds a feed stood still for 83 of them
			if now - _feed_frame_ms >= CamFeed.RATE_MS or _feed_frame_ms < 0 or crew_watch.cam != _feed_cam:
				_feed_frame_ms = now
				_feed_cam = crew_watch.cam
				sub.render_target_update_mode = SubViewport.UPDATE_ONCE
		elif _feed_frame_ms >= 0:
			_feed_frame_ms = -1
			_feed_cam = -1
			sub.scaling_3d_scale = 1.0
			sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS

## LS1: the caught player's own catch scene keeps the first moments after a catch (another piece's); the wipe's scene
## waits this long after this screen's catch before it takes the picture.
const CATCH_KEEP_MS := 1200
## WC2: the Rigger's catch shows his hand and the whole pull first (client/ward/web_view.gd GRAB and PULL).
const WARD_CATCH_MS := 1850
## WC2: whether the Ward stays on this screen though its lift has gone with nobody: only for this player's own catch by the
## Rigger, and only as long as his hand and the pull last.
## `gone_at` is when the lift was first seen gone without them: the catch is told a frame or two after that.
static func ward_scene_held(catch: bool, caught_at_ms: int, gone_at: int, now: int) -> bool:
	if catch and caught_at_ms >= 0:
		return now - caught_at_ms < WARD_CATCH_MS
	return gone_at >= 0 and now - gone_at < WARD_ROW_MS

## How long the picture waits, clear, for the web's row to come after the catch itself; without one the static shows as before.
const WARD_ROW_MS := 150

## WC2: whether the web's scene has the picture at `now` (this player taken by the Rigger's hand).
func _ward_scene_on(now: int) -> bool:
	if not _ward_catch or caught_at < 0 or not _noise_on():
		return false
	if now - caught_at < WARD_ROW_MS:
		return true
	return _ward_floor != null and is_instance_valid(_ward_floor) and _ward_floor.web_view != null and _ward_floor.web_view.phase in ["grab", "pull", "held"]

## LS1 and CS1: whether the wipe's scene waits on this screen at `now`: CATCH_KEEP_MS after this screen's own catch
## (`caught_at`), and as long after a caught scene started (`scene_at`, -1 for none) that is still playing here, so an
## out player watching the crewmate who is caught sees that crewmate's scene first too (client/crew_watch.gd).
static func wipe_held(caught_at_ms: int, scene_at: int, now: int, keep := CATCH_KEEP_MS) -> bool:
	if caught_at_ms >= 0 and now - caught_at_ms < keep:
		return true
	return scene_at >= 0 and now - scene_at < CATCH_KEEP_MS
## LS1: after the scene, black until the prison is drawn (the ride's last moments), at most this long.
const WIPE_HOLD := 1.5

## LS1 (North Star B7; client/last_stand_view.gd, client/wipe_scene.gd, client/prison_view.gd show_standee), last in the
## frame so it wins the picture: the spotlight's line; in the prison, the standee of the night's last player caught; and
## while the host's wipe block plays on this floor, the wipe's scene (its camera, the figure, the doors, the bars).
func _last_stand_frame(s: Dictionary, now: int) -> void:
	var me := link.my_id()
	var names := link.names()
	var host_now := float(s.get("hostNow", 0.0))
	var stand: Variant = LastStandView.stand_of(s)
	hud.stand_line = LastStandView.line_for(s, me, names) if hud.end_lines.is_empty() else ""
	hud.stand_self = stand != null and str((stand as Dictionary)["id"]) == me
	if level != null and level.has_meta(&"prison"):
		var who := str(s["standee"]) if s.get("standee") != null else ""
		(level.get_meta(&"prison") as PrisonView).show_standee(link.face_of(who) if who != "" else "", str(names.get(who, who)).to_upper() if who != "" else "")
	var w: Variant = s.get("wipe")
	var here := w is Dictionary and level != null and lift != null and int((w as Dictionary)["depth"]) == built_depth and int((w as Dictionary)["depth"]) == int(s["depth"])
	var scene_at := int(caught_scene.get(&"started")) if caught_scene != null and bool(caught_scene.call(&"playing", now)) else -1
	var playing := here and WipeScene.playing(w, host_now) and not wipe_held(caught_at, scene_at, now, WARD_CATCH_MS if _ward_scene_on(now) else CATCH_KEEP_MS)
	if not playing:
		if wipe_on:
			wipe_on = false
			hud.letterbox = false
			if wipe_scene != null and is_instance_valid(wipe_scene):
				wipe_scene.end()
		var after := host_now - float((w as Dictionary)["at"]) if here else -1.0
		if here and after >= WipeScene.LEN and after < WipeScene.LEN + WIPE_HOLD and bool(s.get("goingUp", false)):
			hud.fade = 1.0
		return
	if wipe_scene == null or not is_instance_valid(wipe_scene):
		wipe_scene = WipeScene.new()
		wipe_scene.name = "WipeScene"
		world.add_child(wipe_scene)
	if not wipe_on or float((w as Dictionary)["at"]) != _wipe_at:
		_wipe_at = float((w as Dictionary)["at"])
		wipe_scene.begin(w, link.plan, level, lift, str(snap.get("seed", seed)), link.crew_faces(), _ward_floor != null)
		wipe_on = true
	var f := wipe_scene.show_at(host_now, cam, lift, sfx)
	hud.letterbox = true
	hud.fade = float(f["fade"])
	hud.out_on = false
	hud.prompt = ""
	hud.watch_note = ""
	hud.center_note = ""
	hud.stand_line = ""
	hud.down_head = ""
	hud.tags = []
	hud.eyes = {}
	inv_view.hidden_now = true
	# The floor's own resident is wherever the rules left it: only the scene's figure is drawn.
	orderly.visible = false
	if orderly2 != null:
		orderly2.visible = false

## Tests: the standee the prison shows now ({} for none or off the prison).
func _standee_shown() -> Dictionary:
	if level == null or not level.has_meta(&"prison"):
		return {}
	var st: Node3D = (level.get_meta(&"prison") as PrisonView).standee
	if st == null or not is_instance_valid(st):
		return {}
	return {"name": st.get("player_name"), "face": st.get("face_code"), "hash": st.call(&"face_hash"), "at": [st.global_position.x, st.global_position.z]}

## WN1: the Hanging Ward as a normal level. While the newest snapshot carries a Ward block the host marks `native`
## (net/host_rules.gd ward_place) and its lift has not gone, this scene hosts the Ward's world (client/ward/floor.gd)
## in place of the floor plan's level and lift, walks this player through the Ward's walk model, and puts the Ward's
## lines on the HUD. Everything else of this scene goes on as on any floor. With no such block: nothing at all.
## RR1: the tug of a walkway under the player as he takes weight on it: how long and how far the view dips (metres).
const WARD_TUG_SECONDS := 0.35
const WARD_TUG_DIP := 0.05

## WC2: the arm the last one standing is drawn along when the host sends none any more: from him to them, ARM_MOST at most.
const ARM_MOST := 6.0
static func ward_arm(rigger: Variant, eye: Vector3) -> Array:
	var hand := eye - Vector3.UP * 0.4
	var at: Variant = (rigger as Dictionary).get("at") if rigger is Dictionary else null
	if not at is Array or (at as Array).size() < 3:
		return []
	var from := hand + (Vector3(float(at[0]), float(at[1]), float(at[2])) - hand).limit_length(ARM_MOST)
	return [[from.x, from.y, from.z], [hand.x, hand.y, hand.z]]

## WC2: whether the Ward stays drawn now though its lift has gone (ward_scene_held). Whoever rode is not kept a moment.
func _ward_held_on(latest: Variant) -> bool:
	if ward_native_on(latest) or _ward_floor == null or not is_instance_valid(_ward_floor) or _ward_last.is_empty():
		_ward_gone_at = -1
		return false
	if _ward_gone_at < 0:
		if not latest is Dictionary or int(latest.get("depth", 0)) <= 0 or bool((snap.get("me", {}) as Dictionary).get("aboard", false)):
			return false
		_ward_gone_at = _ticks()
	return ward_scene_held(_ward_catch, caught_at, _ward_gone_at, _ticks())

func _ward_frame(_dt: float) -> void:
	var c: Variant = link.client() if link != null else null
	var latest: Variant = c.latest if c != null else null
	var ward: Variant = latest.get("ward") if latest is Dictionary else null
	# WC2: whoever was the last one standing is shown the hand and the pull too: the Ward stays until they are over.
	var held_on := _ward_held_on(latest)
	var on: bool = (ward_native_on(latest) or held_on) and level != null
	if ward_native_on(latest):
		_ward_last = ward
	elif held_on:
		# The host's own row of the catch is gone with the lift: the last picture of the Ward stands, and the row is made here.
		ward = _ward_last.duplicate()
		var kept: Dictionary = (ward.get("extras", {}) as Dictionary).duplicate()
		if _ward_catch:
			kept["web"] = {link.my_id(): {"point": 0, "caughtAt": _ward_catch_t, "hangAt": _ward_catch_t + WARD_CATCH_MS / 1000.0}}
			if not ward.get("armPoints") is Array or (ward["armPoints"] as Array).size() < 2:
				ward["armPoints"] = ward_arm(ward.get("rigger"), _ward_eye.origin)
		ward["extras"] = kept
	if not on:
		if _ward_floor != null:
			_leave_ward_floor()
		# SPD3: the floor plan under a Ward is not drawn; should it ever have to be seen, it is drawn now.
		if level != null and level.bare and not LoadCover.allowed(str(snap.get("phase", "")), true):
			_build_floor(link.plan_dict)
		return
	# WG1: the block's layout options (net/host_rules.gd ward_layout) are part of which Ward this is.
	var layout_wire: Array = ward.get("layout", []) if ward.get("layout") is Array else []
	if _ward_floor == null or not is_instance_valid(_ward_floor) or _ward_floor.seed_value != int(ward["seed"]) or _ward_floor.layout_wire != layout_wire:
		_enter_ward_floor(int(ward["seed"]), c, layout_wire)
	# The room's own clock (a room on this machine runs on its own virtual time), as play_link.gd reads host time.
	var host_now: float = c.clock.host_time(link.rc._now)
	var me: Dictionary = snap.get("me", {})
	var feet := Vector3(float(me.get("x", 0.0)), float(me.get("y", 0.0)), float(me.get("z", 0.0)))
	# WC1: the run's own lift beside the Ward's block (its lift is every floor's when called from the station).
	ward = (ward as Dictionary).duplicate()
	ward["lift"] = {"phase": str(latest.get("phase", "")), "floorsAway": latest.get("floorsAway"), "bellLeft": float(latest.get("bellLeft", 0.0))}
	# RR1: the crawling Rigger drawn where every other resident is drawn from (net/client.gd rigger_drawn).
	if (ward as Dictionary).has("rigger") and c.has_method("rigger_drawn"):
		var drawn: Dictionary = c.rigger_drawn()
		if not drawn.is_empty():
			ward["rigger"] = drawn
	_ward_floor.can_call = bool((snap.get("me", {}) as Dictionary).get("canCall", false))
	_ward_floor.f_taken = dangers_view != null and is_instance_valid(dangers_view) and dangers_view.press >= 0 and hud.prompt == dangers_view.press_prompt
	var near_hide := int(snap.get("nearHide", -1)) if snap.get("wardHide") is Dictionary else -1
	_ward_floor.near_hide = [near_hide / 64, near_hide % 64] if near_hide >= 0 else [-1, -1]
	_ward_floor.in_hide = _in_ward_hide()
	_ward_floor.line_dead = JobView.missing_in(latest.get("dangers"))   # WA1: which house the button is in is said once its line is connected
	_ward_floor.update(ward, host_now, link.my_id(), feet, latest["players"], c.events, link.names(), _ward_eye if held_on else cam.global_transform, self)
	if not held_on and (not _ward_catch or caught_at < 0):
		_ward_eye = cam.global_transform
	# POL-C: placed in the Ward's lift (the arrival), face out of its doors as on every other floor (client/play_link.gd
	# faces the floor plan's car, which is not drawn here).
	var placed_at: Variant = snap.get("placed")
	if placed_at is Dictionary:
		var out_yaw: Variant = ward_arrival_yaw(_ward_floor.model, Vector3(float(placed_at["x"]), float(placed_at["y"]), float(placed_at["z"])))
		if out_yaw != null:
			yaw = float(out_yaw)
			pitch = 0.0
	link.call_spot = _ward_floor.call_spot()
	# The floor plan's own resident, lift and lines are not on this floor.
	level.visible = false
	lift.visible = false
	orderly.call(&"show_pose", null, false)
	hud.eyes = {}
	hud.tenant_line = _ward_floor.clock_line
	hud.tenant_warn = _ward_floor.clock_warn
	hud.tenant_beat = true   # HUD1: the Ward's own lift clock keeps its place
	# WN2: with no Ward line of its own, a tape or an item in reach keeps the main game's prompt (F takes it).
	var own_prompt := hud.prompt
	# WC2: held on after the lift has gone there is nobody left to cut them down, and nothing to press.
	if held_on:
		own_prompt = ""
		_ward_floor.prompt_line = ""
	hud.prompt = _ward_floor.prompt_line
	if hud.prompt == "" and own_prompt != "" and (own_prompt == inv_view.prompt or own_prompt == "F  PICK UP" or own_prompt == QuotaView.CALL_PROMPT \
			or (dangers_view != null and is_instance_valid(dangers_view) and dangers_view.press >= 0 and own_prompt == dangers_view.press_prompt)):   # PZ4
		hud.prompt = own_prompt
	if _ward_floor.cut_fill >= 0.0:
		hud.prompt_fill = _ward_floor.cut_fill
	_ward_floor.apply_environment(env)
	# RR1: the walkway under the player takes his weight: one brief tug of the view (client/ward/view.gd tug_at, host
	# time), as the design asks ("Try one brief tug when he takes weight on a support shared with the player").
	if _ward_floor.view != null:
		var tug: float = host_now - float(_ward_floor.view.tug_at)
		if tug >= 0.0 and tug < WARD_TUG_SECONDS:
			cam.position.y -= WARD_TUG_DIP * sin(PI * tug / WARD_TUG_SECONDS)
	var watch: Variant = _ward_floor.watch_transform()
	if crew_watch.watching:
		# DV1: caught on the Ward, the crewmate's-eyes view (client/crew_watch.gd), its caption, its keys.
		hud.prompt = crew_watch.caption
	elif watch is Transform3D:
		cam.global_transform = watch
	# MOVE2: struggling in the web after a fall, alone: the key, the verb and the seconds left, and the bar.
	var fight: Variant = _ward_floor.struggle_of(link.my_id(), host_now)
	_struggling = fight is Dictionary
	if _struggling:
		hud.prompt = struggle_line(key_label(KEY_E), float(fight.left))
		hud.prompt_fill = float(fight.fill)
	# A step the host refused, or a door or deck that changed under the player: back to where the host has them
	# (WN3, client/ward/floor.gd reconcile: by the input the host last answered for).
	for row: Dictionary in latest["players"]:
		if str(row["id"]) == link.my_id() and link.body != null:
			link.body = _ward_floor.reconcile(link.body, row["body"], c._seq, c._host_tank_seq, link.frame != null and link.frame.placed != null)
			break

## UX1: this frame's one-time key prompt ("" for none). The practice floor: the lamp, the instrument, a flare, one at
## a time, outside the car. A run's first floor: the instrument, once out of the car until it is raised out of it.
func _first_step_line(s: Dictionary, me: Dictionary) -> String:
	var aboard := bool(me.get("aboard", false))
	if link.plan.place == &"orientation":
		var flare_slot := -1
		if s.get("flares") != null:
			for slot in inv_view.slots.size():
				if str(inv_view.slots[slot][0]) == "flare" and int(inv_view.slots[slot][1]) > 0:
					flare_slot = slot
					break
		# SM2: while the instrument is up and nothing is recorded yet, how it works (first_steps.gd RECORD).
		var inst: Variant = s.get("inst")
		var c0 := link.client()
		var q: Variant = c0.quota() if c0 != null else null
		var recorded := int((q as Dictionary).get("earned", 0)) if q is Dictionary else -1
		return first_steps.practice_line(not aboard, not lamp_view.own.is_empty(), flare_slot, flare_slot >= 0 and inv_view.sel == flare_slot,
			inst is Dictionary and bool((inst as Dictionary).get("raised", false)), recorded)
	var c := link.client()
	var first := first_steps.is_first_floor(c.day_index if c != null else 0, int(s.get("depth", 0)))
	var phase := str(s.get("phase", ""))
	return first_steps.first_floor_line(first, FirstSteps.out_on_floor(phase, aboard))

## UX1 (finding 11): whether the tape look is on. A shader parameter nothing has set yet reads null (Godot gives the
## shader's own default, strength 1.0, to the picture but not to get_shader_parameter), so null is on.
static func tape_look_on(mat: ShaderMaterial) -> bool:
	var v: Variant = mat.get_shader_parameter("strength") if mat != null else null
	return v == null or float(v) > 0.5

## UX1: the yaw a placement turns this player's own view to, or null. An arrival in the car (client/play_link.gd
## `arrival`) faces the doorway once, unless the player turned the view since the car left; every other placement with
## a yaw (the bunk, a hide, a seat) turns as before.
static func placed_view_yaw(placed: Variant, looked_since_ride: bool) -> Variant:
	if not placed is Dictionary or not (placed as Dictionary).has("yaw"):
		return null
	if bool((placed as Dictionary).get("arrival", false)) and looked_since_ride:
		return null
	return float((placed as Dictionary)["yaw"])

## POL-C: the yaw that faces out of the Ward's lift doors for a player placed at `feet` in its car, else null. The car
## runs back along -z from its doorway (sim/ward/state.gd lift_door, in_lift), so out is +z: yaw PI.
static func ward_arrival_yaw(model: Variant, feet: Vector3) -> Variant:
	if model == null or not model.in_lift(feet):
		return null
	return PI

## IV1: the late floor a snapshot shows ("ward", "reactor", or "" elsewhere and at home): the announcer's lines that
## the Ward's clock or the Reactor's power make wrong.
static func late_floor_of(latest: Variant) -> String:
	if not latest is Dictionary or int(latest.get("depth", 0)) <= 0:
		return ""
	if latest.get("ward") is Dictionary:
		return "ward"
	if latest.get("reactor") is Dictionary:
		return "reactor"
	return ""

## WC1: whether a snapshot's Ward has its lift called from the station (net/host_rules.gd ward_call).
static func ward_called_on(latest: Variant) -> bool:
	if not latest is Dictionary or not latest.get("ward") is Dictionary:
		return false
	var extras: Variant = (latest["ward"] as Dictionary).get("extras")
	return extras is Dictionary and extras.get("called", false) == true

## WC1: the crewmates to draw on the Ward: not those wrapped in the web (the cocoon, or the hand's bundle, is them).
func _ward_unwrapped(rows: Array) -> Array:
	if _ward_floor == null or not is_instance_valid(_ward_floor):
		return rows
	var wrapped: Dictionary = _ward_floor.wrapped_ids()
	if wrapped.is_empty():
		return rows
	return rows.filter(func(o: Dictionary) -> bool: return not wrapped.has(str(o["id"])))

## WN1: whether a snapshot is on a Ward the host plays as a normal level, its lift not yet gone.
static func ward_native_on(latest: Variant) -> bool:
	if not latest is Dictionary or int(latest.get("depth", 0)) <= 0:
		return false
	var ward: Variant = latest.get("ward")
	return ward is Dictionary and ward.get("native", false) == true and str(ward.get("phase", "")) != "departed"

func _enter_ward_floor(seed_value: int, c: Variant, layout_wire: Array = []) -> void:
	var ward_us := Time.get_ticks_usec()
	if _ward_floor != null and is_instance_valid(_ward_floor):
		_ward_floor.queue_free()
	var media := ResourceLoader.exists(WardFloor.View.RIGGER_PATH)
	_ward_wire_seen = layout_wire
	var made: Variant = _ahead.get("ward")
	if is_instance_valid(made) and (_ahead["job"] as BuildAhead).done and made.seed_value == seed_value and made.layout_wire == layout_wire and made.depth == int(snap.get("depth", 0)):
		_ahead.erase("ward")
		_ward_floor = made   # SPD3: made on the ride
		_ward_floor.join_here(c.events.size())
	else:
		_ward_floor = WardFloor.new()
		_ward_floor.name = "WardFloor"
		_ward_floor.depth = int(snap.get("depth", 0))
		_ward_floor.setup(seed_value, media, c.events.size(), layout_wire)
	_drop_ahead()
	if _ward_floor.view != null:
		# IV1: the Ward's lift lines through the announcer's queue, not a speaker of their own.
		_ward_floor.view.say = announcer.ward_line
	if _ward_floor.get_parent() == null:
		world.add_child(_ward_floor)
	link.walker = _ward_floor.walk
	# WH1d: the homes' hides (client/ward/hides_view.gd) read the same walk model.
	link.ward_model = _ward_floor.model
	_floor_media_missing = "" if media else "ward"
	if not media:
		_show_floor_media_line()
	# PERF1: the Ward's wind is made here, behind the shut doors, not on the frame the doors open (it was 1.8 s there).
	var tuning: Variant = c.tuning if c != null else null
	GustsViewScript.prewarm(GustsSim.rise_secs(tuning), GustsSim.sway_secs(tuning))
	_frame_tag("ward:%d" % ((Time.get_ticks_usec() - ward_us) / 1000))
	_load_begin(int(snap.get("depth", 0)), "ward")
	print("FLOOR NATIVE ward seed=%d media=%s" % [seed_value, media])

## SPD2: on the ride down to the Ward its wind is made beside the game (client/dangers/gusts_view.gd prewarm_beside).
func _ward_on_ride() -> void:
	if str(snap.get("phase", "")) != "riding" or bool(snap.get("goingUp", false)) or _ward_floor != null:
		return
	var c := link.client() if link != null else null
	if c == null or not c.latest is Dictionary:
		return
	var next := ride_next(c.latest, int(snap.get("depth", 0)))
	if Places.local_depth(next, c.floor_deck if not c.floor_deck.is_empty() else Session.deck) == LocalRoom.HostRules.WARD_DEPTH:
		GustsViewScript.prewarm_beside(GustsSim.rise_secs(c.tuning), GustsSim.sway_secs(c.tuning))

func _leave_ward_floor() -> void:
	if link != null:
		link.walker = Callable()
		link.ward_model = null
	if is_instance_valid(_ward_floor):
		_ward_floor.queue_free()
	_ward_floor = null
	if link != null:
		link.call_spot = null
	_floor_media_missing = ""
	if level != null and is_instance_valid(level):
		level.visible = true
		env.fog_light_color = level.get_meta(&"fog_color", Color(0.05, 0.06, 0.06))
		env.fog_density = float(level.get_meta(&"fog_density", 0.035))
	if lift != null and is_instance_valid(lift):
		lift.visible = true
	print("FLOOR NATIVE ward left")

## The floor quota (client/quota_view.gd): the call panel shows the host's quota block. TX2: its words are not said again
## on the screen of a player who stands at it; the Hanging Ward's far button has no panel, so there they go under the
## prompt while it is in reach or a refused press flashes.
func _show_quota(s: Dictionary, now: int) -> void:
	var c := link.client()
	var q: Variant = c.quota() if c != null else null
	var depth := int(s.get("depth", 0))
	var practice := link.plan != null and link.plan.place == &"orientation"
	hud.floor_quota_line = QuotaView.practice_hud_text(q, str(s.get("phase", ""))) if practice else QuotaView.floor_hud_text(q, depth, str(s.get("phase", "")))
	hud.floor_quota_met = QuotaView.floor_met(q)
	# UX1: the goal stays up on the practice floor, and on a run's first floor until its first credit lands.
	var first := c != null and first_steps.is_first_floor(c.day_index, depth)
	hud.floor_quota_keep = practice or (first and q is Dictionary and int((q as Dictionary).get("earned", 0)) <= 0)
	job_view.host_now = float(s.get("hostNow", 0.0))   # AX1
	job_view.update((c.latest as Dictionary).get("dangers") if c != null and c.latest is Dictionary else null, "%s/%d" % [c.day_index if c != null else 0, depth], str(s.get("phase", "")),
		QuotaView.floor_met(q) or not (q is Dictionary and int((q as Dictionary).get("needed", 0)) > 0), hud, announcer)
	hud.quota_line = quota_view.update(q, lift, hud.prompt, now, _ward_floor == null, job_view.job)
	hud.quota_tone = quota_view.tone
	# The car waits (FD4): standing open on arrival for whoever is still aboard, the panel says who, and the screen of
	# whoever is not at the panel.
	car_waiting = car_waiting_shown(car_waiting_text(c.latest if c != null else null, link.names(), now), c.latest if c != null else null)
	if car_waiting != "":
		lift.show_quota(car_waiting, "count", true)
		if not CallReach.at_panel(s, link.car, _ward_floor != null):
			hud.quota_line = car_waiting
			hud.quota_tone = "count"
	# DOOR1 (client/all_aboard_view.gd): everyone still in the run aboard the boarding car, the HUD says how soon the
	# doors close, from the host's own time to the bell (TX2: not the panel, which nobody aboard can see). Not on the Ward
	# (its own line counts them).
	var aboard_text := AllAboardView.text(c.latest if c != null else null, _resident_kind == "orientation") if _ward_floor == null else ""
	if aboard_text != "":
		hud.quota_line = aboard_text
		hud.quota_tone = "count"
	# Home for the night (FD3): the shut car's panel says so, with no voice.
	if day_view.closed != "":
		lift.show_quota(day_view.closed, "refused", true)

## The day quota (client/day_view.gd, FD3): the HUD's corner line, the lift's day monitor and its BANK
## paint, all from the host's day block in this frame's snapshot.
func _show_day_lock(s: Dictionary) -> void:
	day_view.update(s)
	var dc := link.client()
	_day_view_tick = int((dc.latest as Dictionary)["tick"]) if dc != null and dc.latest is Dictionary else -1
	hud.day_line = day_view.hud_line
	hud.day_met = day_view.met
	var loss_rows := PackedStringArray()
	hud.loss_rows = loss_rows
	if int(s.get("depth", 0)) > 0 and str(s.get("phase", "")) in ["unloading", "away", "coming", "boarding"]:
		var day: Variant = s.get("day")
		if day is Dictionary and day.has("lossOdds"):
			loss_rows = DayView.loss_rows(day, link.names())
		# TX2: the car's own monitor has them (below); the screen lists them only in the Ward's car, which has none.
		if CallReach.odds_on_hud(s, dc.latest if dc != null else null, _ward_floor != null):
			hud.loss_rows = loss_rows
	if lift != null:
		lift.show_loss_odds(loss_rows)
		# Findables (FD10): riding down, the next floor's sheet is the day view's third row too.
		day_view.rows = _ride_rows(s, day_view.rows)
		lift.show_day(day_view.rows)
		lift.set_bank_locked(day_view.locked)
	_show_pressures()

## DP1 (client/pressure_board.gd): what the floors below demand, on the prison's sheet and on the lift's day monitor.
## Worked out once a snapshot, not once a frame.
var _pressure_tick := -1
func _show_pressures() -> void:
	var c := link.client()
	if c == null or _day_view_tick == _pressure_tick:
		return
	_pressure_tick = _day_view_tick
	if lift != null:
		lift.show_pressures(PressureBoard.ride_lines(c.latest, c.floor_deck, c.tuning))
	if level != null and level.has_meta(&"pressure_board"):
		(level.get_meta(&"pressure_board") as PressureBoard).show_lines(PressureBoard.board_lines(c.latest, c.floor_deck, c.tuning))

## The car waits (FD4; sim/run.gd car_waits): once the arrival doors have stood open CAR_WAIT_SHOW_MS, the
## words for the call panel and the HUD, "CAR WAITING FOR: DAVE" (everyone active still aboard, by name),
## or "" when nobody keeps it. From the host's newest snapshot only.
func car_waiting_text(latest: Variant, names: Dictionary, now: int) -> String:
	if not latest is Dictionary or str((latest as Dictionary).get("phase", "")) != "unloading":
		_unload_since = -1
		return ""
	if _unload_since < 0:
		_unload_since = now
	if now - _unload_since < CAR_WAIT_SHOW_MS:
		return ""
	var who: Array[String] = []
	for p: Dictionary in (latest as Dictionary)["players"]:
		if bool(p["aboard"]) and bool(p["active"]) and str(p["status"]) == "ok":
			who.append(str(names.get(str(p["id"]), str(p["id"]))).to_upper())
	if who.is_empty():
		return ""
	return "CAR WAITING FOR: " + ", ".join(who)

## HUD1: the car's waiting words are for a crew: shown only when the run has someone else in it (someone waits on
## you, or you on them). Alone, nobody is waiting: "" (the voice's nag still comes, without the names).
static func car_waiting_shown(text: String, latest: Variant) -> String:
	if text == "" or not latest is Dictionary:
		return ""
	var crew := 0
	for p: Dictionary in (latest as Dictionary).get("players", []):
		if bool(p.get("active", false)):
			crew += 1
	return text if crew > 1 else ""

## HUD1: Tab (DISPLAY) held shows every count; the inventory and (PL1) the noise meter follow it, the meter even in
## silence.
func _sync_display() -> void:
	hud.display = _display_held()
	if inv_view != null:
		inv_view.display = hud.display
	if mic_hud != null:
		mic_hud.force_show = hud.display

## HUD1: Tab (DISPLAY) held, in a run, with no panel or card taking the keys; or a scripted run's "display 1".
func _display_held() -> bool:
	if t_display:
		return true
	if mode != "game" or automated or kiosk.is_open() or settings_panel.is_open() or bright_card.is_open():
		return false
	return Input.is_physical_key_pressed(KEY_TAB)

## The car waits (FD4): this player was left out by the car today (status "leftBehind" in a run with days):
## out of the run until the crew gets home.
func _left_out(s: Dictionary) -> bool:
	return s.get("day") != null and str((s["me"] as Dictionary)["status"]) == "leftBehind"

# --- findables on screen (FD10: client/search_view.gd, client/note_reader.gd) ----------------------------

## The search's words this frame: whether F means a search (no other prompt or hide has it), the reader closed
## by moving.
func _update_search(s: Dictionary, me: Dictionary, home: bool, station: String, off: bool) -> void:
	var moving := false
	if not t_move.is_empty():
		moving = absf(float(t_move[0])) > SearchView.MOVE_LETS_GO or absf(float(t_move[1])) > SearchView.MOVE_LETS_GO
	elif mode == "game":
		moving = Input.get_vector("left", "right", "back", "forward").length() > SearchView.MOVE_LETS_GO
	if (moving and note_reader.open_id != "") or (off and note_reader.wall_text != ""):
		note_reader.close()
	var f_held: bool = (str(t_search) == "careful" or str(t_search) == "fast") if t_search != null \
		else (mode == "game" and not kiosk.is_open() and not note_reader.is_open() and Input.is_action_pressed("use"))
	var sprint: bool = str(t_search) == "fast" if t_search != null else (mode == "game" and Input.is_action_pressed("sprint"))
	var bed: Variant = s.get("bed")
	var blocked := off or down_view.prompt != "" or (home and bed is Dictionary and (bool((bed as Dictionary)["inBed"]) or bool((bed as Dictionary)["atBunk"]))) \
		or station != "" or bool(me.get("canCall", false)) or bool(me.get("nearHold", false)) or _tape_in_reach(me) or int(s.get("nearHide", -1)) >= 0 \
		or inv_view.f_op == "take" or not annex_note_focus.is_empty() \
		or (dangers_view != null and dangers_view.press >= 0) \
		or (level != null and level.has_meta(&"station") and str(level.get_meta(&"station").get(&"prompt")) != "")
	search_view.update(s, link.my_id(), yaw, f_held, sprint, moving, blocked)

## This frame's search events: your result line and note (into the reader), the noise of a rushed search.
func _show_finds_events(s: Dictionary, now: int) -> void:
	search_view.use_plan(link.plan, link.plan != null and link.plan.place == Places.ARBORETUM and s.get("find") is Dictionary)
	var nid := search_view.on_events(s.get("events", []), link.my_id(), sfx, now)
	if nid != "":
		note_reader.open(nid)

## What is open, the lobby's sheet, the reader's HUD bits, and the sheet on the lift monitor riding down.
func _show_finds(s: Dictionary, now: int) -> void:
	var block: Variant = s.get("find")
	_finds_seen = _finds_seen or block is Dictionary
	search_view.show_opened(spots_root, block, level)
	search_view.show_sheet(lift, block, link.plan.seed if link.plan != null else "", Vector3(-Lift.CALL_BUTTON.x, 1.42, Lift.LAND + 0.03))
	note_reader.menu_on = hud.menu_on
	note_reader.menu_top = hud.menu_page == "top"
	note_reader.black = hud.black
	note_reader.prompt_on = hud.prompt != "" and hud.prompt == search_view.prompt
	note_reader.prompt2 = search_view.prompt2
	note_reader.result = search_view.result_now(now)
	note_reader.juice = search_view.juice

## The day monitor's rows, with the next floor's sheet in the third row while riding down (findables-and-day.md:
## "the same on the monitor's fourth row during the ride down"; the stakes row it takes is for boarding only).
func _ride_rows(s: Dictionary, rows: PackedStringArray) -> PackedStringArray:
	if not _finds_seen or rows.size() < 2 or str(s.get("phase", "")) != "riding" or bool(s.get("goingUp", false)):
		return rows
	var c := link.client()
	if c == null or c.seed == null or not c.latest is Dictionary:
		return rows
	# OC1 (Protocol "next"): the host's floor the ride stops at where it is not the next one (one Clinic per descent).
	var next := ride_next(c.latest as Dictionary, int(s["depth"]))
	var plan := Session.plan_for(str(c.seed), next, c.floor_deck, c.garden_dense)
	if not FindablesRules.place_on(plan.place):
		return rows
	var crew := 0
	for p: Dictionary in (c.latest as Dictionary)["players"]:
		if str(p["status"]) != "leftBehind":
			crew += 1
	# PY1: the host's rule for the quota the fill is made from (Protocol "economy"; sim/run.gd find_base).
	var economy := int((c.latest as Dictionary).get("economy", 0))
	return PackedStringArray([rows[0], rows[1], SearchView.sheet_for(plan, plan.seed, Run.floor_quota(next, maxi(1, crew), c.tuning, 1.0, economy > 0, false, economy == 2))])

## Down first, then out (client/down_view.gd, already updated this frame): your timer and its lines (once
## the catch's noise has passed), the out screen, the red spots for everyone. Caught and down, the camera
## turns to the resident bent over you for the first moments (B6: it turns you round to face it).
## DG0: the dangers' base on screen, every frame: made under the level the first time a "dangers" block comes on it
## (freed with the level), told the block, the host time and the local feet.
func _dangers_frame(s: Dictionary, me: Dictionary, dt: float) -> void:
	var c := link.client()
	var dg: Variant = (c.latest as Dictionary).get("dangers") if c != null and c.latest is Dictionary else null
	# DG0R4: on the Hanging Ward the views go under the Ward's own world (the floor plan's level is hidden there), made
	# once it exists, with its model in ctx.ward and its node in ctx.ward_node.
	var on_ward := c != null and ward_native_on(c.latest)
	var ward_ok := _ward_floor != null and is_instance_valid(_ward_floor)
	var host: Node3D = (_ward_floor if ward_ok else null) if on_ward else level
	if dangers_view != null and (not is_instance_valid(dangers_view) or dangers_view.get_parent() != host):
		if is_instance_valid(dangers_view):
			dangers_view.queue_free()
		dangers_view = null
	if dangers_view == null:
		if not dg is Dictionary or host == null:
			return
		dangers_view = DangersView.new()
		host.add_child(dangers_view)
		# PZ4: the Ward has no floor plan of its own; the hidden one's walls muffled its sounds.
		dangers_view.setup({"plan": null if on_ward else link.plan, "place": "ward" if on_ward else str(link.plan_dict.get("place", "")), "depth": int(s.get("depth", 0)),
			"level": level, "floor_seed": str(link.plan_dict.get("seed", "")), "ward": _ward_floor.model if on_ward else null,
			"ward_node": _ward_floor if on_ward else null})
	dangers_view.me = link.my_id()
	dangers_view.figures = others.figures   # AX1: who carries the form
	dangers_view.doors_shut = LoadCover.allowed(str(s.get("phase", "")), true)   # SPD3
	dangers_view.blink_dark = bool(s.get("dark", false))
	dangers_view.soft = caught_pref.soft
	var feet: Variant = Vector3(float(me["x"]), float(me.get("y", 0.0)), float(me["z"])) if me.has("x") else null
	# PZ1: the two-view lock: where this player looks (nothing while down, aboard, in a hide, searching or with a card or
	# a page up), and the lamps and flares its paint answers to.
	var my_hide: Variant = s.get("mySeek")
	var can_work := mode == "game" and str(me.get("status", "")) == "ok" and not bool(me.get("aboard", false)) and search_view.mine < 0 \
		and not (my_hide is Dictionary and str((my_hide as Dictionary)["phase"]) != "out") \
		and not (hud.menu_on or wheel_open or note_reader.is_open() or kiosk.is_open() or settings_panel.is_open())
	dangers_view.look = {"at": PlayLink.camera_point(me), "yaw": yaw, "pitch": pitch, "level": int(me["level"])} if can_work else {}
	dangers_view.lamps = lamp_view.beams
	dangers_view.f_told = true
	dangers_view.to_host = 2.0 * Session.TICK + (c.clock.rtt_best() * 0.5 if c != null else 0.0)   # this screen's next word to it, and its next tick
	dangers_view.holding = t_use if t_use != null else (mode == "game" and Input.is_action_pressed("use"))
	dangers_view.flares = flare_view.lights
	dangers_view.resident = (s.get("orderly", {}) as Dictionary).get("pose") if s.get("orderly") is Dictionary else null   # PZ5
	dangers_view.counting = hide_view != null and hide_view.count_phase in ["hide", "seek"]   # PZ5
	dangers_view.searching = hide_view != null and hide_view.count_phase == "seek"   # PO2
	dangers_view.hidden = my_hide is Dictionary and str((my_hide as Dictionary)["phase"]) == "inside"
	dangers_view.at_hide = int(s.get("nearHide", -1)) >= 0   # MP1c: in a count F there hides
	dangers_view.room_here = link.hide_has_room(int(s.get("nearHide", -1)))   # MP1d
	dangers_view.fronts = link.hide_fronts()
	dangers_view.tuning = c.tuning if c != null else null
	dangers_view.update(dg, float(s.get("hostNow", 0.0)), feet, dt)

## DG0: the down screen's words for a danger's pinned player (sim/dangers.gd pins): the helper's prompt says cut down
## or pull up, and the pinned player's second line is the kind's hint (a prompt with a negative reach) or nothing.
## DG0R4: a cut down or pull up is free on floors with counted heals, so no heal count and no "NO HEALS LEFT" for it
## (client/dangers/dangers_view.gd down_words).
func _danger_down_words(s: Dictionary, holding: bool) -> void:
	DangersView.down_words(down_view, dangers_view.block, link.my_id(), s, holding)

## TEXT2 (rule B): the voice's caption is not drawn while the card or the down ring already says the same (the voice
## still plays): the deal's lines while the card is up, the downed player's hint while the ring shows.
const DOWN_CAPTIONS: Array[String] = ["You are down. A friend must hold F beside you.", "Down already? Shout for someone who likes you. They hold F."]

func _strip_said_captions() -> void:
	if deal_view != null and deal_view.card_up():
		hud.subtitle = Hud.strip_caption(hud.subtitle, deal_view.card_said)
	if down_view.seconds >= 0.0:
		hud.subtitle = Hud.strip_caption(hud.subtitle, DOWN_CAPTIONS)

func _show_down(s: Dictionary, now: int, dt: float, noise: bool) -> void:
	_strip_said_captions()
	var shown := not noise and hud.end_lines.is_empty()
	hud.down_head = down_view.head if shown else ""
	if _down_note != "" and hud.down_head != "":
		if down_view.line != DownView.NOBODY:   # EV1: not how often a friend can still help where none is left to
			hud.note = _down_note
			_note_until = now + 7000
		_down_note = ""
	hud.down_left = down_view.left
	hud.down_line = down_view.line
	hud.down_line2 = down_view.line2
	hud.down_heal = down_view.heal
	hud.out_on = down_view.out and hud.end_lines.is_empty()
	hud.out_lines = down_view.out_lines
	if _left_out(s) and hud.end_lines.is_empty():
		# The car waits (FD4): left out, the screen goes dark until the crew gets home.
		hud.out_on = true
		hud.out_lines = LEFT_OUT_LINES
	# DV1: watching a crewmate, the picture is theirs: the out screen's words in one line, the caption under it.
	hud.watch_note = ""
	if crew_watch.watching and hud.end_lines.is_empty():
		hud.out_on = false
		hud.prompt = crew_watch.caption
		hud.prompt_fill = -1.0
		hud.watch_note = crew_watch.note
		# AV7A: FOUND is said with the smile; it goes when the watched view has the picture (the rules' row stays "found").
		if hud.big_note == HideView.FOUND and not _picture_held(now):
			hud.big_note = ""
		hud.tags = []
	var block: Variant = s.get("downs")
	down_view.show_spots(spots_root, (block as Dictionary)["spots"] if block is Dictionary else [])
	if down_view.dragged:
		_turn_until = -1
		if down_view.drag_yaw != null:
			var rear := float(down_view.drag_yaw)
			var k := 1.0 - exp(-dt * TURN_RATE)
			yaw = lerp_angle(yaw, rear, k)
			pitch = lerpf(pitch, 0.0, k)
			cam.rotation = Vector3(pitch, yaw, 0.0)
			if absf(angle_difference(yaw, rear)) < 0.02 and absf(pitch) < 0.02:
				down_view.drag_yaw = null
	elif _clear_yaw != null:
		if str((s["me"] as Dictionary)["status"]) != "down" or not _clear_last.is_equal_approx(Vector2(yaw, pitch)):
			_clear_yaw = null
		else:
			var k := 1.0 - exp(-dt * TURN_RATE)
			yaw = lerp_angle(yaw, float(_clear_yaw), k)
			pitch = lerpf(pitch, DownView.CLEAR_PITCH, k)
			cam.rotation = Vector3(pitch, yaw, 0.0)
			_clear_last = Vector2(yaw, pitch)
			if absf(angle_difference(yaw, float(_clear_yaw))) < 0.02:
				_clear_yaw = null
	elif now < _turn_until and str((s["me"] as Dictionary)["status"]) == "down":
		var op: Variant = _second_pose() if _turn_to2 else (s["orderly"] as Dictionary).get("pose")
		if op is Dictionary:
			var lv := Vector3(float(op["x"]), float(op["y"]) + 1.2, float(op["z"]))
			var want_yaw := atan2(-(lv.x - cam.position.x), -(lv.z - cam.position.z))
			var want_pitch := clampf(atan2(lv.y - cam.position.y, Vector2(lv.x - cam.position.x, lv.z - cam.position.z).length()), -MAX_PITCH, MAX_PITCH)
			var k := 1.0 - exp(-dt * TURN_RATE)
			yaw = yaw + wrapf(want_yaw - yaw, -PI, PI) * k
			pitch = lerpf(pitch, want_pitch, k)
			cam.rotation = Vector3(pitch, yaw, 0)

## BC1: my health on a floor with a required job, shown only while it is below full, and the jolt of a blow or a start: the
## picture tears for a moment; the camera is never turned.
func _show_job(s: Dictionary, now: int) -> void:
	var h := JobView.health_shown(job_view.job, s.get("mySeek"), str((s["me"] as Dictionary)["status"]))
	if h >= 0.0:
		hud.health = h
		hud.health_rates = ""
	if now < _jolt_until and not _noise_on():
		tape_mat.set_shader_parameter("glitch", _jolt * clampf(float(_jolt_until - now) / 350.0, 0.0, 1.0) * (0.4 if caught_pref.soft else 1.0))

## The Playroom's count and hiding (client/hide_view.gd): the count dark, the bell, the tune, the
## captions, the hide prompts, the health bar; found, the camera turns to the Minder as it comes.
func _show_count(s: Dictionary, dt: float) -> void:
	hud.count_by = ""
	hud.seek_note = ""
	hud.health = -1.0
	var r := hide_view.update(s, dt, _now(), link.names(), link.my_id(), sfx, announcer, hud, level, s.get("others", []))
	# The party table (T15h): the lift's panel says who is still seated and that it leaves without them.
	if lift != null:
		lift.show_party(hide_view.party_line)
	# The count as this screen has it, for the hints' gate (client/hints.gd number_in).
	var cev: Dictionary = s.get("countEvent", {})
	announcer.count_ctx = {} if cev.is_empty() else {"phase": hide_view.count_phase, "left": hide_view.count_left,
		"len": int(roundf(float(cev.get("len", 0.0)))), "last": bool(cev.get("last", false))}
	if not bool(r.get("on", false)):
		return
	var dk := float(r["dark"])
	if dk > 0.0:
		tape_mat.set_shader_parameter("darkness", maxf(dk, 1.0 if bool(s["dark"]) else 0.0))
		env.background_color = Color(0.02, 0.025, 0.025) * (1.0 - dk)
	var nz := float(r["noise"])
	if nz > 0.0 and not _noise_on():
		tape_mat.set_shader_parameter("glitch", clampf(nz, 0.0, 1.0))
		tape_mat.set_shader_parameter("snow", clampf(float(r["catch"]) * 0.6, 0.0, 0.6))
	var look: Variant = r.get("look")
	if look is Vector3:
		var lv: Vector3 = look
		var want_yaw := atan2(-(lv.x - cam.position.x), -(lv.z - cam.position.z))
		var want_pitch := clampf(atan2(lv.y - cam.position.y, Vector2(lv.x - cam.position.x, lv.z - cam.position.z).length()), -MAX_PITCH, MAX_PITCH)
		var k := 1.0 - exp(-dt * 6.0)
		yaw = yaw + wrapf(want_yaw - yaw, -PI, PI) * k
		pitch = lerpf(pitch, want_pitch, k)
		cam.rotation = Vector3(pitch, yaw, 0)

## Tests: on every frame, the camera as drawn against the client's own camera for that frame (the eye
## sight was judged from) and, on frames an input went, the eye in the input as sent; counted by state
## (stand, creep, down), with the lowest and highest eye drawn in each.
func _eye_check(me: Dictionary) -> void:
	var c := link.client()
	if c == null or c.last_camera == null:
		return
	var lc := c.last_camera
	var want := Vector3(lc.body.x, lc.body.y + lc.eye, lc.body.z)
	var drawn := cam.position.y - float(me["y"])
	var st := "down" if EyeHeight.target(str(me["status"]), "walk") == EyeHeight.DOWN else ("creep" if str(me["gait"]) == "creep" else "stand")
	var e: Dictionary = eye_stats[st]
	e["frames"] = int(e["frames"]) + 1
	e["min"] = minf(float(e["min"]), drawn)
	e["max"] = maxf(float(e["max"]), drawn)
	var diff := cam.position.distance_to(want)
	eye_stats["maxDiff"] = maxf(float(eye_stats["maxDiff"]), diff)
	if diff > 0.001:
		eye_stats["mismatch"] = int(eye_stats["mismatch"]) + 1
	if c.last_input_frame == c.stats.frames:
		var m: Variant = Protocol.decode(c.last_input)
		if m is Dictionary:
			var sent := float((m as Dictionary)["eye"])
			eye_stats["sent"] = int(eye_stats["sent"]) + 1
			eye_stats["maxSentDiff"] = maxf(float(eye_stats["maxSentDiff"]), absf(sent - drawn))
			if absf(sent - drawn) > 0.001:
				eye_stats["sentMismatch"] = int(eye_stats["sentMismatch"]) + 1

func _reset_eye_stats() -> void:
	eye_stats = {"mismatch": 0, "maxDiff": 0.0, "sent": 0, "sentMismatch": 0, "maxSentDiff": 0.0}
	for st: String in ["stand", "creep", "down"]:
		eye_stats[st] = {"frames": 0, "min": 99.0, "max": -99.0}

## Name tags over the other players: projected from the head into the window, only within TAG_RANGE,
## never through walls (the rules' line of sight), not in the dark.
## SR1 (client/split_view.gd): this player's own split block, drawn over the crew just placed (a wrong face hides one).
func _show_split(s: Dictionary, dt: float) -> void:
	var lc := link.client()
	var block: Variant = lc.latest.get("split") if lc != null and lc.latest is Dictionary else null
	var me: Dictionary = s["me"]
	var beam: Variant = lamp_view.beams.get(link.my_id())
	var lights: Array = [near_light, beam if is_instance_valid(beam) else null]
	split_view.update(dt, block, float(s.get("hostNow", 0.0)), _resident_kind if not _no_resident else "", link.plan,
		str(snap.get("seed", seed)), link.crew_faces(), s["others"], others, lights, NEAR_LIGHT_COLOR, BEAM_COLOR,
		str(me.get("status", "")) == "ok", cam.global_position)

func _name_tags(s: Dictionary, dark: bool) -> void:
	var tags: Array = []
	var win := get_viewport().get_visible_rect().size
	var vb := link.view_body()
	var open: bool = s["doorsOpen"]
	var sees := func(at: Vector3, level: int) -> bool:
		return link.can_see_point(vb, at, level, open)
	if _ward_floor != null:
		# WN1: on the Ward, past its own walls.
		var from := cam.global_position
		sees = func(at: Vector3, _level: int) -> bool:
			return _ward_floor.sees(from, at)
	for o: Dictionary in s["others"]:
		# SR1: a crewmate wearing the resident's face on this screen has no name tag here.
		if split_view != null and str(o.get("id", "")) == split_view.masked():
			continue
		var tag := name_tag(o, cam, win, dark, sees)
		if not tag.is_empty():
			# TEXT2: the floating tag no longer says NO MIC (VC1's lobby crew list still does).
			tags.append(tag)
	# CAM1: a camera's feed names nobody (North Star F3: "too grainy to read a sign or a face").
	hud.tags = [] if crew_watch.watching and crew_watch.cam >= 0 else tags

## VC4: the noise meter's steps (client/own_noise.gd) from the host's row for this player, on a floor of a run (not
## the prison, not riding): the gait's loudness on the ground under them, Soft Shoes as the rules apply them.
func _feed_own_noise() -> void:
	var plan: Variant = link.plan if link != null else null
	var me: Variant = snap.get("me")
	var on_floor: bool = mode == "game" and plan != null and me is Dictionary and plan.place != Places.PRISON and str(snap.get("phase", "")) != "riding"
	mic_hud.in_run = on_floor
	if not on_floor:
		mic_hud.own.steps = 0
		return
	var surface := Noises.NONE
	if level != null and level.has_meta(&"arboretum"):
		var garden: Object = level.get_meta(&"arboretum")
		surface = maxi(0, Noises.SURFACE_NAMES.find(str(garden.call(&"surface_at", float(me.get("x", 0.0)), float(me.get("z", 0.0))))))
	var shoes: Variant = snap.get("shoes")
	var soft := shoes is Dictionary and (shoes as Dictionary).has(link.my_id())
	var lc := link.client()
	mic_hud.own.feed_me(me as Dictionary, _ticks(), surface, plan.place, soft, lc.tuning if lc != null else null)

## VC1: the host's list of players whose microphone is listening (Protocol "mic"), or null in a run without the voice.
func _mic_list() -> Variant:
	if link == null:
		return null
	var lc := link.client()
	return (lc.latest as Dictionary).get("mic") if lc != null and lc.latest is Dictionary else null

## One name tag (or {}) for another player `o` (an `others` row) seen from `cam` (a camera in a 480x270
## picture shown at window size `win`). `sees.call(point, level)` is the floor's line of sight to the head.
## Shared with the Hanging Ward's scene (client/ward/review.gd), whose walls give its own line of sight.
static func name_tag(o: Dictionary, cam: Camera3D, win: Vector2, dark: bool, sees: Callable) -> Dictionary:
	var k := Vector2(win.x / 480.0, win.y / 270.0)
	var at := cam.global_position
	# Over the head, wherever their eyes are: standing, creeping lower, down near the floor.
	var eye_h := EyeHeight.target(str(o["status"]), str(o["gait"]))
	var head := Vector3(float(o["x"]), float(o["y"]) + eye_h + 0.4, float(o["z"]))
	var d := head.distance_to(at)
	# Full within the nearer 85 % of TAG_RANGE, fading out over the rest (no pop at the edge).
	var near := Vector2(head.x - at.x, head.z - at.z).length()
	var a := clampf((TAG_RANGE - near) / (0.15 * TAG_RANGE), 0.0, 1.0) if TAG_RANGE > 0.0 else 0.0
	var shown := not dark and a > 0.0 and not cam.is_position_behind(head) and d > 0.4 and str(o["status"]) != "out"
	if shown:
		shown = sees.call(Vector3(head.x, float(o["y"]) + eye_h - 0.05, head.z), int(o["level"]))
	var p := cam.unproject_position(head) * k if shown else Vector2.ZERO
	# Whole tags only: one cut by the edge of the picture reads as a glitch.
	var tag_size := 1.5   # half as big again as the HUD's text: it is only ever seen up close
	var hp := maxf(2.0, floorf(win.y / 320.0)) * tag_size   # the tag's pixel (hud.gd _scale, _draw_tags)
	var half := (PixelFont.width(str(o["name"]).to_upper()) * 0.5 + 2.0) * hp
	if shown and (p.x < half or p.y < 11.0 * hp or p.x > win.x - half or p.y > win.y):
		shown = false
	o["tagAlpha"] = a if shown else 0.0
	o["tagPos"] = [p.x, p.y]
	if shown:
		return {"text": str(o["name"]).to_upper(), "pos": p, "alpha": a, "size": tag_size}
	return {}

func _emergency_level(seconds: float) -> float:
	if seconds < EMERGENCY_DELAY:
		return 0.0
	var k := minf(1.0, (seconds - EMERGENCY_DELAY) / EMERGENCY_RISE)
	if k >= 1.0:
		return 1.0
	return k * 0.25 if int(floorf(seconds * 12.0)) % 3 == 0 else k

func _tape_in_reach(me: Dictionary) -> bool:
	for ft: Dictionary in snap.get("floorTapes", []):
		var at: Dictionary = ft["at"]
		if int(at["level"]) == int(me["level"]) and Vector3(float(at["x"]) - float(me["x"]), float(at["y"]) - float(me["y"]), float(at["z"]) - float(me["z"])).length() <= preload("res://sim/instrument.gd").PICKUP_REACH:
			return true
	return false

## The indicator's text for a floor (src/main.ts floorLabel): B1 to B9, then the number alone so two digits fit the
## display's two places; G at ground. Static for tests (RN3: tests/test_station_look.gd).
static func _floor_label(floor_n: int) -> String:
	if floor_n >= 1:
		return "B%d" % floor_n if floor_n < 10 else str(floor_n)
	return "G" if floor_n == 0 else str(-floor_n)

## OC1 (Protocol "next"): the floor the ride down stops at, from the host's newest snapshot: its "next" where it sent
## one (the ride from the Clinic passes the second Clinic), else depth + 1.
static func ride_next(latest: Variant, depth: int) -> int:
	if latest is Dictionary and (latest as Dictionary).get("next") != null:
		return int((latest as Dictionary)["next"])
	return depth + 1

## What the indicator shows `k` (0 to 1) of the way through a ride down from `depth` to `next`: the floor left for the
## first part, then each floor passed for an equal part (one floor: the floor left for the first half, as before).
static func ride_floor(depth: int, next: int, k: float) -> int:
	var floors := maxi(1, next - depth)
	return depth + clampi(int(floorf(clampf(k, 0.0, 1.0) * float(floors + 1))), 0, floors)

## What the indicator shows while the terminal holds the car (K2): the floor left while it is held; once it moves, the
## next floor at once when that is depth + 1 (as before), else (OC1) each floor passed for its part of the time left, `k`
## (0 to 1), then the floor the car stops at.
static func held_ride_floor(depth: int, next: int, halted: bool, k: float) -> int:
	if halted:
		return depth
	if next == depth + 1:
		return next
	return ride_floor(depth, next, k)

# The indicator over the doors (src/main.ts showIndicator).
func _show_indicator(now: int) -> void:
	var depth := int(snap["depth"])
	if _resident_kind == "orientation" and depth == 0:
		var phase := str(snap["phase"])
		lift.show_indicator("T", phase != "away", -1 if phase in ["riding", "coming"] else 0)
		return
	match str(snap["phase"]):
		"arriving", "unloading", "boarding":
			lift.show_indicator(_floor_label(depth), true, 0)
		"coming":
			var c: Variant = snap.get("call")
			var away := 0
			var false_stop := false
			if c is Dictionary:
				away = int((c as Dictionary)["floorsAway"])
				false_stop = bool((c as Dictionary)["falseStop"])
			lift.show_indicator(_floor_label(depth - away), true, 0 if false_stop else -1)
		"away":
			var k := LEAVE_FLOORS if left_at < 0 else mini(LEAVE_FLOORS, (now - left_at) / LEAVE_FLOOR_MS + 1)
			lift.show_indicator(_floor_label(depth - k), k < LEAVE_FLOORS, 1 if k < LEAVE_FLOORS else 0)
		"riding":
			if bool(snap.get("goingUp", false)):
				# Up to the prison: the floors count up to G.
				var k := 0.0 if ride_started < 0 else clampf((now - ride_started) / (Run.RIDE_UP_TIME * 1000.0), 0.0, 1.0)
				lift.show_indicator(_floor_label(maxi(0, depth - int(floorf(k * (depth + 1))))), true, 1)
			elif terminal_view != null and terminal_view.on and terminal_view.contract_offer() != null:
				# K2: held between floors the counter stops on the floor left; once the car moves it shows the next.
				var tb: Dictionary = _terminal_block()
				var lc_t := link.client()
				var to_t := ride_next(lc_t.latest if lc_t != null else null, depth)
				var halted := bool(tb["halted"])
				var left_s := float(snap.get("timer", 0.0))
				if halted:
					_ride_moved_left = -1.0
				elif _ride_moved_left < 0.0:
					_ride_moved_left = left_s
				var k_t := 0.0 if halted else 1.0 - left_s / maxf(0.001, _ride_moved_left)
				lift.show_indicator(_floor_label(held_ride_floor(depth, to_t, halted, k_t)), true, 0 if halted else -1)
			else:
				var lc := link.client()
				var to := ride_next(lc.latest if lc != null else null, depth)
				if to == depth + 1:
					var half := ride_started >= 0 and now - ride_started > RIDE_TIME * 1000.0 / 2.0
					lift.show_indicator(_floor_label(depth + (1 if half else 0)), true, -1)
				else:
					# OC1: the floor passed shows for its part of the ride, then the floor the car stops at.
					var k := 0.0 if ride_started < 0 else (now - ride_started) / (RIDE_TIME * 1000.0)
					lift.show_indicator(_floor_label(ride_floor(depth, to, k)), true, -1)
		_:
			lift.show_indicator("", false, 0)

# Events that change what is seen and heard (src/main.ts present).
func _present(events: Array, now: int) -> void:
	if events.is_empty():
		return
	var client := link.client()
	announcer.tenant_latest = client.latest if client != null else {}
	announcer.job_missing = client != null and client.latest is Dictionary and JobView.missing_in((client.latest as Dictionary).get("dangers"))   # BC1
	announcer.on_events(events, 1, client.quota() if client != null else null)
	var my := link.my_id()
	if dangers_view != null and is_instance_valid(dangers_view):
		dangers_view.on_events(events)
	quota_view.on_events(events, my, sfx, now)
	if mic_hud != null:
		mic_hud.own.on_events(events, my, _ticks(), client.tuning if client != null else null)
	for e: Dictionary in events:
		var ty := str(e["type"])
		event_counts[ty] = int(event_counts.get(ty, 0)) + 1
		event_log.append({"type": ty, "t": e.get("t", 0.0)})
		if event_log.size() > 80:
			event_log.pop_front()
		var mine := str(e.get("playerId", "")) == my
		match ty:
			"dangerHurt", "dangerStartle":
				if mine:
					_jolt = 0.8 if ty == "dangerHurt" else 0.45
					_jolt_until = now + 350
			"doorwayShadow":
				if mine and client != null and level != null and int(e.depth) == client.local_depth and int(e.day) == client.day_index:
					var age := maxf(0.0, float(snap.get("t", e.t)) - float(e.t))
					if age < DoorShadow.DURATION:
						DoorShadow.show_at(level, e, age)
						sfx.play_at("step", Vector3(float(e.x), float(e.y), float(e.z)), -5.0)
			"flareUsed":
				sfx.play_at("pop", Vector3(float(e.x), float(e.y) + 0.6, float(e.z)), 8.0)
			"tenantArrived":
				# The Tenant clock at zero (TT1): a door slams somewhere above, for everyone; the line follows.
				if client != null and TenantClock.arrived_here(e, client.latest):
					sfx.tenant_slam()
			"ward_fell":
				# MOVE1 stage 2: a fall off a Ward edge lands where it lands, louder than a hop's landing, for everyone.
				sfx.step_at(Vector3(float(e.x), float(e.y) + 0.05, float(e.z)), FALL_LAND_DB)
			"landed":
				# MOVE1: another player's hop lands where they are (this player's own played as it landed on this screen).
				if not mine:
					sfx.step_at(Vector3(float(e.x), float(e.y) + 0.05, float(e.z)), HOP_LAND_DB)
			"secondWind":
				if client != null and int(e.depth) == client.local_depth and int(e.day) == client.day_index:
					sfx.play_at("second_wind", Vector3(float(e.x), float(e.y) + 1.45, float(e.z)))
			"doorsClosing":
				# T6C: the bell rings as the doors start to close; the shut that follows makes no second bell or slide.
				sfx.play("bell")
				sfx.play("doors")
				_doors_rang = true
			"doorsOpened", "doorsClosed":
				if not (ty == "doorsClosed" and _doors_rang):
					sfx.play("doors")
			"carLeft":
				if str(e["reason"]) == "ride" or str(e["reason"]) == "up":
					ride_started = now
					_looked_since_ride = false
					_ride_moved_left = -1.0
					sfx.ride(true)
				else:
					left_at = now
			"called":
				sfx.play("chime")
			"coneThrown", "coneLanded":
				if level != null and level.has_meta(&"arboretum"):
					var garden: Node3D = level.get_meta(&"arboretum")
					if ty == "coneThrown":
						garden.call(&"cone_thrown", e)
					else:
						garden.call(&"cone_landed", float(e["x"]), float(e["z"]))
			"twigCrack":
				# The Arboretum: a twig fall cracked under someone (sim/noise.gd); everyone hears where.
				if level != null and level.has_meta(&"arboretum"):
					level.get_meta(&"arboretum").call(&"crack", float(e["x"]), float(e["z"]))
			"indicator":
				sfx.play("ding", -4.0)
			"falseStop":
				sfx.play("chime_far")
			"falseStopDoors":
				sfx.play("doors_far")
			"blinkSoon":
				sfx.play("blackout_warn" if bool(e["blackout"]) else "blink_warn")
			"blinkStart":
				# The blackout: a tube pops; a blink: the relay's thump. The warning's flicker stops with the lights.
				sfx.stop("blink_warn")
				sfx.stop("blackout_warn")
				sfx.play("pop" if bool(e.get("blackout", false)) and sfx.recorded.has("pop") else "blink")
			"blinkEnd":
				sfx.play("blink", -8.0)
			"carArrived":
				prev_bell_left = BOARD_TIME
				_doors_rang = false
			"bell":
				if not _doors_rang:
					sfx.play("bell")
				_doors_rang = false
			"rodeDown":
				sfx.ride(false)
				ride_started = -1
			"rodeUp":
				# Home: the ride is over; whoever was taken or left behind wakes on their bunk.
				sfx.ride(false)
				ride_started = -1
				caught_at = -1
				raise_latch = false
			"newDay":
				# The morning: in the car at floor 1 of the next day.
				ride_started = -1
				caught_at = -1
				left_at = -1
				prev_bell_left = BOARD_TIME
				pitch = 0.0
				raise_latch = false
				_day_note_until = now + 4000
				announcer.start_run(false)
			"banked":
				var summary: Dictionary = e["summary"]
				var shares: Dictionary = summary["shares"]
				if _resident_kind != "orientation":
					lifetime += float(shares.get(my, 0.0))
				# With days there is no end screen: the car rides up to the prison (carLeft "up").
				if snap.get("day") == null:
					ending = {"kind": "banked", "at": now, "summary": summary}
				sfx.ride(true)
			"orientationHonk":
				if orderly is OrientationView:
					(orderly as OrientationView).honk()
			"orientationPaid":
				var credited := int(e.get("shares", {}).get(my, 0))
				hud.note = "+%d CREDITS" % credited
				_note_until = now + 5500
			"wiped":
				if snap.get("day") == null:
					ending = {"kind": "wiped", "at": now, "summary": e["summary"]}
			"leftBehind":
				if mine and snap.get("day") == null:
					ending = {"kind": "leftBehind", "at": now}
			"down":
				# The Playroom: health ran out. Down where you stand (the run's caught rule).
				if mine:
					caught_at = now
					raise_latch = false
					sfx.caught(true, null)
			"found":
				if mine:
					raise_latch = false
					sfx.caught(true, null)
			"downed":
				# Down first, then out: caught by the resident, the camera turns to it as it bends over you.
				if mine:
					raise_latch = false
					if str(e.get("by", "")) == "catch" and str(link.plan_dict.get("place", "")) != "reactor":   # AV7V: _start_caught_scene
						_turn_until = now + TURN_MS
					# The Arboretum (sim/run.gd): how many more times a friend can get you up on this floor.
					if e.has("more"):
						var more := int(e["more"])
						_down_note = "DOWN. %d MORE." % more if more > 0 else "DOWN. NO MORE AFTER THIS."
			"healed":
				if mine:
					_down_note = ""
					_annex_note_at = -1
					_turn_until = -1
					hud.note = "> BACK ON YOUR FEET"
					_note_until = now + 2000
				elif str(e.get("by", "")) == my:
					hud.note = "> YOU GOT %s UP" % str(link.names().get(str(e["playerId"]), "THEM")).to_upper()
					_note_until = now + 2000
			"out":
				if mine:
					_down_note = ""
					_annex_note_at = -1
					_turn_until = -1
					raise_latch = false
			"caught":
				var op: Variant = (snap.get("orderly", {}) as Dictionary).get("pose")
				# A second Orderly's catch (T9b, "n": 2): its roar comes from where it is drawn.
				if int(e.get("n", 1)) == 2:
					op = _second_pose()
				if mine:
					_turn_to2 = int(e.get("n", 1)) == 2
				var staple := bool(e.get("annexStaple", false))
				if caught_roar(e):
					sfx.caught(mine, Vector3(float(op["x"]), float(op["y"]) + 2.0, float(op["z"])) if op is Dictionary else null, staple)
				# CS1: the resident's own caught scene, on this player's screen (or watching them, on the watcher's).
				var scene_kind := caught_scene_kind(e, my, crew_watch.watch_id if crew_watch.watching else "",
					str(link.plan_dict.get("place", "")), client.latest if client != null else null)
				if mine:
					_annex_note_at = now + sfx.STAPLE_AFTER if staple else -1
					caught_at = now
					raise_latch = false
					_catch_scene = false
					_ward_catch_t = float(e.get("t", snap.get("hostNow", 0.0)))
					_ward_catch = caught_roar(e) and _ward_floor != null and is_instance_valid(_ward_floor)   # Its lift may have gone in this very snapshot.
					_catch_downs = snap.get("downs") is Dictionary
				if scene_kind != "":
					_start_caught_scene(scene_kind, now, mine, op)
			"slip":
				if mine:
					inst_view.print_slip(str(e["text"]))
					sfx.play("slip")
			"readingClosed":
				if mine:
					sfx.play("closed")

func _show_end(now: int) -> void:
	if ending.is_empty() or not hud.end_lines.is_empty():
		return
	var kind := str(ending["kind"])
	var wait := 2600 if kind == "banked" else (NOISE_MS + 200 if kind == "wiped" else 1500)
	if now - int(ending["at"]) < wait:
		return
	# LS1: the wipe's scene plays before the end screen.
	if kind == "wiped" and wipe_on:
		return
	sfx.ride(false)
	var again := {"text": "PRESS A KEY FOR A NEW RUN" if link.local else "BACK TO THE ROOM IN A MOMENT"}
	var my := link.my_id()
	if kind == "banked":
		var sm: Dictionary = ending["summary"]
		if _resident_kind == "orientation":
			var next := "PRESS A KEY TO RETURN TO TITLE" if link.local else "BACK TO THE ROOM IN A MOMENT"
			hud.end_lines = [{"text": "PRACTICE COMPLETE", "strong": true}, {"text": ""},
				{"text": "READINGS %d" % int(sm["readings"])},
				{"text": "CREDITS %d" % floori(float(sm["total"])), "strong": true},
				{"text": ""}, {"text": next}]
		else:
			var shares: Dictionary = sm["shares"]
			hud.end_lines = [{"text": "BANKED", "strong": true}, {"text": ""}, {"text": "FLOORS %d" % int(sm["depth"])},
				{"text": "READINGS %d" % int(sm["readings"])}, {"text": "TOTAL " + _n4(float(sm["total"])), "strong": true},
				{"text": "YOUR SHARE " + _n4(float(shares.get(my, 0.0))), "strong": true}, {"text": ""},
				{"text": "LIFETIME " + _n4(lifetime)}, {"text": ""}, again]
	elif kind == "wiped":
		hud.end_lines = [{"text": "NOBODY CAME BACK UP", "strong": true}, {"text": ""}, {"text": "FLOORS %d" % int(snap["depth"])},
			{"text": "NOTHING BANKED"}, {"text": ""}, {"text": "LIFETIME " + _n4(lifetime)}, {"text": ""}, again]
	else:
		hud.end_lines = [{"text": "THE CAR WENT DOWN WITHOUT YOU", "strong": true}, {"text": ""}, again]
	end_shown_at = now
	if not automated:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Whether the prison's lights are out on this screen: the host's lights-out time has come by the host
## clock as estimated here (never by when the news arrived).
## A second Orderly (T9b): its pose as this screen draws it (net/client.gd Frame.orderly2), or null.
func _second_pose() -> Variant:
	var c := link.client() if link != null else null
	return c.last_frame.orderly2 if c != null and c.last_frame != null else null

## A second Orderly (T9b): drawn exactly as the frame says, as the first is, with its own sounds (OrderlyView.voice)
## and, while only it is seen, its eye marks. Nothing on a floor without one.
func _show_second(s: Dictionary, dt: float, first_seen: bool) -> void:
	var c := link.client()
	var f: PlayLink.Client.Frame = c.last_frame if c != null else null
	var pose: Variant = f.orderly2 if f != null and _resident_kind == "orderly" and not _no_resident and not _noise_on() else null
	if pose == null:
		if orderly2 != null:
			orderly2.show_pose(null, false)
			orderly2.voice(dt, {}, cam.global_position)
		return
	if orderly2 == null:
		orderly2 = OrderlyView.new()
		orderly2.name = "Orderly2"
		sub.add_child(orderly2)
		# The owner (19 Nov): the second looks slightly different (OrderlyView.use_second_look).
		orderly2.use_second_look()
		sfx.wheels.pair(orderly2.wheels)
	if _orderly2_plan != link.plan:
		orderly2.reset()
		orderly2.set_floor(link.plan, level.pieces)
		_orderly2_plan = link.plan
		_orderly2_tpl = Places.create_resident(link.plan)
	var pd: Dictionary = (pose as Dictionary).duplicate()
	if f.catch_active2:
		pd["catch_active"] = true
	orderly2.bellydance_on_catch = c.catch_dance_enabled()
	orderly2.set_host(c, "orderly2")
	var lo: Dictionary = c.latest.get("orderly2", {}) if c.latest is Dictionary else {}
	var strain := c.drawn_strain2
	orderly2.set_held_hunt_strain(strain, f.held2, bool(lo.get("frozen", false)), str(lo.get("mode", "")), c.drawn_pull2, c.drawn_at())
	var shove := c.drawn_shove2
	_push_sounds(1, shove, c.drawn_push2, orderly2, f.visible2)
	orderly2.set_shove(shove, str(lo.get("mode", "")), c.drawn_push2)
	orderly2.show_pose(pd, f.visible2)
	# Its trolley from the rules' audibility where it is drawn, only while it moves unseen (as play_link.gd does it).
	var held := f.held2 or f.seeing2
	var moving := float(lo.get("speed", 0.0)) > 0.0
	var squeak := {"gain": 0.0, "muffled": false}
	if not held and moving and _orderly2_tpl != null:
		var drawn := _orderly2_tpl.copy()
		drawn.body = Move.Body.make(float(pd["x"]), float(pd["z"]), int(pd["level"]), float(pd["y"]))
		drawn.moving = true
		var a := AirSound.audibility(link.plan, drawn, link.view_body(), float((s["me"] as Dictionary)["eye"]))
		squeak = {"gain": a.gain, "muffled": a.muffled, "ahead": a.muffled and _ahead2.look(link.plan, drawn, link.view_body(), float((s["me"] as Dictionary)["eye"]))}
	squeak = AirSound.with_stand(squeak, orderly2.wheels, link.plan, pd, {"mode": lo.get("mode", ""), "moving": moving, "seeing": f.seeing2, "taken": f.taken},
		link.view_body(), float((s["me"] as Dictionary)["eye"]))
	orderly2.voice(dt, {"pose": pd, "held": held, "taken": f.taken, "mode": str(lo.get("mode", "")), "speed": float(lo.get("speed", 0.0)),
		"squeak": squeak}, cam.global_position)
	if f.seeing2 and not first_seen:
		hud.eyes = {"on": f.eyes_on2, "need": f.eyes_need2, "lit": f.eyes_lit2, "all": f.eyes_all2}

## RB1: the instruments jump on the trolley as he throws himself forward, the harder the louder. A twitch moves no wheel.
func _push_sounds(which: int, shove: float, push: Vector2, view: OrderlyView, shown: bool) -> void:
	if shove > 0.0 and _pushing[which] == 0.0 and push.x > 0.0 and shown:
		sfx.play_at("instruments", view.trolley_squeak_at(), OrderlyView.push_db(push))
	_pushing[which] = shove

## LISTEN1: the voice hears of both Orderlies' trolleys, and whether either is at somebody. `o`: the first one's block.
func _tell_of_trolleys(o: Dictionary) -> void:
	var c := link.client()
	var modes := [str(o.get("mode", ""))]
	if c != null and c.last_frame != null and c.last_frame.orderly2 != null and c.latest is Dictionary:
		modes.append(str(((c.latest as Dictionary).get("orderly2", {}) as Dictionary).get("mode", "")))
	announcer.trolleys(_trolleys_near(), modes.any(func(m: String) -> bool: return m in ["windUp", "bending"]))

## LISTEN1: the wheels of the Orderlies drawn on this floor.
func _trolleys_near() -> Array:
	if _resident_kind != "orderly" or _no_resident:
		return []
	return [sfx.wheels] + ([orderly2.wheels] if orderly2 != null and _orderly2_plan == link.plan else [])

## The Arboretum, for the checks: the ground under this player as the view has it, and what the view drew.
func _garden_state() -> Variant:
	if level == null or not level.has_meta(&"arboretum"):
		return null
	var view: Object = level.get_meta(&"arboretum")
	var out: Dictionary = view.call(&"check")
	out["ground"] = view.call(&"surface_at", cam.global_position.x, cam.global_position.z)
	return out

func _is_lights_out(s: Dictionary) -> bool:
	var dv: Variant = s.get("day")
	if not dv is Dictionary or int(s["depth"]) != 0 or bool(s.get("goingUp", false)):
		return false
	var lo: Variant = (dv as Dictionary)["lightsOutAt"]
	return lo != null and float(s["hostNow"]) >= float(lo)

## The first settled report that paid this player offers the existing remission notice.
func _remission_for(day: Variant, player_id: String) -> bool:
	if not day is Dictionary:
		return false
	var index := int(day.get("index", -1))
	var result: Variant = day.get("result")
	if index < 1 or not result is Dictionary or bool(result.get("wiped", false)):
		return false
	var shares: Dictionary = result.get("shares", {})
	if int(shares.get(player_id, 0)) < 1:
		return false
	if _remission_index < 0:
		_remission_index = index
	return _remission_index == index

func _update_remission_notice(s: Dictionary) -> void:
	_remission_readable = false
	if not level.has_meta(&"prison"):
		return
	var prison_view: PrisonView = level.get_meta(&"prison")
	var visible_here: bool = bool(s.get("playing", true)) and not _lights_out and _remission_for(s.get("day"), link.my_id())
	prison_view.show_remission_notice(visible_here)
	var me: Dictionary = s["me"]
	_remission_readable = visible_here and str(me.get("status", "")) == "ok" and prison_view.remission_in_reach(cam.global_position, -cam.global_basis.z)

## The day loop on screen (a run with days; prison.md sections 3 and 6): the ride up's headline; at home
## the bed count, the lights-out countdown and lights out, the day board by the lift and the report board
## in the bank room; the morning's note. Every
## number is the host's (the day block), and every time is host time against the host clock.
func _show_day(s: Dictionary, now: int) -> void:
	hud.rec_line = ""
	hud.count_text = ""
	hud.big_note = ""
	hud.fade = 0.0
	var dv: Variant = s.get("day")
	if not dv is Dictionary:
		return
	var day: Dictionary = dv
	var result: Variant = day["result"]
	var going_up := bool(s.get("goingUp", false))
	var pv: Object = level.get_meta(&"prison") if level.has_meta(&"prison") else null
	if pv != null:
		pv.call("set_lights_out", _lights_out)
	if going_up and result is Dictionary:
		hud.center_note = _headline(result as Dictionary, s)
	if now < _day_note_until and int(s["depth"]) >= 1:
		hud.big_note = "DAY %d  OWED %d" % [int(day["day"]), int(day["quota"])]
	if int(s["depth"]) != 0 or going_up:
		return
	var hn := float(s["hostNow"])
	var count := "IN BED %d OF %d" % [(day["inBed"] as Array).size(), int(day["crew"])]
	var lo: Variant = day["lightsOutAt"]
	var left := ""
	if _lights_out:
		hud.big_note = "LIGHTS OUT"
		# A moment of the dark cell block, then black until the morning.
		hud.fade = clampf((hn - float(lo) - 1.5) / (Day.LIGHTS_OUT_SECONDS - 2.0), 0.0, 1.0)
		left = "LIGHTS OUT"
	elif lo != null and day["countFrom"] != null:
		left = "LIGHTS OUT %d" % ceili(maxf(0.0, float(lo) - hn))
	hud.count_text = count + ("  " + left if left != "" and not _lights_out else "")
	_board = PrisonView.report_text(result, link.names())
	if result is Dictionary and int(result.get("day", 0)) == 1 and link.rc.orientation_paid > 0:
		_board.insert(2, "PRACTICE PAID %d TO CREW" % link.rc.orientation_paid)
	# G1: the Recreation Room (the host's rec block): its machines, the allowance on the HUD in the room, the award.
	var rc_client := link.client()
	var rb: Variant = rc_client.rec() if rc_client != null else null
	var me_row: Dictionary = s["me"]
	rec_view.doors_shut = LoadCover.allowed(str(s.get("phase", "")), true)   # SPD3
	rec_view.update(level, pv, rb, me_row, link.my_id(), hn, get_process_delta_time(), link.names(), _rec_savings())
	_rec_f_frame()
	hud.rec_line = RecView.with_no_double(RecView.hud_line(rb, link.my_id(), float(me_row["x"]), float(me_row["z"]), int(me_row["level"])), rec_view.no_double)
	# The award has its own heading: with no report yet it stands alone, never under NO REPORT YET.
	_board = RecView.board_with_award(_board, RecView.award_lines(rb, link.names()), result is Dictionary)
	if pv != null:
		pv.call("show_report", _board)
		var lines := PrisonView.day_text(day, count)
		if left != "":
			lines.append(left)
		pv.call("show_day_board", lines)

## G1: the bay's request for a key (&"use", &"alt", &"hold"), sent as the inventory's op; false when the player is not
## at a bay or the machine asks nothing for it.
func _rec_send(key: StringName) -> bool:
	if rec_view.prompt == "" or hud.prompt != rec_view.prompt:
		return false
	# E before a play steps through the printed stakes (the base's one stake pattern).
	if key == &"alt" and rec_view.step_stake():
		return true
	var rr := rec_view.request(key)
	if rr.is_empty():
		return false
	pending_inv_op = str(rr[0])
	pending_inv_arg = int(rr[1])
	return true

## G2F: the player's savings for the Recreation Room's prompt and refusal (-1 while the shop's block is not here).
func _rec_savings() -> int:
	return shop_view.credits if snap.get("shop") != null else -1

## G1: F at a bay: a hold past RecView.HOLD_SECONDS asks &"hold" once; let go sooner, it asks &"use".
func _rec_f_frame() -> void:
	if _rec_f_at < 0.0:
		return
	var held := Input.is_physical_key_pressed(KEY_F)
	if held and not _rec_f_sent and _ticks() / 1000.0 - _rec_f_at >= RecView.HOLD_SECONDS:
		_rec_f_sent = true
		_rec_send(&"hold")
	elif not held:
		if not _rec_f_sent:
			_rec_send(&"use")
		_rec_f_at = -1.0

## The ride up's headline from the settled day (the host's facts).
func _headline(r: Dictionary, s: Dictionary) -> String:
	var sm: Variant = s.get("summary")
	if bool(r.get("wiped", false)) or (sm is Dictionary and bool((sm as Dictionary).get("wiped", false))):
		return "GOING UP.  NOBODY CAME BACK.  NOTHING BANKED" if not _ward_scene_on(_ticks()) else ""
	# The day lock (FD3): BANK only opens once the day is earned, so the day is made whatever came back.
	if DayView.lock_of(s.get("day")) != null:
		return "GOING UP.  DAY MADE.  BANKED %d" % int(r["banked"])
	var head := "GOING UP.  BANKED %d OF %d" % [int(r["banked"]), int(r["quota"])]
	return head + ("  MADE" if str(r["kind"]) == "made" else "  SHORT %d" % int(r["short_by"]))

## Tests: what a prison board shows now ("day" or "report"), or [] off the prison.
func _prison_lines(which: String) -> Array:
	if level == null or not level.has_meta(&"prison"):
		return []
	var pv: Object = level.get_meta(&"prison")
	return pv.get("day_board_lines" if which == "day" else "report_lines")

## Each bus's level right now (dB, the louder channel; -200 for silence). On the desktop this is
## what reaches the speakers; in the browser's Sample mode the buses are bypassed and read silent.
func _bus_peaks() -> Dictionary:
	var out := {}
	for i in AudioServer.bus_count:
		var db := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
		out[AudioServer.get_bus_name(i)] = maxf(-200.0, db)
	return out

func _n4(v: float) -> String:
	return "%04d" % int(floorf(v))

## PERF1: the engine's own counters now (Godot's Performance monitors): nodes in the tree, objects, orphan nodes,
## what the last frame drew, and memory (bytes; video memory is 0 under the headless dummy renderer).
static func perf_monitors() -> Dictionary:
	return {"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"prims": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"drawn_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"video_mem": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"texture_mem": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"static_mem": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0}

func _reset_stats() -> void:
	_reset_eye_stats()
	_ft_sum = 0.0
	_ft_n = 0
	_ft_max = 0.0
	rules_ms_sum = 0.0
	rules_ms_max = 0.0
	frames = 6
	game_frames = 0
	_stats_t0 = _now()
	if link != null:
		_stats_bytes = [link.rc.bytes_in, link.rc.bytes_out]
		if link.local:
			(link.rc as LocalRoom).host_us = 0

# --- the test hook ------------------------------------------------------------------------------

## LAMP1: one drawn frame of the lamp trace: the frame's time, whether this player's beam is shown, and how far its
## aim (degrees) and its origin (metres) are from the camera's; the beam's pose packed so a tool can count new poses.
func _lamp_trace_row(delta: float) -> Array:
	var beam: Variant = lamp_view.beams.get(link.my_id()) if link != null else null
	if not (beam is SpotLight3D and is_instance_valid(beam) and (beam as Node3D).is_visible_in_tree()):
		return [snappedf(delta * 1000.0, 0.01), 0]
	var bt: Transform3D = (beam as Node3D).global_transform
	var ct := cam.global_transform
	var ang := rad_to_deg((-bt.basis.z).normalized().angle_to((-ct.basis.z).normalized()))
	var pose := "%.4f,%.4f,%.4f,%.4f,%.4f" % [bt.origin.x, bt.origin.y, bt.origin.z, bt.basis.z.x, bt.basis.z.z]
	return [snappedf(delta * 1000.0, 0.01), 1, snappedf(ang, 0.001), snappedf(bt.origin.distance_to(ct.origin), 0.0001), pose.hash()]

## LOAD1: one row of the frame trace: [ms since start, this frame's ms, the last frame's script ms, draw calls,
## objects, tags]. The tags say what the last frame did (a floor built and its ms, a phase begun).
func _frame_trace_row(delta: float) -> void:
	var ph := str(snap.get("phase", "")) if not snap.is_empty() else ""
	if ph != _frame_phase:
		_frame_phase = ph
		_frame_tags.append("ph:" + ph)
	_frame_trace.append([Time.get_ticks_msec() - _frame_trace_t0, snappedf(delta * 1000.0, 0.01),
		snappedf(_frame_script_ms, 0.01),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), ",".join(_frame_tags)])
	_frame_tags = []

func _frame_tag(tag: String) -> void:
	if _frame_trace_on:
		_frame_tags.append(tag)

## LOAD1: while frames are traced, a part of the frame that took over 12 ms since the last mark is tagged.
func _mark(part: String) -> void:
	if not _frame_trace_on:
		return
	var t := Time.get_ticks_usec()
	if t - _mark_us > 12000:
		_frame_tags.append("%s:%d" % [part, (t - _mark_us) / 1000])
	_mark_us = t

func _on_js(args: Array) -> void:
	var res := _command(str(args[0]))
	var window: JavaScriptObject = JavaScriptBridge.get_interface("window")
	window.set("gdResult", res)

## Commands (space separated): state | stats | resetstats | move f r sprint creep | stopmove |
## look yawDeg pitchDeg | face x z [y] | raise 0|1|- | hold 0|1|- | call | pick | teleport level x y |
## walkto level x y [pace] [walk|creep|sprint] | stopwalk | timescale k | newrun | tape 0|1 | debug | floortapes | plan |
## use 0|1|- (F held: the bunk) | down 0|1 (alone: put the player down or up) | eyestats (the camera's eye against the client's, every frame)
## The start screen and the room: alone (PLAY ALONE, then Enter on the face) | ui <alone|join|go|back|start|leave> |
## type <address|name> <text> | start | leave | emote <name> | wheel open | wheel aim dx dy | wheel release | screen
## The face step: draw done | draw cancel | draw press <editor control id> | draw line x0 y0 x1 y1 (cells, with
## the mouse events a player's drag sends) | faces (what is on every mask and on the monitor)
## The face kiosk, mid-run: kiosk open | kiosk press <editor control id> | kiosk line x0 y0 x1 y1 |
## kiosk done | kiosk cancel
## The Playroom: hide [fast] (F for a hide) | peek 0|1|- (W held in a hide) | hides (the floor's hides) |
## peaklog on|off|get (every frame's Voice and Master peaks)
func _command(c: String) -> String:
	var p := c.split(" ", false)
	if p.is_empty():
		return "empty"
	var in_game := link != null and not snap.is_empty() and not snap.has("waiting") and level != null
	match p[0]:
		"state":
			return JSON.stringify(_test_state())
		"screen":
			return JSON.stringify(_screen_state())
		"stats":
			var secs := maxf(0.001, _now() - _stats_t0)
			var host_ms := 0.0
			if link != null and link.local:
				host_ms = (link.rc as LocalRoom).host_us / 1000.0 / maxi(game_frames, 1)
			return JSON.stringify({"frames": frames, "avg_ms": 1000.0 * _ft_sum / maxi(_ft_n, 1), "max_ms": 1000.0 * _ft_max,
				"fps": Engine.get_frames_per_second(), "load_ms": load_ms, "rules_ms_avg": rules_ms_sum / maxi(game_frames, 1),
				"bridge_ms_avg": rules_ms_sum / maxi(game_frames, 1), "rules_ms_max": rules_ms_max, "host_ms_avg": host_ms, "game_frames": game_frames,
				"bytes_in_per_s": (link.rc.bytes_in - int(_stats_bytes[0])) / secs if link != null else 0.0,
				"bytes_out_per_s": (link.rc.bytes_out - int(_stats_bytes[1])) / secs if link != null else 0.0, "seconds": secs,
				"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				"prims": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				# PF1 (tools/perf_figures.mjs): what the renderer holds now, in bytes (0 under the headless dummy renderer).
				"video_mem": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
				"texture_mem": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
				"buffer_mem": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
				"quality": quality, "renderer": RenderingServer.get_current_rendering_method(),
				"rules": ("local room" if link != null and link.local else "network") if link != null else "none", "peaks": _bus_peaks()})
		"peaks":
			return JSON.stringify(_bus_peaks())
		"resetstats":
			_reset_stats()
		"alone":
			if mode == "game":
				return "already playing"
			start.press("alone")
			if start.screen == "face" and start.editor != null:
				start.editor.key(_enter_key())   # a returning player's Enter keeps the face
		"draw":
			if start.screen != "face" or start.editor == null:
				return "no face step"
			if p.size() < 2:
				return "draw what"
			var ed := start.editor
			match p[1]:
				"done":
					ed.key(_enter_key())
				"cancel":
					ed.press("cancel")
				"press":
					if p.size() < 3:
						return "press what"
					ed.press(p[2])
				"line":
					if p.size() < 6:
						return "line x0 y0 x1 y1"
					_drag_on_editor(ed, Vector2(float(p[2]), float(p[3])), Vector2(float(p[4]), float(p[5])))
				_:
					return "unknown draw command"
		"faces":
			return JSON.stringify(_faces_state())
		"panel":
			return _panel_command(p, c)
		"kiosk":
			# The face kiosk's editor during a run, as F at the prison's kiosk opens it.
			if p.size() < 2:
				return "kiosk what"
			if p[1] == "open":
				return "ok" if _open_kiosk() else "not in a run"
			if not kiosk.is_open():
				return "the kiosk is not open"
			var ked := kiosk.editor
			match p[1]:
				"done":
					ked.key(_enter_key())
				"cancel":
					ked.press("cancel")
				"press":
					if p.size() < 3:
						return "press what"
					ked.press(p[2])
				"line":
					if p.size() < 6:
						return "line x0 y0 x1 y1"
					_drag_on_editor(ked, Vector2(float(p[2]), float(p[3])), Vector2(float(p[4]), float(p[5])))
				_:
					return "unknown kiosk command"
		"ui":
			if p.size() < 2:
				return "ui what"
			start.press(p[1])
		"type":
			if p.size() < 2:
				return "type what"
			var text := c.substr(c.find(p[1]) + p[1].length() + 1) if p.size() > 2 else ""
			if p[1] == "address":
				start.address = text
			elif p[1] == "name":
				start.player_name = text
			else:
				return "only address or name"
		"start":
			_lobby_start()
		"ready":
			# Ready-up: press I'M READY (ready 0: undo it). Alone, READY starts the run.
			if start.screen != "lobby":
				return "not on Ready-up (%s)" % start.screen
			var want := p.size() < 2 or p[1] != "0"
			if start.my_ready != want:
				start.press("ready")
		"tapeskip":
			# The orientation tape: skip it (as a held Space would).
			if start.tape == null or not start.tape.playing:
				return "no tape playing"
			start.tape.skip()
		"leave":
			_back_to_title()
		"mic":
			# VC1: a fake microphone level (0 to 15) in place of the real one; `mic off` gives the real one back.
			if mic == null:
				return "no mic"
			if p.size() >= 2:
				mic.fake_level = -1 if p[1] == "off" else clampi(int(p[1]), 0, 15)
			return JSON.stringify(mic.describe())
		"micui":
			# PL1: `micui consent|calib|off`: draws the microphone's consent or calibration card over the game for a
			# photograph, from a stand-in microphone: the player's settings file is never read or written and the real
			# microphone never opened. The test channel (testport=) only.
			if _test_port <= 0 or mic_hud == null:
				return "micui needs testport"
			mic_hud.show_card(p[1] if p.size() > 1 else "off")
			return JSON.stringify({"card": mic_hud.card, "consent": mic_hud.consent_open(), "calib": mic_hud.calib_open()})
		"meter":
			# VC4: the noise meter's numbers now: the shown level, each source's, whether it is drawn.
			if mic_hud == null:
				return "no meter"
			return JSON.stringify({"level": mic_hud.noise.level, "sources": mic_hud.noise.levels, "inRun": mic_hud.in_run, "alpha": mic_hud.modulate.a, "forceShow": mic_hud.force_show})
		"emote":
			if p.size() < 2 or not p[1] in Protocol.EMOTES:
				return "unknown emote"
			_send_emote(p[1])
		"wheel":
			if p.size() < 2:
				return "wheel what"
			match p[1]:
				"open":
					_wheel_open()
				"aim":
					wheel_vec = Vector2(float(p[2]), float(p[3]))
				"release":
					return JSON.stringify({"sent": _wheel_release()})
				"cancel":
					wheel_open = false
		"move":
			t_move = [float(p[1]), float(p[2]), p.size() > 3 and p[3] == "1", p.size() > 4 and p[4] == "1"]
		"menu":
			return _menu_command(p)
		"display":
			# HUD1: "display 1" holds Tab (DISPLAY) for a scripted run, "display 0" lets go.
			t_display = p.size() > 1 and p[1] == "1"
			return JSON.stringify({"display": t_display, "lines": Array(hud.visible_lines(_ticks())),
				"stairs": lift.stairs_state() if lift != null and is_instance_valid(lift) else {}})
		"stopmove":
			t_move = []
		"film":
			# AV7F: `film <fps>`, with the engine's --fixed-fps the same.
			_film_ms0 = _ticks()
			_film_t = _now()
			_film_from = _film_t
			_film_fps = float(p[1])
			return JSON.stringify({"fps": _film_fps})
		"filmsees":
			return JSON.stringify(_film_sees())
		"spin":
			# LAMP1: turn steadily, degrees a second (spin 0 stops), applied every drawn frame as a mouse would.
			t_spin = deg_to_rad(float(p[1])) if p.size() > 1 else 0.0
		"lamptrace":
			# LAMP1: lamptrace start | stop (returns every frame since start: [ms, shown, aim error deg, origin error m, pose hash]).
			if p.size() > 1 and p[1] == "start":
				_lamp_trace = []
				_lamp_trace_on = true
				return "ok"
			_lamp_trace_on = false
			return JSON.stringify(_lamp_trace)
		"warmup":
			_warm_on = p.size() < 2 or p[1] != "0"
			return "warm-up %s" % ("on" if _warm_on else "off")
		"where":
			# LOAD1: a cheap state for polling while frames are traced.
			return JSON.stringify({"place": link.plan_dict.get("place", "") if link != null else "", "depth": snap.get("depth"),
				"phase": snap.get("phase"), "built": built_depth, "screen": start.screen,
				"cover": load_cover.state, "coverShown": load_cover.is_visible_in_tree(), "coverRect": [load_cover.global_position.x, load_cover.size.x, load_cover.size.y],
				"coverIndex": load_cover.get_index(), "warmLeft": warm_up.left(), "warmDone": warm_up.done})
		"perf":
			# PERF1: perf start | stop (every frame since start: [real ms, main's script ms in that time, draw calls,
			# primitives, the run's phase, every node's process ms and physics ms as the engine last reported them]) |
			# mon (the engine's monitors now). Looks only: reads, changes nothing in the game.
			if p.size() > 1 and p[1] == "start":
				_perf_rows = []
				_perf_last_us = Time.get_ticks_usec()
				PixelFont.take_spent_us()
				_perf_on = true
				return "ok"
			if p.size() > 1 and p[1] == "mon":
				return JSON.stringify(perf_monitors())
			_perf_on = false
			return JSON.stringify(_perf_rows)
		"frametrace":
			# LOAD1: frametrace start | stop (returns every frame since start, _frame_trace_row's rows).
			if p.size() > 1 and p[1] == "start":
				_frame_trace = []
				_frame_tags = []
				_frame_trace_t0 = Time.get_ticks_msec()
				_frame_trace_on = true
				return "ok"
			_frame_trace_on = false
			return JSON.stringify(_frame_trace)
		"look":
			yaw = deg_to_rad(float(p[1]))
			pitch = deg_to_rad(float(p[2])) if p.size() > 2 else 0.0
		"face":
			var tx := float(p[1])
			var tz := float(p[2])
			yaw = atan2(-(tx - cam.position.x), -(tz - cam.position.z))
			pitch = 0.0
			if p.size() > 3:
				var dy := float(p[3]) - cam.position.y
				pitch = atan2(dy, Vector2(tx - cam.position.x, tz - cam.position.z).length())
		"raise":
			t_raise = null if p[1] == "-" else p[1] == "1"
		"hold":
			t_hold = null if p[1] == "-" else p[1] == "1"
		"use":
			t_use = null if p[1] == "-" else p[1] == "1"
		"hop":
			# MOVE1: Space (a hop, when the host's move.leaps is on); answers this player's hop as this screen has it.
			pending_hop = true
			return JSON.stringify({"t": link.hop_t if link != null and link.hop_t < 1e6 else -1.0, "rise": link.hop_rise if link != null else 0.0})
		"struggle":
			# MOVE2: E pressed, through the game's own key handling; answers this screen's struggle as it shows it.
			var ek := InputEventKey.new()
			ek.physical_keycode = KEY_E
			ek.pressed = true
			_input(ek)
			return JSON.stringify({"struggling": _struggling, "prompt": hud.prompt, "fill": hud.prompt_fill})
		"lock":
			# PZ1: F at the two-view lock, as the key does; answers whether it was the lock's, and the prompt. `lock look`: only
			# what F would do, and how much of each painted picture the lamps and flares bring out (0 to 1); PZ2: the
			# blocks this screen draws dark, and whether the hum is gone where it is.
			var was := hud.prompt
			if p.size() > 1 and p[1] == "look":
				var shown: Array = []
				var cut_now: Array = []
				for lk: Node in (dangers_view._views.values() if dangers_view != null else []):
					if lk.get("cut") != null:
						cut_now = lk.get("cut").dark.map(func(b: Vector2) -> Array: return [b.x, b.y])
					if lk.get("glows") != null and not (lk.get("quads") as Array).is_empty():
						shown = Array(lk.get("glows"))
				return JSON.stringify({"prompt": was, "press": dangers_view.press if dangers_view != null else -1, "fill": hud.prompt_fill, "paint": shown,
					"dark": cut_now, "hush": dangers_view != null and dangers_view.hush})
			var took := press_lock()
			if took:
				dangers_view.went_down()
			return JSON.stringify({"ok": took, "prompt": was, "press": dangers_view.press if dangers_view != null else -1})
		"mark":
			# DR3: Q in the Annex, a crew mark at this player's feet where they face (the host checks the pad as for Q).
			pending_mark = true
		"hide":
			# F for a hide (into the one in reach, or out); `hide fast`: with sprint held.
			pending_hide = true
			pending_hide_fast = p.size() > 1 and p[1] == "fast"
		"peek":
			t_peek = null if p[1] == "-" else p[1] == "1"
		"search":
			# Findables (FD10): F held for a search: careful | fast (with sprint) | off | - (the keyboard's).
			t_search = null if p[1] == "-" else p[1]
		"inv":
			# The four-slot inventory (S1): inv key 1|2|3|4|up|down|g|f|use (as the key, the wheel or the left button is pressed) |
			# inv demo off | inv demo <sel> <item:count,item:count,...> (draws a row nothing in the game can fill yet;
			# the screenshot of a full row) | inv (what the squares show).
			if p.size() >= 3 and p[1] == "key":
				return JSON.stringify({"ok": inv_key(p[2]), "view": inv_view.describe()})
			if p.size() == 2 and p[1] in ["click", "middle"]:
				var mouse := InputEventMouseButton.new()
				mouse.button_index = MOUSE_BUTTON_MIDDLE if p[1] == "middle" else MOUSE_BUTTON_LEFT
				mouse.pressed = true
				_testing_inventory_click = true
				_input(mouse)
				_testing_inventory_click = false
				return JSON.stringify({"ok": pending_inv_op == ("throw" if p[1] == "middle" else "use")})
			if p.size() >= 3 and p[1] == "demo":
				inv_view.demo_slots = []
				inv_view.demo_sel = -1
				if p[2] != "off" and p.size() >= 4:
					inv_view.demo_sel = int(p[2])
					for part: String in p[3].split(","):
						var kv := part.split(":")
						inv_view.demo_slots.append([kv[0] if kv[0] != "-" else "", int(kv[1]) if kv.size() > 1 else 0])
					while inv_view.demo_slots.size() < 4:
						inv_view.demo_slots.append(["", 0])
			return JSON.stringify(inv_view.describe())
		"lamp":
			if p.size() == 2 and p[1] == "key":
				var key := InputEventKey.new()
				key.physical_keycode = KEY_L
				key.pressed = true
				_input(key)
				return JSON.stringify({"ok": pending_inv_op == "lamp"})
			return JSON.stringify(lamp_view.own)
		"cab":
			# The cabinet (S2b): cab open | close | put <your slot 1-4> | take <cabinet slot 1-8> | cab (what the card shows).
			if p.size() >= 2 and p[1] == "open":
				return JSON.stringify({"ok": _at_my_cabinet() and _open_card("cabinet"), "view": cab_view.describe()})
			if p.size() >= 2 and p[1] == "close":
				cab_view.close()
			elif p.size() >= 3 and (p[1] == "put" or p[1] == "take") and cab_view.is_open():
				pending_inv_op = "stash" if p[1] == "put" else "fetch"
				pending_inv_arg = int(p[2]) - 1
			return JSON.stringify(cab_view.describe())
		"shop":
			# The shop (S2): shop open | close | pick <1-6> | buy [<1-6>] | shop (what the card shows).
			if p.size() >= 2 and p[1] == "open":
				return JSON.stringify({"ok": _station() == "shop" and _open_card("shop"), "view": shop_view.describe()})
			if p.size() >= 2 and p[1] == "close":
				shop_view.close()
			elif p.size() >= 3 and p[1] == "pick":
				shop_view.sel = clampi(int(p[2]) - 1, 0, Shop.ITEMS.size() - 1)
			elif p.size() >= 2 and p[1] == "buy" and shop_view.is_open():
				if p.size() >= 3:
					shop_view.sel = clampi(int(p[2]) - 1, 0, Shop.ITEMS.size() - 1)
				pending_inv_op = "buy"
				pending_inv_arg = shop_view.sel
			return JSON.stringify(shop_view.describe())
		"skill":
			if p.size() >= 2 and p[1] in ["f", "enter", "undo", "1", "2", "3", "4", "5", "6", "7", "8"]:
				var key := InputEventKey.new()
				key.pressed = true
				key.physical_keycode = {"f": KEY_F, "enter": KEY_ENTER, "undo": KEY_U, "1": KEY_1, "2": KEY_2, "3": KEY_3, "4": KEY_4, "5": KEY_5, "6": KEY_6, "7": KEY_7, "8": KEY_8}[p[1]]
				_input(key)
			return JSON.stringify({"open": skills_view.is_open(), "credits": skills_view.credits, "ownership": skills_view.ownership, "notice": skills_view.notice,
				"badges": skills_view.badges, "action": skills_view.action_label(), "selected": skills_view.selected})
		"pieces":
			# The floor's searchable pieces, where to stand at each and its prompt.
			return JSON.stringify(search_view.pieces_plain())
		"reader":
			# reader close | list | read <id> | key N (the reader's key, as pressed)
			if p[1] == "close":
				note_reader.close()
				note_reader.list_on = false
			elif p[1] == "list":
				note_reader.list_on = true
				note_reader.close()
			elif p[1] == "read" and p.size() > 2:
				note_reader.open(p[2])
			return JSON.stringify(note_reader.describe())
		"hides":
			if link == null:
				return "[]"
			var hl: Array = []
			for h in link.hides:
				hl.append({"id": h.id, "kind": String(h.kind), "zone": h.zone, "level": h.level, "inside": [h.inside.x / 100.0, h.inside.y / 100.0],
					"front": [h.front.x / 100.0, h.front.y / 100.0], "gap": String(h.gap), "capacity": h.capacity, "eye": h.eye / 100.0})
			return JSON.stringify(hl)
		"peaklog":
			# peaklog on | off | get: every frame's bus peaks (dB) with this screen's clock and the host's.
			if p.size() > 1 and p[1] == "on":
				_peaklog = []
				_peaklog_on = true
			elif p.size() > 1 and p[1] == "off":
				_peaklog_on = false
			else:
				return JSON.stringify(_peaklog)
		"call":
			pending_call_asked = true
		"pick":
			pending_pick = true
		"garden":
			# The Arboretum as its view drew it (surfaces, landmarks, lamps): for the tools.
			if level == null or not level.has_meta(&"arboretum"):
				return JSON.stringify({"error": "not the Arboretum"})
			return JSON.stringify(level.get_meta(&"arboretum").call(&"describe"))
		"teleport":
			if not in_game:
				return JSON.stringify({"ok": false, "error": "no run"})
			return JSON.stringify(link.teleport(int(p[1]), int(p[2]), int(p[3])))
		"dangers", "dangerto", "dangerstate", "standin", "dangerfx", "residentto", "credits", "standme", "recsecret", "nerveset", "giveme", "hoistnext":
			return _danger_test_command(p)
		"walkto":
			if not in_game:
				return JSON.stringify({"ok": false, "error": "no run"})
			return JSON.stringify(link.walk_to(int(p[1]), int(p[2]), int(p[3]), float(p[4]) if p.size() > 4 else 3.0, StringName(p[5]) if p.size() > 5 else &"walk"))
		"stopwalk":
			if link == null:
				return JSON.stringify({"ok": false})
			return JSON.stringify(link.stop_walk())
		"timescale":
			if link == null or not link.local:
				return "timescale is for playing alone"
			(link.rc as LocalRoom).time_scale = float(p[1])
		"newrun":
			if link == null or not link.local:
				return "newrun is for playing alone (with friends: start, from the room)"
			_new_run()
		"tape":
			tape_mat.set_shader_parameter("strength", float(p[1]))
		"debug":
			if link == null:
				return JSON.stringify({"error": "no run"})
			return JSON.stringify(link.debug_info())
		"nerve":
			return JSON.stringify({"meter": hud.nerve, "lines": hud.nerve_lines(), "shaken": hud.nerve_shaken(), "hint": hud.nerve_hint(), "cure": hud.nerve_cure(),
				"drawn": hud.nerve_drawn_lines(), "crew": hud.nerve_crew, "juice": hud.nerve_juice, "drinking": hud.nerve_drinking, "arrow": hud.nerve_arrow_shown(),
				"grain": tape_mat.get_shader_parameter("shaken") if tape_mat != null else 0.0,
				"breathing": sfx.breath.playing if sfx.breath != null else false})
		"cassette":
			var station := get_node_or_null("ReactorStation")
			if station == null: return "null"
			if p.size() > 1 and p[1] == "use":
				var key := InputEventKey.new()
				key.physical_keycode = KEY_E
				key.pressed = true
				get_viewport().push_input(key)
			return JSON.stringify({"near":station.nearby,"open":station.open,"ticket":station.screen.ticket,
				"archive":station.archive,"playing":station.screen.video.is_playing(),"id":link.my_id()})
		"remission":
			if p.size() > 1 and p[1] == "read":
				var key := InputEventKey.new()
				key.physical_keycode = KEY_F
				key.pressed = true
				_input(key)
			return JSON.stringify({"available": _remission_readable, "reader": note_reader.describe()})
		"reel":
			if p.size() > 1 and p[1] == "vote":
				var key := InputEventKey.new()
				key.physical_keycode = KEY_SPACE
				key.pressed = true
				_input(key)
			var client := link.client() if link != null else null
			var latest: Variant = client.latest if client != null else null
			var day: Variant = latest.get("day") if latest is Dictionary else null
			var reel: Variant = day.get("reel") if day is Dictionary else null
			var view: Variant = lift._reel_view if lift != null else null
			var playing: bool = lift != null and lift._reel_material != null and lift._monitor.material_override == lift._reel_material
			return JSON.stringify({"reel": reel, "playing": playing,
				"pending": _reel_skip_at, "elapsed": view.elapsed if playing else -1.0,
				"shot": view.shot if playing else -1, "status": view.status_text if playing else ""})
		"terminal":
			# K2: the terminal's view (terminal), or a key pressed as a player would (terminal key K|J|Z|X|P|LEFT|RIGHT|UP|DOWN|Y|N|1-8),
			# through the same order as _input: the contract's keys first, then the card's.
			if terminal_view == null:
				return JSON.stringify({"error": "no view"})
			if p.size() > 2 and p[1] == "key":
				var codes := {"K": KEY_K, "J": KEY_J, "Z": KEY_Z, "X": KEY_X, "P": KEY_P, "LEFT": KEY_LEFT, "RIGHT": KEY_RIGHT, "UP": KEY_UP, "DOWN": KEY_DOWN, "Y": KEY_Y, "N": KEY_N,
					"1": KEY_1, "2": KEY_2, "3": KEY_3, "4": KEY_4}
				var ev := InputEventKey.new()
				ev.physical_keycode = codes.get(p[2].to_upper(), KEY_NONE)
				ev.pressed = true
				var used := terminal_view.key(ev) or (deal_view != null and deal_view.key(ev))
				return JSON.stringify({"used": used})
			if p.size() > 3 and p[1] == "size" and automated:
				# The look script's smallest window (tests only).
				get_window().size = Vector2i(int(p[2]), int(p[3]))
				return JSON.stringify({"size": [get_window().size.x, get_window().size.y]})
			var d := terminal_view.describe()
			d["kiosk"] = _terminal_kiosk != null and is_instance_valid(_terminal_kiosk)
			if d["kiosk"]:
				d["kioskRows"] = _terminal_kiosk.get("screen_rows")
				d["kioskLamp"] = _terminal_kiosk.get("lamp_lit")
				d["kioskPool"] = (_terminal_kiosk.get("_lamp_light") as OmniLight3D).light_energy
				d["kioskAt"] = _late_plain((_terminal_kiosk as Node3D).global_position)
				d["screenAt"] = _late_plain((_terminal_kiosk.get_node("TerminalScreen") as Node3D).global_position)
			d["hudPrompt"] = hud.prompt
			d["phase"] = str(snap.get("phase", ""))
			return JSON.stringify(_late_plain(d))
		"shot":
			# The whole window as drawn (tape, display, subtitles), to a PNG path.
			var img := get_viewport().get_texture().get_image()
			return "ok" if img.save_png(c.substr(5).strip_edges()) == OK else "save failed"
		"click":
			# A stand-in for the first real click or key (the browser's audio and the welcome wait for one).
			_gesture = true
			_welcome_pending = false
		"quit":
			get_tree().quit(0)
		"sfx":
			# sfx <name> | sfx solo <group|-> (only that group sounds; the announcer is hushed) |
			# sfx duck <0|1|-> (force the duck, or follow the voice) | sfx state
			if p.size() < 2:
				return "sfx what"
			match p[1]:
				"solo":
					sfx.solo = "" if p.size() < 3 or p[2] == "-" else p[2]
					announcer.player.volume_db = -80.0 if sfx.solo != "" else -5.0
				"duck":
					sfx.duck_forced = -1 if p.size() < 3 or p[2] == "-" else int(p[2])
				"state":
					return JSON.stringify(sfx.describe())
				_:
					sfx.play(p[1])
		"say":
			announcer.request(p[1], 9000)
		"clock":
			# The engine's ms, the clock the announcer's history and hint log are stamped with.
			return JSON.stringify({"ms": Time.get_ticks_msec()})
		"hints":
			# hints on | off: the Esc menu's H.
			if p.size() >= 2:
				_set_hints(p[1] == "on")
			return JSON.stringify({"on": announcer.hints.enabled})
		"music":
			# music: what the soundtrack is doing (client/music.gd describe) and the player's three sliders.
			var md: Dictionary = music.describe() if music != null else {}
			md["sliders"] = volume.to_dict()
			return JSON.stringify(md)
		"volume":
			# volume <master|music|effects> <0..100>: one slider, applied at once (never saved under automation).
			if p.size() >= 3:
				volume.set_pct(p[1], int(p[2]))
				volume.apply()
				volume.save()
			return JSON.stringify(volume.to_dict())
		"brightness":
			# brightness [<0..20> | open | done | left | right]: the player's setting (never saved under automation).
			if p.size() >= 2:
				match p[1]:
					"open": _open_brightness()
					"done": bright_card.done()
					"left": bright_card.step(-1)
					"right": bright_card.step(1)
					_:
						brightness.set_level(int(p[1]))
						_apply_brightness(brightness.level)
			return JSON.stringify({"level": brightness.level, "open": bright_card.is_open(), "saved": brightness.saved, "persist": brightness.persist,
				"lift": tape_mat.get_shader_parameter("bright_lift"), "gamma": tape_mat.get_shader_parameter("bright_gamma")})
		"luma":
			# The mean of the window as drawn: the gamma-encoded luma (Rec. 709 weights) and the linear luminance.
			return JSON.stringify(_window_luma())
		"overlays":
			# overlays 0 | 1: tests only: hide the crisp layers over the picture (the display, a hide's dark
			# inside) so a picture can be measured as the tape draws it.
			var on := p.size() < 2 or p[1] != "0"
			hud.visible = on
			hide_view.overlay.visible = on
		"props":
			return JSON.stringify(level.prop_spots if level != null else [])
		"playroom":
			# PT4: the Playroom's slides as drawn (the ready-made pieces and the hides' tube slides), for the look tools;
			# "playroom project x y z": where a world point falls in the picture, 0 to 1 across and down.
			if level == null or not level.has_meta(&"playroom"):
				return JSON.stringify({"error": "not the Playroom"})
			if p.size() >= 5 and p[1] == "project":
				var wp := Vector3(float(p[2]), float(p[3]), float(p[4]))
				var vs := cam.get_viewport().get_visible_rect().size
				var sp := cam.unproject_position(wp)
				return JSON.stringify({"u": sp.x / vs.x, "v": sp.y / vs.y, "front": not cam.is_position_behind(wp)})
			var pv: Node = level.get_meta(&"playroom")
			var out: Array = []
			for d: Dictionary in (pv.get("pieces") as Array) + (pv.get("furniture") as Array):
				var at: Vector3 = d.pos
				var f: Vector3 = d.get("facing", Vector3.ZERO)
				out.append({"kind": str(d.kind), "hide": int(d.get("hide", -1)), "level": int(d.level), "pos": [at.x, at.y, at.z], "facing": [f.x, f.z]})
			return JSON.stringify(out)
		"down":
			if not in_game:
				return JSON.stringify({"ok": false, "error": "no run"})
			return JSON.stringify(link.set_down(p.size() > 1 and p[1] == "1"))
		"eyestats":
			return JSON.stringify(eye_stats)
		"nudge":
			if not in_game:
				return JSON.stringify({"ok": false, "error": "no run"})
			return JSON.stringify(link.nudge(float(p[1]), float(p[2])))
		"floortapes":
			return JSON.stringify(snap.get("floorTapes", []))
		"plan":
			if link == null or link.plan_dict.is_empty():
				return JSON.stringify({"error": "no run"})
			var pl := link.plan_dict
			return JSON.stringify({"width": pl["width"], "height": pl["height"], "landing": pl["landing"], "entityStart": pl["entityStart"],
				"sightlines": pl["sightlines"], "car": pl["car"], "elevatorWall": pl["elevatorWall"], "landingFacing": pl["landingFacing"],
				"cells": pl["cells"], "liftDist": pl["liftDist"], "rooms": pl["rooms"], "doors": pl["doors"], "depth": pl["depth"], "edges": pl["edges"]})
		"late":
			# PL1 (tools/play_late.mjs): the Ward's and the Reactor's blocks as this client has them, the drawn lines,
			# the station's anchors, the Ward walk model's fixtures, and the late floors' events with host times.
			if not automated:
				return "{}"
			var lc: Variant = link.client() if link != null else null
			var lw: Variant = lc.latest if lc != null else null
			if not lw is Dictionary:
				return JSON.stringify({"error": "no snapshot"})
			var evs: Array = []
			for e: Dictionary in lc.events:
				var ty := str(e.get("type", ""))
				if ty.begins_with("ward_") or ty in ["powerHold", "powerCut", "stationStir", "bodyStands", "fuseTaken", "fuseDropped", "powerRestored",
						"tapeTaken", "tapeDropped", "tapeExtracted", "caught", "down", "downed", "healed", "out", "readingClosed", "rodeDown", "rodeUp", "wokeUp", "newDay",
						"called", "callRefused", "carArrived", "carLeft", "bell", "doorsClosing", "doorsClosed", "banked", "holdChanged"]:
					evs.append(_late_plain(e))
			var out := {"tick": int(lw.get("tick", -1)), "hostNow": snap.get("hostNow"), "depth": lw.get("depth"), "phase": str(lw.get("phase", "")),
				"place": link.plan_dict.get("place", ""), "seed": lw.get("seed"), "me": link.my_id(), "ward": _late_plain(lw.get("ward")), "reactor": _late_plain(lw.get("reactor")),
				"clockLine": hud.tenant_line, "prompt": hud.prompt, "wardDrawn": _ward_floor != null, "events": evs,
				"station": _late_plain(link.plan.station) if link.plan != null and link.plan.get("station") is Dictionary else null,
				"localBody": _late_plain(link.body), "hostBody": null}
			for row: Dictionary in lw.get("players", []):
				if str(row.get("id", "")) == link.my_id():
					out["hostBody"] = _late_plain(row.get("body"))
			if _ward_floor != null:
				var wm: Variant = _ward_floor.model
				out["wardModel"] = {"seed": _ward_floor.seed_value, "liftDoor": _late_plain(wm.lift_door()), "switches": _late_plain(wm.switches),
					"bridgeLowered": wm.bridge_lowered, "houses": wm.houses.size(), "layoutHouses": _late_plain(wm.layout.houses), "media": _ward_floor.view != null,
					"layoutWire": _ward_floor.layout_wire, "layoutVersion": int(wm.layout.version)}
			return JSON.stringify(out)
		"crewfloor":
			# RUN1 (tools/play_run.mjs): every player's floor alone with crew bots: the host's, and each screen's (this
			# one's and each bot's) from its own newest snapshot, with a digest of the plan it builds from it.
			if not automated or link == null or not (link.local and link.rc is LocalRoom) or (link.rc as LocalRoom).host == null:
				return JSON.stringify({"error": "crewfloor is for playing alone with bots, auto=1"})
			var lr := link.rc as LocalRoom
			var hs: Run.RunState = lr.host.state
			var screens := {link.my_id(): _floor_of(link.client())}
			var peers := lr.crew_peers()
			for bid: String in peers:
				screens[bid] = _floor_of(peers[bid])
			return JSON.stringify({"host": {"seed": hs.seed, "depth": hs.depth, "place": str(hs.plan.place) if hs.plan != null else "",
				"plan": _plan_digest(hs.plan)}, "screens": screens})
		"wardedge":
			# MOVE1 stage 2: wardedge: the walkway span whose middle is nearest this player with nothing under its side a
			# metre out: {"mid": [x, y, z], "side": [x, z]} (the way off), or {} (looks and tests only).
			if not automated or _ward_floor == null or link == null or link.body == null:
				return "{}"
			var wm: Object = _ward_floor.model
			var me3 := Vector3(link.body.x, link.body.y, link.body.z)
			var best_d := INF
			var best := {}
			for span: Dictionary in wm.footing.spans:
				if span.shortcut:
					continue
				var a: Vector3 = span.from
				var b: Vector3 = span.to
				var mid := a.lerp(b, 0.5)
				var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
				for sg: float in [1.0, -1.0]:
					var off := Vector2(-dir.y, dir.x) * sg
					var y: float = wm.footing.walking_height(Vector2(mid.x, mid.z), mid.y, false)
					if is_finite(y) and not is_finite(wm.footing.height_at(Vector2(mid.x, mid.z) + off * 1.2, false)) and mid.distance_to(me3) < best_d:
						best_d = mid.distance_to(me3)
						best = {"mid": [mid.x, y, mid.z], "side": [off.x, off.y]}
			return JSON.stringify(best)
		"lanterns":
			# ROUGH1: lanterns: every walkway storm lantern drawn here (client/dangers/gusts_view.gd), as
			# {"glass": [x, y, z], "deck": [x, y, z], "heading": [x, z]} (looks only).
			var lout: Array = []
			if automated and dangers_view != null:
				for lv: Variant in dangers_view._views.values():
					if not (lv is Node) or not ("_lanterns" in lv):
						continue
					for ll: Dictionary in lv.get("_lanterns"):
						var lpv := ll["pivot"] as Node3D
						var lconsts: Dictionary = ((lv as Node).get_script() as Script).get_script_constant_map()
						var lg := lpv.global_position - Vector3.UP * float(lconsts.get("GLASS_DROP", 0.95))
						var ld := lpv.global_position - Vector3.UP * float(lconsts.get("LANTERN_TOP", 3.4))
						var lh := -lpv.global_transform.basis.z
						lout.append({"glass": [lg.x, lg.y, lg.z], "deck": [ld.x, ld.y, ld.z], "heading": [lh.x, lh.z]})
			return JSON.stringify(lout)
		"wardroute":
			# PLAY2: wardroute x z [radius] [y]: with y, the route ends on a spot within a step or so of that height (client/ward/route.gd goal_y).
			# PL1: wardroute x z [radius]: a walkable route from this player's feet to within radius (0.45 m) of (x, z) through the Ward's walk model
			# (the one this screen walks with), as waypoints [x, y, z, near a drop 0/1]; empty when none within the search.
			if not automated or _ward_floor == null or link == null or link.body == null:
				return "[]"
			var from := Vector3(link.body.x, link.body.y, link.body.z)
			var goal := Vector2(float(p[1]), float(p[2]))
			# PL2: at most 12 s of search: a longer one stalls this client's frames until the server's send queue for it fills
			# (256 snapshots, net/ws_server.gd) and, at 20 s, the server drops it as idle. PL3: nearest-first
			# (client/ward/route.gd), so a long way home is found well inside that.
			var give_up := Time.get_ticks_msec() + 12000
			var route: Array = []
			for wp: Vector3 in WardRoute.find(_ward_floor.model, from, goal, float(p[3]) if p.size() > 3 else 0.45, 40000, give_up, null, float(p[4]) if p.size() > 4 else INF):
				# PLAY3: a fourth number, 1 where the waypoint is within reach of an open drop (WardRoute.near_drop): the script creeps there.
				var row: Array = _late_plain(wp)
				row.append(1 if WardRoute.near_drop(_ward_floor.model, wp) else 0)
				route.append(row)
			return JSON.stringify(route)
		"split":
			# PL2: this screen's own body against the host's row for it in the newest snapshot, small enough to poll
			# every tenth of a second (tools/play_late.mjs): tick, host time, depth, place, the host's status for us,
			# both bodies [x, y, z, level], and the last input sent against the last the host applied.
			if not automated:
				return "{}"
			var sc: Variant = link.client() if link != null else null
			var sw: Variant = sc.latest if sc != null else null
			if not sw is Dictionary or link.body == null:
				return JSON.stringify({"error": "no snapshot"})
			var mine := {"tick": int(sw.get("tick", -1)), "hostNow": snap.get("hostNow"), "depth": sw.get("depth"), "phase": str(sw.get("phase", "")),
				"place": link.plan_dict.get("place", ""), "ward": _ward_floor != null, "me": link.my_id(),
				"screen": [link.body.x, link.body.y, link.body.z, link.body.level], "host": null, "status": "",
				"seq": int(sc.get("_seq")), "ackIn": int(sw.get("ackIn", -1))}
			for row: Dictionary in sw.get("players", []):
				if str(row.get("id", "")) == link.my_id():
					var hb: Variant = row.get("body")
					if hb is Move.Body:
						mine["host"] = [hb.x, hb.y, hb.z, hb.level]
					elif hb is Dictionary:
						mine["host"] = [hb.get("x"), hb.get("y", 0.0), hb.get("z"), hb.get("level", 0)]
					mine["status"] = str(row.get("status", ""))
					mine["aboard"] = row.get("aboard", false)
			return JSON.stringify(mine)
		"wardhouse", "wardbring", "wardlook", "wardhide", "warddoor", "wardroom", "wardat":
			return _ward_test_command(p)
		"cams":
			# CAM1: cams [next | back | <index>]: the camera feeds (client/cam_feed.gd), stepped or set; what they show.
			if p.size() > 1:
				if p[1] == "raw":
					# Tests and pictures: the feed without its grain (raw 1) or with it (raw 0).
					cam_feed.raw = p.size() > 2 and p[2] == "1"
				elif p[1] == "next" or p[1] == "back":
					cam_feed.step(1 if p[1] == "next" else -1)
				else:
					cam_feed.jump(int(p[1]), _ticks())
			return JSON.stringify(cam_feed.describe())
		_:
			return "unknown command"
	return "ok"

## DG0: the dangers' test commands (desktop testport= only; dangerstate and standin alone only):
##   dangers: the floor's records {id, kind, x, y, z, level, cell, state, since, n} as this screen has them;
##   dangerto <id> [dist]: stands the player dist m (default 3) from danger id, facing it;
##   dangerstate <id> <state>: the host forces it into that state at its next tick;
##   standin <level> <x> <z> [yaw] | standin off: the first crew bot (start with bots=1) stands still there;
##   dangerfx: the "dangers" block as this screen has it now;
##   credits <n> (G1, alone only): the player's savings become n (a look run's stake in the Recreation Room).
##   recsecret <text> (G2F, alone only, TEST ONLY): the house secret becomes <text>, so a look run can picture a chosen
##   result; answers the night seed, the day and the player's next play number at each machine for the search
##   (godot/tools/../.local look scripts). Never in a real room: only this test channel (testport=) and only the
##   player's own LocalRoom have it (tests/test_rec_payroll.gd says so).
## RUN1: a short digest of a floor plan (its dump as the screens hold it), or "" for none.
static func _plan_digest(p: Variant) -> String:
	if p == null:
		return ""
	return JSON.stringify(PlanDump.dump(p, Session.car_for(p), false)).sha256_text().substr(0, 16)

## RUN1: one screen's floor from its own newest snapshot: the run seed and depth it builds its plan from (as
## client/play_link.gd _use_floor does), the plan's place and digest, and the Ward's and the Reactor's own seeds.
static func _floor_of(c: Variant) -> Dictionary:
	if c == null or not c.latest is Dictionary:
		return {}
	var lw: Dictionary = c.latest
	var p := Session.plan_for(str(c.seed), int(c.local_depth), c.placed_deck(), bool(c.garden_dense))
	var ward: Variant = lw.get("ward")
	var reactor: Variant = lw.get("reactor")
	return {"seed": str(c.seed), "depth": int(c.local_depth), "place": str(p.place) if p != null else "", "plan": _plan_digest(p),
		"ward": ward.get("seed") if ward is Dictionary else null, "reactor": reactor.get("seed") if reactor is Dictionary else null,
		"tick": int(lw.get("tick", -1))}

func _danger_test_command(p: PackedStringArray) -> String:
	if _test_port <= 0:
		return "unknown command"
	var c := link.client() if link != null else null
	var block: Variant = (c.latest as Dictionary).get("dangers") if c != null and c.latest is Dictionary else null
	var recs: Array = (block as Dictionary).get("r", []) if block is Dictionary else []
	match p[0]:
		"dangers":
			var out: Array = []
			for r: Dictionary in recs:
				var row := r.duplicate()
				if link.plan != null:
					var cell := Move.cell_of(link.plan, Move.Body.make(float(r["x"]), float(r["z"]), int(r["level"]), float(r["y"])))
					row["cell"] = [cell.level, cell.x, cell.y]
				if dangers_view != null:
					row.merge(dangers_view.told(int(r["id"])))   # AX1: where the old arrows lie
				out.append(row)
			return JSON.stringify(out)
		"dangerfx":
			return JSON.stringify(block)
		"residentto":
			if p.size() < 4 or link.plan == null or not (link.local and link.rc is LocalRoom):
				return JSON.stringify({"ok": false, "error": "residentto <level> <x> <z>, alone only"})
			var rl := int(p[1])
			var rx := float(p[2])
			var rz := float(p[3])
			var rb := Move.Body.make(rx, rz, rl, Move.feet_height(link.plan, rl, rx, rz))
			return JSON.stringify({"ok": (link.rc as LocalRoom).test_resident_to(rb), "at": [rb.x, rb.y, rb.z]})
		"giveme":
			# DF6: `giveme toy` (alone only, TEST ONLY): one of the shop's items into the hand, for a film.
			if not (link.local and link.rc is LocalRoom) or p.size() < 2:
				return JSON.stringify({"ok": false, "error": "giveme <item>, playing alone"})
			return JSON.stringify({"ok": (link.rc as LocalRoom).test_give(p[1])})
		"hoistnext":
			# HS1: `hoistnext climb | slip` (alone only, TEST ONLY): how the hoist's next haul comes out, for a look run.
			if not (link.local and link.rc is LocalRoom) or p.size() < 2 or not p[1] in ["climb", "slip"]:
				return JSON.stringify({"ok": false, "error": "hoistnext climb | slip, playing alone"})
			return JSON.stringify((link.rc as LocalRoom).test_hoist_next(p[1] == "climb"))
		"standme":
			# G1: `standme <x> <z> [level]` (metres; the ground floor unless said): the player stands exactly there.
			if p.size() < 3 or link.body == null or link.plan == null:
				return JSON.stringify({"ok": false, "error": "standme <x> <z>"})
			var mx := float(p[1])
			var mz := float(p[2])
			var ml := int(p[3]) if p.size() > 3 else 0
			link.body = Move.Body.make(mx, mz, ml, Move.feet_height(link.plan, ml, mx, mz))
			return JSON.stringify({"ok": true, "at": [mx, mz]})
		"dangerto":
			if p.size() < 2 or link.body == null:
				return JSON.stringify({"ok": false, "error": "dangerto <id> [dist]"})
			for r: Dictionary in recs:
				if int(r["id"]) != int(p[1]):
					continue
				var dist := float(p[2]) if p.size() > 2 else 3.0
				var at := Vector3(float(r["x"]), float(r["y"]), float(r["z"]))
				var best: Move.Body = null
				# The first clear spot round it at that distance (eight ways, then nearer), by the rules' own walk.
				for k in 16:
					var a := TAU * float(k % 8) / 8.0
					var d := dist if k < 8 else dist * 0.5
					var want := Move.Body.make(at.x + sin(a) * d, at.z + cos(a) * d, int(r["level"]), at.y)
					if link.plan != null and Move.clear_at(link.plan, null, want.level, want.x, want.z, 0.3) and preload("res://sim/floor.gd").is_walkable(link.plan, want.level, int(floor(want.x / link.plan.cell_size)), int(floor(want.z / link.plan.cell_size))):
						best = Move.Body.make(want.x, want.z, want.level, Move.feet_height(link.plan, want.level, want.x, want.z))
						break
				if best == null:
					return JSON.stringify({"ok": false, "error": "no clear spot near danger %d" % int(r["id"])})
				if link.local and link.rc is LocalRoom:
					(link.rc as LocalRoom).place(best)
				link.body = best
				yaw = atan2(-(at.x - best.x), -(at.z - best.z))
				pitch = -0.25
				var cell := Move.cell_of(link.plan, best)
				return JSON.stringify({"ok": true, "at": [best.x, best.y, best.z], "level": best.level, "cell": [cell.level, cell.x, cell.y], "yaw": yaw})
			return JSON.stringify({"ok": false, "error": "no danger %s" % p[1]})
		"dangerstate":
			if p.size() < 3 or not (link.local and link.rc is LocalRoom):
				return JSON.stringify({"ok": false, "error": "dangerstate <id> <state>, alone only"})
			return JSON.stringify({"ok": (link.rc as LocalRoom).test_danger_state(int(p[1]), StringName(p[2]))})
		"recsecret":
			if p.size() < 2 or not (link.local and link.rc is LocalRoom):
				return JSON.stringify({"ok": false, "error": "recsecret <text>, alone only"})
			return JSON.stringify((link.rc as LocalRoom).test_rec_secret(p[1]))
		"credits":
			# G1: `credits <n>`: alone only, the player's savings become n (a look run's stake in the Recreation Room).
			if p.size() < 2 or not (link.local and link.rc is LocalRoom):
				return JSON.stringify({"ok": false, "error": "credits <n>, alone only"})
			return JSON.stringify({"ok": (link.rc as LocalRoom).test_credits(int(p[1]), p[2] if p.size() > 2 else LocalRoom.ME)})
		"nerveset":
			# T21b: `nerveset <v> [juice]`: alone only, with nerve_passive=1: my Nerve becomes v (and a carton in a slot).
			if p.size() < 2 or not (link.local and link.rc is LocalRoom):
				return JSON.stringify({"ok": false, "error": "nerveset <v> [juice], alone only"})
			return JSON.stringify({"ok": (link.rc as LocalRoom).test_nerve(float(p[1]), p.size() > 2 and p[2] == "juice")})
		"standin":
			if not (link.local and link.rc is LocalRoom):
				return JSON.stringify({"ok": false, "error": "standin is for playing alone (start with bots=1)"})
			var lr := link.rc as LocalRoom
			if p.size() > 1 and p[1] == "off":
				return JSON.stringify({"ok": lr.test_standin(null, 0.0) != ""})
			if p.size() > 2 and p[1] == "use":
				return JSON.stringify({"ok": lr.test_standin_use(p[2] == "1")})
			if p.size() > 2 and p[1] == "stake":
				return JSON.stringify({"ok": lr.test_standin_stake(int(p[2]))})
			if p.size() > 2 and p[1] == "act":
				return JSON.stringify({"ok": lr.test_standin_stake(int(p[2]), "act")})
			var walk := p.size() > 1 and p[1] == "walk"
			var q := p.slice(1) if walk else p
			if q.size() < 4 or link.plan == null:
				return JSON.stringify({"ok": false, "error": "standin [walk] <level> <x> <z> [yaw] | standin use 0|1 | standin off"})
			var lv := int(q[1])
			var sx := float(q[2])
			var sz := float(q[3])
			var b := Move.Body.make(sx, sz, lv, Move.feet_height(link.plan, lv, sx, sz))
			var sid := lr.test_standin(b, float(q[4]) if q.size() > 4 else 0.0, walk)
			return JSON.stringify({"ok": sid != "", "id": sid, "walk": walk, "at": [b.x, b.y, b.z],
				"error": "" if sid != "" else "no crew bot: start with bots=1 and testport="})
	return "unknown command"

## RW1: the Hanging Ward's test commands, for looking at the Rigger (`state` reports him under "rigger"). Desktop,
## testport= only, and only on the Ward played as a normal level:
##   wardhouse <house 0-7 | style> [corner | entry | middle | rear]: alone only: the player stands in that house, at
##     its entry corner (where a careful crew hides by the door) or in one of its rooms; the lift leaves once nobody is
##     in it.
##   wardbring [house]: alone only: a noise at the player's feet (or in that house's entry), heard by the Ward's rules
##     at their next tick exactly as a flare's burst is, so he comes to the house the player is in or nearest to.
##   wardlook [head | hand | wrist | body]: the camera on him (the head by default), as `face x z y` would aim it.
func _ward_test_command(p: PackedStringArray) -> String:
	if _test_port <= 0:
		return "unknown command"
	if _ward_floor == null or not is_instance_valid(_ward_floor) or link == null or link.body == null:
		return JSON.stringify({"ok": false, "error": "not on the Hanging Ward"})
	var model: Variant = _ward_floor.model
	if p[0] == "wardlook":
		if _ward_floor.view == null:
			return JSON.stringify({"ok": false, "error": "the Ward's pictures are missing"})
		var rigger: Dictionary = _ward_floor.view.describe_rigger()
		var part := p[1] if p.size() > 1 else "head"
		var key: String = {"head": "head", "hand": "hand", "wrist": "wrist", "body": "at"}.get(part, "")
		if key == "" or (rigger[key] as Array).is_empty():
			return JSON.stringify({"ok": false, "error": "no %s to look at" % part, "rigger": rigger})
		var at: Array = rigger[key]
		yaw = atan2(-(float(at[0]) - cam.position.x), -(float(at[2]) - cam.position.z))
		pitch = atan2(float(at[1]) - cam.position.y, Vector2(float(at[0]) - cam.position.x, float(at[2]) - cam.position.z).length())
		return JSON.stringify({"ok": true, "at": at, "drawn": rigger.drawn, "yaw": yaw, "pitch": pitch})
	if not link.local or not link.rc is LocalRoom:
		return JSON.stringify({"ok": false, "error": "%s is for playing alone" % p[0]})
	var room := link.rc as LocalRoom
	if p[0] == "wardhide" or p[0] == "warddoor" or p[0] == "wardroom":
		return _ward_homes_test_command(p, model, room)
	if p[0] == "wardat":
		# RW1: wardat <x> <y> <z>: the player's feet there (world); wardat standin <x> <y> <z> [yaw]: the stand-in
		# crewmate (start with bots=1) stands still there. Alone, testport= only, as wardhouse.
		# wardat: the walkways' paths (world points), to choose a spot from; wardat bridge <b> [0..1]: the player on
		# walkway b that far along it.
		if p.size() == 1:
			var paths := []
			for edge: Dictionary in model.layout.bridges:
				var pts := []
				for raw: Array in edge.path:
					var w := WardFooting.path_point(raw)
					pts.append([w.x, w.y, w.z])
				paths.append({"kind": str(edge.kind), "path": pts})
			return JSON.stringify({"ok": true, "bridges": paths})
		var who := 1 if p.size() > 1 and p[1] == "standin" else 0
		if p.size() > 2 and p[1] == "bridge":
			var path: Array = model.layout.bridges[int(p[2])].path
			var k := clampf(float(p[3]) if p.size() > 3 else 0.5, 0.0, 1.0) * float(path.size() - 1)
			var i0 := mini(int(k), path.size() - 2)
			var on := WardFooting.path_point(path[i0]).lerp(WardFooting.path_point(path[i0 + 1]), k - float(i0))
			p = PackedStringArray(["wardat", str(on.x), str(on.y), str(on.z)])
		if p.size() < 4 + who:
			return JSON.stringify({"ok": false, "error": "wardat [standin] <x> <y> <z> [yaw] | wardat bridge <b> [0..1]"})
		var at_feet := Vector3(float(p[1 + who]), float(p[2 + who]), float(p[3 + who]))
		var put := Move.Body.make(at_feet.x, at_feet.z, link.body.level, at_feet.y)
		if who == 1:
			var sid := room.test_standin(put, float(p[5]) if p.size() > 5 else 0.0)
			return JSON.stringify({"ok": sid != "", "id": sid, "clear": model.walk_clear(at_feet, at_feet)})
		room.place(put)
		link.body = put
		return JSON.stringify({"ok": true, "feet": [at_feet.x, at_feet.y, at_feet.z], "clear": model.walk_clear(at_feet, at_feet)})
	var house := -1
	if p.size() > 1:
		house = int(p[1]) if p[1].is_valid_int() else -1
		for site: Dictionary in model.layout.houses:
			if str(site.style) == p[1]:
				house = int(site.id)
		if house < 0 or house >= model.houses.size():
			return JSON.stringify({"ok": false, "error": "no house %s (0-%d or a style)" % [p[1], model.houses.size() - 1]})
	if p[0] == "wardhouse":
		if house < 0:
			return JSON.stringify({"ok": false, "error": "wardhouse <house> [corner|entry|middle|rear]"})
		var spot := p[2] if p.size() > 2 else "corner"
		var feet: Vector3 = WardFloor.View.house_spot(model.houses[house], spot)
		if not feet.is_finite():
			return JSON.stringify({"ok": false, "error": "no spot %s" % spot})
		var body := Move.Body.make(feet.x, feet.z, link.body.level, feet.y)
		room.place(body)
		link.body = body
		return JSON.stringify({"ok": true, "house": house, "style": str(model.layout.houses[house].style), "spot": spot,
			"feet": [feet.x, feet.y, feet.z], "clear": model.walk_clear(feet, feet)})
	# wardbring: the same noise a flare's burst makes, where the player stands or in the named house's entry.
	var at := Vector3(link.body.x, link.body.y, link.body.z)
	if house >= 0:
		at = WardFloor.View.house_spot(model.houses[house], "entry")
	var ward: Variant = (link.client().latest as Dictionary).get("ward") if link.client() != null and link.client().latest is Dictionary else null
	var phase := str(ward.get("phase", "")) if ward is Dictionary else ""
	var queued := room.test_ward_noise(at)
	return JSON.stringify({"ok": queued and phase in ["away", "boarding"], "queued": queued, "phase": phase,
		"encounter": str(ward.get("encounter", "")) if ward is Dictionary else "", "at": [at.x, at.y, at.z],
		"note": "" if phase in ["away", "boarding"] else "the Ward hears nothing until the lift has left"})

## WH1d: the Ward homes' test commands (alone, testport= only, with the homes):
##   wardhide <bed | wardrobe | table | bath> [n]: the player stands where F gets them into the n-th hide of that kind
##     (client/ward/hides_view.gd stand_spot); `hide` then presses F.
##   warddoor [n]: the player stands 0.8 m from the n-th ground-floor inner door (inside the rules' 0.9 m reach), facing it; `use 1` then `use 0`
##     works it.
##   warddoor at <house> <k> [flip]: the same at house <house>'s inner door <k> (sim/ward/house.gd inner_doors, any
##     storey), on its first side that is clear (`flip`: the other side first).
##   wardroom <house> <storey> <room> [corner]: WH3: the player stands in a corner of that room (the first clear one
##     from `corner`, 0-3; by default from the one farthest from its furniture), looking across it to the far corner and a
##     little down, for a picture of its furniture; with a fifth word look=<kind or model> (a corner first), at that piece.
func _ward_homes_test_command(p: PackedStringArray, model: Variant, room: LocalRoom) -> String:
	if not model.houses[0].homes():
		return JSON.stringify({"ok": false, "error": "this Ward has no homes (started with ward_homes=0)"})
	if p[0] == "wardroom":
		return _ward_room_command(p, model, room)
	var n := int(p[2]) if p.size() > 2 and p[0] == "wardhide" else (int(p[1]) if p.size() > 1 and p[0] == "warddoor" else 0)
	# WH2: one named door of one house, on any storey.
	var only_house := -1
	var only_door := -1
	var sides: Array[float] = [-1.0, 1.0]
	if p[0] == "warddoor" and p.size() > 3 and p[1] == "at":
		only_house = int(p[2])
		only_door = int(p[3])
		n = 0
		if p.size() > 4 and p[4] == "flip":
			sides = [1.0, -1.0]
	var seen := 0
	for i: int in model.houses.size():
		if only_house >= 0 and i != only_house:
			continue
		var h: Variant = model.houses[i]
		if p[0] == "wardhide":
			for k: int in h.hides.size():
				if p.size() < 2 or str(h.hides[k].kind) != p[1]:
					continue
				var feet: Vector3 = WardHidesView.stand_spot(model, i, k, link.client().latest)
				if not feet.is_finite():
					continue
				if seen < n:
					seen += 1
					continue
				var body := Move.Body.make(feet.x, feet.z, link.body.level, feet.y)
				room.place(body)
				link.body = body
				var face_to: Vector3 = h.to_world(h.hides[k].box.get_center())
				yaw = atan2(-(face_to.x - feet.x), -(face_to.z - feet.z))
				pitch = -0.3
				return JSON.stringify({"ok": true, "house": i, "hide": k, "kind": p[1] if p.size() > 1 else "", "feet": [feet.x, feet.y, feet.z]})
		else:
			for k: int in h.inner_doors.size():
				if (only_door >= 0 and k != only_door) or (only_door < 0 and int(h.inner_doors[k].level) != 0):
					continue
				var leaf: AABB = h.inner_doors[k].leaf
				var at: Vector3 = h.inner_doors[k].at
				var across := Vector3(0, 0, 1.0) if leaf.size.x > leaf.size.z else Vector3(1.0, 0, 0)
				for side: float in sides:
					var feet: Vector3 = h.to_world(at + across * side * 0.8)
					var y: float = model.footing.walking_height(Vector2(feet.x, feet.z), feet.y, model.bridge_lowered)
					if not is_finite(y):
						continue
					feet.y = y
					if not model.walk_clear(feet, feet):
						continue
					if seen < n:
						seen += 1
						break
					var body := Move.Body.make(feet.x, feet.z, link.body.level, feet.y)
					room.place(body)
					link.body = body
					var door_at: Vector3 = h.to_world(at)
					yaw = atan2(-(door_at.x - feet.x), -(door_at.z - feet.z))
					pitch = 0.0
					return JSON.stringify({"ok": true, "house": i, "door": k, "feet": [feet.x, feet.y, feet.z], "at": [door_at.x, door_at.y, door_at.z]})
	return JSON.stringify({"ok": false, "error": "no such place", "seen": seen})

## WH3: wardroom <house> <storey> <room> [corner] (see _ward_homes_test_command).
func _ward_room_command(p: PackedStringArray, model: Variant, room: LocalRoom) -> String:
	if p.size() < 4:
		return JSON.stringify({"ok": false, "error": "wardroom <house> <storey> <room> [corner]"})
	var i := int(p[1])
	var level := int(p[2])
	if i < 0 or i >= model.houses.size() or level < 0 or level >= model.houses[i].rooms_by_level.size():
		return JSON.stringify({"ok": false, "error": "no house %s storey %s" % [p[1], p[2]]})
	var h: Variant = model.houses[i]
	var rect := Rect2()
	for r: Dictionary in h.rooms_by_level[level]:
		if str(r.name) == p[3]:
			rect = r.rect
	if not rect.has_area():
		return JSON.stringify({"ok": false, "error": "no room %s on storey %d of house %d" % [p[3], level, i]})
	var base := float(h.storeys[level].height)
	var inner := rect.grow(-0.35)
	var corners := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	# By default the corner farthest from the room's furniture first, so the picture looks at it.
	var first := int(p[4]) if p.size() > 4 else -1
	if first < 0:
		var sum := Vector2.ZERO
		var count := 0
		for piece: Dictionary in h.furniture:
			if int(piece.level) == level and str(piece.room) == p[3]:
				sum += Vector2((piece.box as AABB).get_center().x, (piece.box as AABB).get_center().z)
				count += 1
		var mid: Vector2 = sum / count if count > 0 else rect.get_center()
		first = 0
		for k in 4:
			if (corners[k] as Vector2).distance_to(mid) > (corners[first] as Vector2).distance_to(mid):
				first = k
	for n in 4:
		var c: Vector2 = corners[(first + n) % 4]
		# Try the corner, then a little further into the room, until a walker may stand there.
		for step in 6:
			var local := Vector3(lerpf(c.x, rect.get_center().x, step * 0.12), base, lerpf(c.y, rect.get_center().y, step * 0.12))
			var feet: Vector3 = h.to_world(local)
			var y: float = model.footing.walking_height(Vector2(feet.x, feet.z), feet.y + 0.02, model.bridge_lowered)
			if not is_finite(y) or absf(y - feet.y) > 0.3:
				continue
			feet.y = y
			if not model.walk_clear(feet, feet) or str(h.room_at(level, local)) != p[3]:
				continue
			var body := Move.Body.make(feet.x, feet.z, link.body.level, feet.y)
			room.place(body)
			link.body = body
			var far: Vector2 = corners[(first + n + 2) % 4]
			var target: Vector3 = h.to_world(Vector3(far.x, base + 0.6, far.y))
			# look=<kind>: at that piece of the room's dressing instead (client/ward/homes_dress.gd plan).
			if p.size() > 5 and p[5].begins_with("look=") and _ward_floor.view != null:
				for row: Dictionary in WardFloor.View.HomesDress.plan(h, _ward_floor.view.seed_value, i):
					if p[5].trim_prefix("look=") in [str(row.kind), str(row.get("model", ""))] and int(row.level) == level and str(row.room) == p[3]:
						target = h.to_world((row.box as AABB).get_center())
			yaw = atan2(-(target.x - feet.x), -(target.z - feet.z))
			pitch = clampf(atan2(target.y - (feet.y + 1.6), Vector2(target.x - feet.x, target.z - feet.z).length()), -0.9, 0.3)
			return JSON.stringify({"ok": true, "house": i, "storey": level, "room": p[3], "corner": (first + n) % 4,
				"type": str(h.plan.type), "feet": [feet.x, feet.y, feet.z], "target": [target.x, target.y, target.z]})
	return JSON.stringify({"ok": false, "error": "nowhere clear to stand in %s" % p[3]})

## PL1: a value as plain JSON (vectors and rects as number arrays, a body by its numbers).
static func _late_plain(v: Variant) -> Variant:
	if v is Dictionary:
		var o := {}
		for k: Variant in v:
			o[str(k)] = _late_plain(v[k])
		return o
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _late_plain(x))
	if v is Vector3:
		return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
	if v is Vector2 or v is Vector2i:
		return [v.x, v.y]
	if v is Rect2:
		return [v.position.x, v.position.y, v.size.x, v.size.y]
	if v is Move.Body:
		return {"x": v.x, "y": v.y, "z": v.z, "level": v.level}
	if v is Object:
		return str(v)
	if v is StringName:
		return str(v)
	return v

static func _enter_key() -> InputEventKey:
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_ENTER
	k.physical_keycode = KEY_ENTER
	return k

## A drag across the face editor's canvas from cell `a` to cell `b`, as the mouse sends it.
func _drag_on_editor(ed: FaceEditor, a: Vector2, b: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = ed.cell_to_screen(a)
	ed._gui_input(down)
	for i in range(1, 9):
		var mv := InputEventMouseMotion.new()
		mv.position = ed.cell_to_screen(a.lerp(b, i / 8.0))
		ed._gui_input(mv)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = ed.cell_to_screen(b)
	ed._gui_input(up)

## Faces as a test sees them: a hash of this player's own face (the picture decoded from what it
## sends), of the picture on each other crewmate's mask, and of each face on the lift's monitor. The
## face itself is never in it.
func _faces_state() -> Dictionary:
	var mine := FaceCodec.decode(start.face_code)
	var masks := {}
	for id: String in others.figures:
		masks[id] = (others.figures[id]["view"] as CrewView).face_hash()
	return {"own": CrewView.texture_hash(mine) if mine != null else "", "hasFace": start.face_code != "",
		"default": CrewView.texture_hash(CrewView.default_face()), "masks": masks,
		"monitor": lift.monitor_hashes() if lift != null else [],
		"received": link.client().faces.size() if link != null and link.client() != null else 0,
		"kioskOpen": kiosk.is_open(), "changeWaiting": link.client().face_change_waiting() if link != null and link.client() != null else false}

## The start screen as a test sees it (the passphrase is never in it).
## Tests: the lift as drawn on this screen (lift.gd drawn_car, measured from its meshes), in metres: the
## car's width and depth inside its walls, the doorway, and the widths of the BANK and DOWN paint.
func _lift_drawn() -> Dictionary:
	if lift == null:
		return {}
	var d := lift.drawn_car()
	var box: AABB = d["box"]
	return {"width": box.size.x - 0.08, "depth": -box.position.z - 0.04, "doorway": d["doorway"],
		"bank": (d["bank"] as AABB).size.x, "down": (d["down"] as AABB).size.x}

func _screen_state() -> Dictionary:
	return {"screen": mode, "error": start.error, "address": start.address, "name": start.player_name, "passTyped": not start.passphrase.is_empty(),
		"people": start.people, "me": start.my_id, "runOn": start.run_on, "focus": start.focused_id(), "menu": menu_overlay,
		"status": link.rc.status if link != null else "none", "closeCode": link.rc.close_code if link != null else 0,
		"ready": start.my_ready, "host": start.host_id, "line": start.status_line() if mode == "lobby" else "", "countLeft": start.count_left,
		"withoutOk": start.without_ok, "tapePlaying": start.tape != null and start.tape.playing, "tapeSeen": start.tape_seen,
		"card": StartScreen.card_lines(), "entry": _entry}

## The inv block with its bodies as plain {x, y, z, level} (for the test channel's JSON).
static func _inv_plain(block: Variant) -> Variant:
	if not block is Dictionary:
		return null
	var pk: Array = []
	for p: Dictionary in (block as Dictionary)["pickups"]:
		var at: Variant = p["at"]
		pk.append({"id": p["id"], "item": p["item"], "count": p["count"], "at": {"x": at.x, "y": at.y, "z": at.z, "level": at.level} if at is Object else at})
	return {"bags": (block as Dictionary)["bags"], "pickups": pk}

## The shop block with its bodies as plain {x, y, z, level} (for the test channel's JSON).
static func _shop_plain(block: Variant) -> Variant:
	if not block is Dictionary:
		return null
	var out := (block as Dictionary).duplicate()
	for key: String in ["glows", "toys"]:
		var list: Array = []
		for g: Dictionary in (block as Dictionary)[key]:
			var e := g.duplicate()
			for body_key: String in ["at", "from"]:
				var at: Variant = g.get(body_key)
				if at is Object:
					e[body_key] = {"x": at.x, "y": at.y, "z": at.z, "level": at.level}
			list.append(e)
		out[key] = list
	return out

func _test_state() -> Dictionary:
	var s := snap
	if mode != "game" or s.is_empty() or s.has("waiting") or level == null:
		return {"screen": _screen_state(), "client": {"menu": hud.menu_on}}
	var o: Dictionary = s["orderly"]
	var oth: Array = []
	for x: Dictionary in s["others"]:
		var d := x.duplicate()
		d.merge(others.describe(str(x["id"])))
		oth.append(d)
	var state := {
		"screen": _screen_state(),
		"phase": s.get("phase"), "depth": s.get("depth"), "t": s.get("t"), "dark": s.get("dark"), "warn": s.get("warn"),
		"blackout": s.get("blackout"), "blink": s.get("blink"), "call": s.get("call"), "doorsOpen": s.get("doorsOpen"),
		"bellLeft": s.get("bellLeft"), "votes": s.get("votes"), "summary": s.get("summary"), "playing": s.get("playing"),
		"me": s.get("me"), "inst": s.get("inst"), "tapes": s.get("tapes"), "auto": s.get("auto"), "wind": s.get("wind"),
		"flare": {"bursts": s.get("flares"), "lights": flare_view.lights.size(), "blind": flare_view.blind},
		"lamp": {"rows": s.get("lamps"), "own": lamp_view.own, "beams": lamp_view.beams.keys()},
		"orderly": {"mode": o["mode"], "held": o["held"], "seeing": o["seeing"], "visible": o["visible"],
			"moving": o["moving"], "frozen": o["frozen"], "distance": o["distance"], "x": o["x"], "z": o["z"],
			"pushing": link.client() != null and link.client().drawn_shove > 0.0,
			"level": o["level"], "drawn": orderly.visible, "pose": o.get("pose"), "squeak": o["squeak"], "taken": o["taken"],
			"clip": str((orderly as OrderlyView).ap.assigned_animation) if orderly is OrderlyView and (orderly as OrderlyView).ap != null else "",
			"look": orderly.call(&"look") if orderly.has_method(&"look") else {}},
		"others": oth,
		"nearLight": {"energy": near_light.light_energy, "on": near_light.visible, "reach": near_light.omni_range},
		"split": split_view.check() if split_view != null else {},
		"garden": _garden_state(),
		"emotesSeen": emotes_seen,
		"net": {"local": link.local, "id": link.my_id(), "bytesIn": link.rc.bytes_in, "bytesOut": link.rc.bytes_out, "now": _now(),
			"watchedPairs": link.watched_pairs, "watchedMoves": link.watched_moves},
		"client": {"yaw": yaw, "pitch": pitch, "emergency": emergency, "light": light, "doors": lift.doors if lift else 0.0,
			"indicator": lift.indicator_text if lift else "", "slip": inst_view.slip_text, "slipShown": inst_view.slip_shown(),
			"raise": inst_view.raise, "needle": inst_view.needle, "needleAngle": inst_view.angle, "subtitle": announcer.subtitle,
			"spoken": announcer.history.map(func(h: Dictionary) -> String: return str(h["id"])), "history": announcer.history, "hintsOn": announcer.hints.enabled,
			"hintLog": announcer.hint_log.slice(maxi(0, announcer.hint_log.size() - 60)), "caught": caught_at >= 0, "noise": _noise_on(),
			"caughtScene": caught_scene.call(&"describe", _ticks()) if caught_scene != null else {},
			"wentDown": hud.went_down, "end": hud.end_lines.map(func(l: Dictionary) -> String: return str(l["text"])), "tapeText": hud.tape_text_of(), "hudShown": Array(hud.visible_lines(_ticks())), "display": hud.display,
			"prompt": hud.prompt, "menu": hud.menu_on, "built": built_depth, "hudSize": [hud.size.x, hud.size.y], "lift": _lift_drawn(),
			"rec": rec_view.describe(), "promptLow": hud.prompt_low,
			"wheel": wheel_open, "wheelSel": hud.wheel_sel, "note": hud.note, "tags": hud.tags.map(func(t: Dictionary) -> String: return str(t["text"])), "tagRange": TAG_RANGE,
			"camY": cam.position.y, "board": _board, "count": hud.count_text, "bigNote": hud.big_note,
			"fade": hud.fade, "lightsOut": _lights_out, "goingUp": s.get("goingUp", false), "centerNote": hud.center_note,
			"dayBoard": _prison_lines("day"), "reportBoard": _prison_lines("report"),
			"pressureBoard": Array((level.get_meta(&"pressure_board") as PressureBoard).shown) if level != null and level.has_meta(&"pressure_board") else [], "residentDrawn": orderly.visible},
		# Findables (FD10): the host's block, what this screen shows, the reader, the day monitor's rows.
		"find": {"host": s.get("find"), "view": search_view.describe(), "reader": note_reader.describe(), "hudPrompt": hud.prompt,
			"fill": hud.prompt_fill, "monitor": lift.day_rows if lift != null else []},
		# The four-slot inventory (S1): the host's block, what the squares show, the prompt on screen.
		"inv": {"host": _inv_plain(s.get("inv")), "view": inv_view.describe(), "hudPrompt": hud.prompt},
		# The shop and the cabinet (S2): the host's block, the cards.
		"shop": {"host": _shop_plain(s.get("shop")), "cab": cab_view.describe(), "atCabinet": _at_my_cabinet(), "card": shop_view.describe()},
		"day": s.get("day"), "hostNow": s.get("hostNow"), "bed": s.get("bed"), "seed": s.get("seed"),
		"seek": s.get("seek"), "mySeek": s.get("mySeek"), "countEvent": s.get("countEvent"), "nearHide": s.get("nearHide"), "hideCam": s.get("hideCam"),
		"place": link.plan_dict.get("place", ""), "orientationStandees": s.get("orientationStandees"),
		"hide": hide_view.describe(), "hud": {"health": hud.health, "rates": hud.health_rates, "countText": hud.count_text, "countBy": hud.count_by,
			"seekNote": hud.seek_note, "subtitle": hud.subtitle, "bigNote": hud.big_note, "centerNote": hud.center_note,
			"anger": hud.anger, "angerRates": hud.anger_rates},
		"quota": {"host": link.client().quota() if link.client() != null else null, "panel": lift.quota_text, "tone": lift.quota_tone,
			"hud": hud.quota_line, "floorHud": hud.floor_quota_line, "floorMet": hud.floor_quota_met, "carWaiting": car_waiting, "view": quota_view.describe(), "at": [lift.quota_point().x, lift.quota_point().y, lift.quota_point().z]},
		"dayLock": {"host": link.client().day_lock() if link.client() != null else null, "tick": int((link.client().latest as Dictionary)["tick"]) if link.client() != null and link.client().latest is Dictionary else -1,
			"view": day_view.describe(), "viewTick": _day_view_tick, "hudLine": hud.day_line, "hudMet": hud.day_met, "monitor": lift.day_rows, "pressures": Array(lift.pressure_lines), "notice": Array(lift.notice_lines),"bankLocked": lift.bank_locked,
			"monitorAt": [lift.day_point().x, lift.day_point().y, lift.day_point().z], "subtitle": announcer.shown(link.client().quota() if link.client() != null else null),
			"said": announcer.history.filter(func(h: Dictionary) -> bool: return str(h.moment) in ["bank_refused", "day_met", "ride", "hint_day", "hint_bank_locked", "hint_floor_not_day", "hint_stakes"])},
		"watch": crew_watch.describe(),
		"cams": cam_feed.describe(),
		"lastStand": {"host": s.get("stand"), "wipe": s.get("wipe"), "standee": s.get("standee"), "line": hud.stand_line, "self": hud.stand_self,
			"scene": wipe_scene.describe() if wipe_on and wipe_scene != null else {}, "sceneOn": wipe_on, "letterbox": hud.letterbox,
			"music": music.describe() if music != null else {}, "standeeShown": _standee_shown()},
		"downs": {"host": s.get("downs"), "view": down_view.describe(), "hud": {"head": hud.down_head, "left": hud.down_left, "line": hud.down_line,
			"line2": hud.down_line2, "heal": hud.down_heal, "out": hud.out_on, "outLines": hud.out_lines, "prompt": hud.prompt, "fill": hud.prompt_fill},
			"turning": _turn_until > _ticks(), "bend": orderly.get("bend") if orderly != null else null},
		"captions": announcer.said_count.map(func(c: Dictionary) -> String: return str(c["text"])),
		"bells": sfx.bells.duplicate(), "seekHist": _seek_hist.duplicate(), "camPos": [cam.position.x, cam.position.y, cam.position.z],
		"events": event_counts,
	}
	if _solo_diagnostics != null:
		state["soloDiagnostics"] = _solo_diagnostics.describe()
	# RW1: the Rigger as this screen draws him on the Ward (client/ward/view.gd describe_rigger), else null.
	state["rigger"] = _ward_floor.view.describe_rigger() if _ward_floor != null and is_instance_valid(_ward_floor) and _ward_floor.view != null else null
	return state

# --- live settings (LS3) ------------------------------------------------------------------------

## F8 opens and closes the settings panel (in a run and on the start screens); while it is open it has the keys
## and the mouse. True when the event was the panel's.
func _settings_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		var k := event as InputEventKey
		# LK1: never over an open confirm (LEAVE, QUIT, END RUN): the confirm stays the top-most thing until answered.
		if k.pressed and not k.echo and k.physical_keycode == KEY_F8 and not kiosk.is_open() and not (_esc_menu_shown() and esc_menu.page in EscMenuScript.CONFIRMS):
			settings_panel.toggle()
			if settings_panel.is_open() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
			return true
		if settings_panel.is_open():
			settings_panel.key(k)
			get_viewport().set_input_as_handled()
			return true
	elif settings_panel.is_open() and (event is InputEventMouseButton or event is InputEventMouseMotion):
		settings_panel.mouse(event)
		get_viewport().set_input_as_handled()
		return true
	return false

## Tests: the panel. panel open | close | state | key NAME [shift] | set ID VALUE | reset ID | resetall | select SECTION | click X Y
func _panel_command(p: PackedStringArray, _c: String) -> String:
	if p.size() < 2:
		return "panel what"
	match p[1]:
		"open":
			settings_panel.open()
		"close":
			settings_panel.close()
		"state":
			return JSON.stringify(settings_panel.describe())
		"key":
			if p.size() < 3:
				return "key what"
			var ev := InputEventKey.new()
			ev.physical_keycode = OS.find_keycode_from_string(p[2])
			ev.shift_pressed = p.size() > 3 and p[3] == "shift"
			ev.pressed = true
			_settings_input(ev)
			var up := ev.duplicate() as InputEventKey
			up.pressed = false
			if ev.physical_keycode != KEY_F8:
				_settings_input(up)
		"set":
			if p.size() < 4:
				return "set id value"
			return "sent" if settings_panel.set_value(StringName(p[2]), float(p[3])) else "not the host"
		"reset":
			if p.size() < 3:
				return "reset id"
			return "sent" if settings_panel.reset_row(StringName(p[2])) else "not the host"
		"resetall":
			return "sent" if settings_panel.reset_all() else "not the host"
		"forceset":
			# A change sent to the room whoever this player is (the server's host check, from a real client).
			if p.size() < 4 or link == null or link.local:
				return "forceset id value (with friends)"
			link.rc.call("_queue", "m|" + JSON.stringify({"t": "tune", "id": p[2], "v": float(p[3])}))
			link.rc.call("_flush", INF)
			return "sent"
		"select":
			if p.size() < 3:
				return "select section"
			return "ok" if settings_panel.select(StringName(p[2])) else "no such section"
		"click":
			if p.size() < 4:
				return "click x y"
			return "hit" if settings_panel.click(Vector2(float(p[2]), float(p[3]))) else "missed"
		_:
			return "unknown panel command"
	return "ok"

# --- EM1: the Esc menu (client/esc_menu.gd) ---------------------------------------------------------------

## Whether the Esc menu is on screen: the HUD's menu in a run, the overlay on the start screen.
func _esc_menu_shown() -> bool:
	return esc_menu != null and esc_menu.shown

## Every frame (and after a test command): what the menu shows and for whom; the HUD draws the key list only on
## the menu's CONTROLS page. A start-screen setting opened from the menu brings the menu back when it closes.
func _sync_esc_menu() -> void:
	if esc_menu == null:
		return
	if mode == "game":
		_overlay_back = false
	elif _overlay_back and not settings_panel.is_open() and not bright_card.is_open():
		_overlay_back = false
		menu_overlay = true
	esc_menu.in_run = mode == "game"
	esc_menu.is_host = link != null and bool(link.rc.is_host())
	esc_menu.playtest = link != null and not link.local and link.rc.get("playtest_on") == true
	esc_menu.hints_on = announcer.hints.enabled
	esc_menu.caught_soft = caught_pref.soft
	# HU2: the owners of the settings the tabs change; the key list for CONTROLS.
	var tabs := esc_menu.tabs
	tabs.volume = volume
	tabs.caught_pref = caught_pref
	tabs.voice_pref = voice_pref
	tabs.mic = mic
	tabs.brightness = brightness
	if esc_menu.page == "settings":
		tabs.key_rows = hud.menu_rows()
	# PN1: the notes read tonight and a note reopened from them (N, then 1 to 9) replace the menu as the host's panel
	# and the brightness card do: the menu's opaque card is above the HUD and hid the middle of the note.
	var reading := note_reader != null and note_reader.is_open()
	esc_menu.shown = EscMenuScript.drawn_over(hud.menu_on if mode == "game" else (menu_overlay and not start.screen in ["face", "tape", "lobby", "playtest"]),
		settings_panel.is_open(), bright_card.is_open() or (mic != null and mic.calib_open) or reading)
	if not esc_menu.shown and esc_menu.page != "top" and not settings_panel.is_open() and not bright_card.is_open() and not reading:
		esc_menu.open_menu()
	# LK1: the HUD's key list is not drawn under the host's panel or the brightness card either (PN1: nor the notes).
	hud.menu_page = esc_menu.page if esc_menu.shown else ("" if settings_panel.is_open() or bright_card.is_open() or reading else "controls")

## The menu's keys and mouse while it shows; the keys it leaves (H, B, V, M, N, T, F6, F8 and the game's) go on.
func _esc_menu_input(event: InputEvent) -> bool:
	if not _esc_menu_shown():
		return false
	var used := false
	if event is InputEventKey:
		used = esc_menu.key(event as InputEventKey)
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		used = esc_menu.mouse(event)
	if used:
		get_viewport().set_input_as_handled()
	return used

## RESUME (and Esc at the top): the mouse is taken again, as a click on the old card did (never under automation).
static func esc_resume_mode(is_automated: bool, current: Input.MouseMode) -> Input.MouseMode:
	return current if is_automated else Input.MOUSE_MODE_CAPTURED

func _esc_resume() -> void:
	esc_menu.open_menu()
	if mode == "game":
		_esc_menu = false
		t_menu = false
		Input.mouse_mode = esc_resume_mode(automated, Input.mouse_mode)
	else:
		menu_overlay = false
	_sync_esc_menu()

## A row the game carries out. Each setting keeps its one home (the sound page, the brightness card, the hints).
func _esc_chose(id: String) -> void:
	match id:
		"resume":
			_esc_resume()
		"host":
			if not settings_panel.is_open():
				settings_panel.open()
			# HP1: in a shared room the floor picker is the lobby's START ON; say so once. PT4-HOST: in a run, F6.
			if link != null and not link.local:
				hud.note = F6_IN_ROOM if mode != "game" else HOST_KEYS_ROOM
				_note_until = _ticks() + 4000
		"end":
			# HP1b: the host ends a host-playtest run for everyone; the room sends the crew back to the lobby.
			if link != null and not link.local:
				link.rc.end_run()
			_esc_resume()
		"leave":
			_esc_menu = false
			t_menu = false
			esc_menu.open_menu()
			_back_to_title()
		"quit":
			get_tree().quit()
		"sound", "mic":
			_overlay_back = mode != "game" and menu_overlay
			_open_sound()
			if id == "mic" and settings_panel.mic_row_index() >= 0:
				settings_panel._sound_row = settings_panel.mic_row_index()
		"brightness", "bright_card":
			_overlay_back = mode != "game" and menu_overlay
			_open_brightness()
		"mic_calib":
			# HU2: the MICROPHONE tab's CALIBRATE: the card runs over the game (the menu waits behind it).
			if mic != null and mic.listening():
				mic.open_calibration()
			else:
				hud.note = "TURN THE MICROPHONE ON FIRST"
				_note_until = _ticks() + 2000
		"hints":
			_set_hints(not announcer.hints.enabled)
		"caught":
			settings_panel.caught_set(not caught_pref.soft)
	_sync_esc_menu()

## Tests: menu 1 | 0 (shown in a run under automation, or not) | open | close | pick ID | page NAME | back |
## key NAME | state. Each answers the menu's state.
func _menu_command(p: PackedStringArray) -> String:
	var what := p[1] if p.size() > 1 else "state"
	match what:
		"1", "0":
			t_menu = what == "1"
			if t_menu:
				esc_menu.open_menu()
		"open":
			if mode == "game":
				t_menu = true
				_esc_menu = true
			else:
				menu_overlay = true
			esc_menu.open_menu()
		"close":
			_esc_resume()
		"pick":
			var ids: Array = esc_menu.describe()["rows"]
			var at := ids.find(p[2] if p.size() > 2 else "")
			if at < 0:
				return JSON.stringify({"error": "no row " + (p[2] if p.size() > 2 else "")})
			esc_menu.sel = at
			esc_menu.activate()
		"page", "tab":
			esc_menu.page = p[2] if p.size() > 2 else "top"
			esc_menu.sel = 0
		"back":
			esc_menu.back()
		"key":
			var ev := InputEventKey.new()
			ev.physical_keycode = OS.find_keycode_from_string(p[2] if p.size() > 2 else "")
			ev.pressed = true
			_sync_esc_menu()
			_input(ev)
		"real":
			# PT4-ESC: the test channel with the mouse taken as a player's is (automation off), to see RESUME for real.
			automated = p.size() > 2 and p[2] == "0"
		"send":
			# PT4-ESC: an event through the engine's own input path (Input.parse_input_event), as a real key or click:
			# send key NAME [up] | send click X Y [up] | send row ID (a click on the row's middle).
			var what2 := p[2] if p.size() > 2 else ""
			var ev2: InputEvent = null
			if what2 == "key" and p.size() > 3:
				var k2 := InputEventKey.new()
				k2.physical_keycode = OS.find_keycode_from_string(p[3])
				k2.keycode = k2.physical_keycode
				k2.pressed = not (p.size() > 4 and p[4] == "up")
				ev2 = k2
			elif what2 in ["click", "row"]:
				var at2 := Vector2(-1, -1)
				if what2 == "click" and p.size() > 4:
					at2 = Vector2(float(p[3]), float(p[4]))
				elif what2 == "row" and p.size() > 3:
					var ids2: Array = esc_menu.describe()["rows"]
					var i2 := ids2.find(p[3])
					var rects2: Array = esc_menu.layout(esc_menu.size)["rows"]
					if i2 < 0 or i2 >= rects2.size():
						return JSON.stringify({"error": "no row " + p[3]})
					at2 = (rects2[i2] as Rect2).get_center()
				var mb2 := InputEventMouseButton.new()
				mb2.button_index = MOUSE_BUTTON_LEFT
				mb2.position = at2
				mb2.global_position = at2
				mb2.pressed = not (p.size() > 5 and p[5] == "up") and not (what2 == "row" and p.size() > 4 and p[4] == "up")
				ev2 = mb2
			if ev2 == null:
				return JSON.stringify({"error": "send what"})
			Input.parse_input_event(ev2)
	_sync_esc_menu()
	var d := esc_menu.describe()
	d["menu"] = hud.menu_on if mode == "game" else menu_overlay
	d["mouse"] = Input.mouse_mode
	d["esc"] = _esc_menu
	d["t_menu"] = t_menu
	d["overlay"] = menu_overlay
	d["hud_menu"] = hud.menu_on
	d["automated"] = automated
	d["walk"] = mode == "game" and not kiosk.is_open() and not settings_panel.is_open() and not bright_card.is_open() and not _esc_menu_shown()
	d["mode"] = mode
	d["panel"] = settings_panel.is_open()
	d["bright"] = bright_card.is_open()
	return JSON.stringify(d)
