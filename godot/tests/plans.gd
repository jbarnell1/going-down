# Floors shared between test files (generating one takes a few tens of milliseconds in GDScript).
extends RefCounted

const Clinic = preload("res://sim/clinic.gd")
const Floor = preload("res://sim/floor.gd")
const T = preload("res://tests/t.gd")

## Seeds per depth in the quick set (property_counts.ts CLINIC_SEEDS_QUICK).
const QUICK_SEEDS := 10

static var _cache := {}

static func plan(seed: String, depth: int) -> Floor.FloorPlan:
	var key := "%s/%d%s" % [seed, depth, Clinic.test_skeleton]
	if not _cache.has(key):
		_cache[key] = Clinic.generate_clinic(seed, depth)
	return _cache[key]

## The 800 floors the clinic property tests use: seed-0..199 at depths 1 to 4, depth-major.
## The quick set uses seed-0..9 at each depth (40 floors).
static func property_plans(quick: bool = false) -> Array[Floor.FloorPlan]:
	var out: Array[Floor.FloorPlan] = []
	for depth: int in [1, 2, 3, 4]:
		for i in (QUICK_SEEDS if quick else 200):
			out.append(plan("seed-%d" % i, depth))
	return out

# --- The Clinic's second skeleton (SK1, sim/clinic.gd) ------------------------------------------------------

## Runs one of a file's tests again with every Clinic it makes laid on the second skeleton. The rules must hold on it
## just the same; what was recorded from the first (a hash, a count) is not looked at (spine()).
static func on_spine(t: T, test: Callable) -> void:
	if t.recording:
		return
	Clinic.test_skeleton = Clinic.SPINE
	test.call(t)
	Clinic.test_skeleton = &""

## Whether on_spine is running.
static func spine() -> bool:
	return Clinic.test_skeleton != &""

## Whether only the Annex is asked for (tests/prop_annex_layouts.gd, the Annex's second layout).
static var annex_only := false

## The places a test goes through: on the second skeleton, the Clinic alone.
static func places(all: Array[StringName]) -> Array[StringName]:
	var clinic: Array[StringName] = [&"clinic"]
	var annex: Array[StringName] = [&"annex"]
	return clinic if spine() else (annex if annex_only else all)
