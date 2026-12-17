# res://tests/test_ui_layout.gd
# Run: /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_ui_layout.gd
extends SceneTree

const SIZES: Array[Vector2i] = [
	Vector2i(1152, 648),
	Vector2i(1280, 720),
	Vector2i(1536, 648),
	Vector2i(1152, 864),
]

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await run_layout_checks()
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func run_layout_checks() -> void:
	await process_frame
	for sz in SIZES:
		var vp := SubViewport.new()
		vp.size = sz
		root.add_child(vp)

		var app: Control = load("res://features/main/app_root.tscn").instantiate()
		vp.add_child(app)
		await process_frame
		await process_frame

		# Check StartMenu layout & focus
		var screen := Rect2(Vector2.ZERO, Vector2(sz) + Vector2(2.0, 2.0))
		if vp.gui_get_focus_owner() == null:
			failed += 1
			push_error("StartMenu has no focus owner at %s" % sz)
		else:
			passed += 1

		var oob := _count_offscreen_controls(app, screen)
		if oob > 0:
			failed += 1
			push_error("StartMenu had %d off-screen controls at %s" % [oob, sz])
		else:
			passed += 1

		# Switch into TerminalShell on 1-3 Morning Rush in Mode 1 and check layout
		var cfg := CampaignCatalog.get_contract_by_id("1-3")
		app.call("_on_launch_contract", cfg, SimulationEngine.PlayMode.LAYMAN)
		await process_frame
		await process_frame

		var oob_term := _count_offscreen_controls(app, screen)
		if oob_term > 0:
			failed += 1
			push_error("TerminalShell Mode 1 had %d off-screen controls at %s" % [oob_term, sz])
		else:
			passed += 1

		# Switch to Mode 2 IDE and verify layout too
		app.call("_on_launch_contract", cfg, SimulationEngine.PlayMode.ENGINEER)
		await process_frame
		await process_frame
		var oob_m2 := _count_offscreen_controls(app, screen)
		if oob_m2 > 0:
			failed += 1
			push_error("TerminalShell Mode 2 had %d off-screen controls at %s" % [oob_m2, sz])
		else:
			passed += 1

		vp.queue_free()
		await process_frame


func _count_offscreen_controls(root_ctrl: Control, screen: Rect2) -> int:
	var count := 0
	for node in root_ctrl.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree():
			continue
		if _inside_scroll_container(c):
			continue
		var r := c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if not screen.encloses(r):
			count += 1
			push_error("Off-screen %s at rect %s (screen %s)" % [root_ctrl.get_path_to(c), r, screen])
	return count


func _inside_scroll_container(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false
