# POL3: the test runner itself (tests/run_tests.gd).
#   1. No test file is listed twice (a double runs the whole file twice and hides nothing but time).
#   2. A camera one test leaves current is not current in the next test: twice a camera left behind was the next file's
#      ear and muffled its sound checks (the trapdoor's, the badge doors') as if behind a wall.
# The two camera tests run in this order (the runner calls a file's tests in the order they are written).
extends RefCounted

const T = preload("res://tests/t.gd")
const RunTests = preload("res://tests/run_tests.gd")

const LEFT := "Pol3LeftCamera"

func test_no_file_is_listed_twice(t: T) -> void:
	var seen := {}
	var doubles: Array[String] = []
	for f: String in RunTests.FILES:
		if seen.has(f):
			doubles.append(f)
		seen[f] = true
	t.check(doubles.is_empty(), "files listed twice: %s" % ", ".join(doubles))

func test_a_camera_is_left_current(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var cam := Camera3D.new()
	cam.name = LEFT
	tree.root.add_child(cam)
	cam.make_current()
	t.check(tree.root.get_camera_3d() == cam, "this test leaves its camera current, in the tree, on purpose")

func test_the_next_test_starts_with_no_current_camera(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var left := tree.root.get_node_or_null(LEFT)
	t.check(left != null, "the camera the last test left is still in the tree")
	t.check(tree.root.get_camera_3d() == null, "but it is not current here (%s)" % str(tree.root.get_camera_3d()))
	if left != null:
		tree.root.remove_child(left)
		left.free()
	# The runner's own helper on a fresh one: cleared, and how many.
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.make_current()
	t.eq(RunTests.clear_cameras(tree), 1, "one current camera cleared")
	t.check(tree.root.get_camera_3d() == null, "none current after")
	tree.root.remove_child(cam)
	cam.free()
