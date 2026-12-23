# The Recreation Room (G1): the class every machine extends (sim/recreation/<machine>.gd). Pure logic, no nodes, no
# engine randomness, no state of its own: everything a machine remembers lives in its play and bay records, and every
# draw comes from the play's named seed through the base's ask (sim/recreation.gd Ask). The contract is
# the lead's machine contract; sim/recreation.gd's header says the same in short.
extends RefCounted

const Ask = preload("res://sim/recreation/ask.gd")

## Must equal the file's name.
func machine_name() -> StringName:
	return &""

## What the plate prints, checked by the base (Recreation.check_plate): {"title", "stakes": [int], "returns": int
## (in every 100), "played_well": bool (a game played by choice: the return is for the best play, auto),
## "lines": [{"id", "text", "in": [k, n], "pays": n (n for 1, 0 nothing) or [num, den] (num for den)}]}.
## Pays include the stake. `cfg` is this machine's block in data/recreation.json.
func plate(_cfg: Dictionary) -> Dictionary:
	return {"title": "", "stakes": [], "returns": 0, "lines": []}

## The machine's whole outcome space, when its result comes only from its rolls: [[label, lo, hi], ...], every label
## it ever rolls. The checker plays every combination once (each equally likely) and holds the plate to the exact
## counts. Empty: the machine is played by choice (it shuffles, or the player's acts matter), its plate says
## "played_well" and it is checked by a million simulated plays of `auto`. At most 2,000,000 combinations.
func outcomes(_cfg: Dictionary) -> Array:
	return []

## How near (m, flat) the bay's front LINE (its whole width) a player must stand to stake or act here.
func reach(_cfg: Dictionary) -> float:
	return 1.2

## How many players may have a play open here at once (a slot machine 1, a table 4, a wheel any number). A stake past
## it is refused "in use", and the screen says who is playing.
func seats(_cfg: Dictionary) -> int:
	return 1

## The stake is booked: draw and decide now (ask.decide), or wait for the player's acts.
func begin(_play: Dictionary, _ask: Ask) -> void:
	pass

## HS1: whether walking out of the bay's reach means something to this machine: the base then says who has, in bay_step's
## ask (Ask.away). False: the base does not look.
func watches_feet() -> bool:
	return false

## The player's act (a code 0..15 of the machine's own: hit, stand, pull...).
func act(_play: Dictionary, _action: int, _ask: Ask) -> void:
	pass

## Every host tick while the play is open.
func step(_play: Dictionary, _t: float, _ask: Ask) -> void:
	pass

## Every host tick, the bay's own record and the open plays at it (id order): what several plays share.
func bay_step(_bay: Dictionary, _plays: Array, _t: float, _ask: Ask) -> void:
	pass

## Lights out with this play open: decide what the rules say (a hand not finished stands). Undecided plays are
## refunded by the base afterwards; decided ones are paid at once.
func lights_out(_play: Dictionary, _ask: Ask) -> void:
	pass

## The checker's player (Recreation.check_plate): the next act for this play, or -1 to wait a tick. The plate's
## printed odds are for the play this returns.
func auto(_play: Dictionary, _cfg: Dictionary) -> int:
	return -1
