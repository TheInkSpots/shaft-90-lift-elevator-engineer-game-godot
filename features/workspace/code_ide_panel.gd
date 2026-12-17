class_name CodeIdePanel
extends VBoxContainer

## Mode 2: Controller IDE (Engineer / Real-World Code Mode).
## Embedded CodeEdit with syntax highlighting, template library, inline syntax/watchdog
## error banners, active PC line tracking, CPU ops budget readout, and live console output.

signal code_applied(code_text: String)

var _code_edit: CodeEdit
var _template_opt: OptionButton
var _status_banner: PanelContainer
var _status_lbl: Label
var _telemetry_lbl: Label
var _console_out: TextEdit
var _current_cfg: LevelConfig = null
var _current_policy: PolicyConfig = null


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)

	# Toolbar
	var bar := HBoxContainer.new()
	add_child(bar)

	var apply_btn := Button.new()
	apply_btn.text = "▶ COMPILE & APPLY"
	apply_btn.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
	apply_btn.pressed.connect(func() -> void:
		code_applied.emit(_code_edit.text)
	)
	bar.add_child(apply_btn)

	_template_opt = OptionButton.new()
	_template_opt.add_item("Load Template...")
	_template_opt.add_item("Sync from Mode 1 Policy")
	_template_opt.add_item("Smart LOOK + Anti-Starve")
	_template_opt.add_item("DCS Destination Grouping")
	_template_opt.add_item("Brownout Power-Aware")
	_template_opt.add_item("Watchdog Test (Infinite Loop)")
	_template_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_template_opt.item_selected.connect(_on_template_selected)
	bar.add_child(_template_opt)

	# Status / Error / Watchdog Banner
	_status_banner = PanelContainer.new()
	_status_banner.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_GREEN))
	add_child(_status_banner)
	_status_lbl = Label.new()
	_status_lbl.text = "CONTROLLER READY | Hooks: onHallCall(call, building), onCarIdle(car, building), onTick(building)"
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_banner.add_child(_status_lbl)

	# Embedded CodeEdit with Zachtronics syntax highlighting
	_code_edit = CodeEdit.new()
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code_edit.gutters_draw_line_numbers = true
	_code_edit.gutters_draw_executing_lines = true
	_code_edit.highlight_current_line = true
	_code_edit.indent_size = 2
	_code_edit.add_theme_font_size_override("font_size", 12)
	_code_edit.syntax_highlighter = _build_highlighter()
	add_child(_code_edit)

	# Live CPU / Car Register Telemetry Strip
	_telemetry_lbl = Label.new()
	_telemetry_lbl.text = "CPU OPS/TICK: 0 / 3500  |  LAST PC LINE: --"
	_telemetry_lbl.add_theme_font_size_override("font_size", 11)
	_telemetry_lbl.add_theme_color_override("font_color", ThemeFactory.COL_TEAL)
	add_child(_telemetry_lbl)

	# Mini Console Output
	_console_out = TextEdit.new()
	_console_out.editable = false
	_console_out.custom_minimum_size = Vector2(0, 62)
	_console_out.placeholder_text = "Controller console output (call log(...) inside your hooks)..."
	_console_out.add_theme_font_size_override("font_size", 11)
	add_child(_console_out)


func bind_context(cfg: LevelConfig, pol: PolicyConfig, code_text: String) -> void:
	_current_cfg = cfg
	_current_policy = pol
	_code_edit.text = code_text


func get_code_text() -> String:
	return _code_edit.text


func update_vm_status(vm: ControllerVM) -> void:
	if vm == null:
		return
	_code_edit.clear_executing_lines()
	if not vm.compile_error.is_empty():
		_status_banner.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_RED))
		_status_lbl.text = "COMPILE ERROR — %s" % vm.compile_error
		_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_RED)
		if vm.compile_error_line > 0 and vm.compile_error_line <= _code_edit.get_line_count():
			_code_edit.set_line_as_executing(vm.compile_error_line - 1, true)
	elif vm.watchdog_fault or not vm.runtime_error.is_empty():
		_status_banner.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_RED))
		_status_lbl.text = "FAULT — %s" % vm.runtime_error
		_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_RED)
		if vm.runtime_error_line > 0 and vm.runtime_error_line <= _code_edit.get_line_count():
			_code_edit.set_line_as_executing(vm.runtime_error_line - 1, true)
	else:
		_status_banner.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_GREEN))
		_status_lbl.text = "CONTROLLER NOMINAL — Sandbox Watchdog Armed (3500 ops/call)"
		_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
		if vm.last_executed_line > 0 and vm.last_executed_line <= _code_edit.get_line_count():
			_code_edit.set_line_as_executing(vm.last_executed_line - 1, true)

	_telemetry_lbl.text = "CPU OPS/TICK: %d / %d  |  LAST PC LINE: %s" % [
		vm.ops_used_last_tick,
		ControllerVM.MAX_OPS_PER_CALL,
		str(vm.last_executed_line) if vm.last_executed_line > 0 else "--"
	]
	if not vm.console_logs.is_empty():
		_console_out.text = "\n".join(vm.console_logs)
	else:
		_console_out.text = ""


func _on_template_selected(idx: int) -> void:
	if idx == 0:
		return
	match idx:
		1:
			if _current_cfg != null and _current_policy != null:
				_code_edit.text = _current_policy.generate_mode2_code(_current_cfg)
		2:
			_code_edit.text = _tpl_smart_look()
		3:
			_code_edit.text = _tpl_dcs_grouping()
		4:
			_code_edit.text = _tpl_brownout()
		5:
			_code_edit.text = _tpl_watchdog_test()
	_template_opt.select(0)
	code_applied.emit(_code_edit.text)


func _build_highlighter() -> CodeHighlighter:
	var hl := CodeHighlighter.new()
	hl.number_color = ThemeFactory.COL_AMBER
	hl.symbol_color = Color("#9fb0c4")
	hl.function_color = ThemeFactory.COL_TEAL
	hl.member_variable_color = Color("#b8d0eb")
	for kw in ["export", "function", "let", "const", "var", "if", "else", "for", "of", "while", "return", "true", "false", "null"]:
		hl.add_keyword_color(kw, Color("#e8a838"))
	for api in ["onHallCall", "onCarIdle", "onTick", "Math", "building", "car", "call", "log"]:
		hl.add_keyword_color(api, ThemeFactory.COL_TEAL)
	hl.add_color_region("//", "", Color("#637d6d"), true)
	hl.add_color_region("\"", "\"", Color("#98d68b"), false)
	hl.add_color_region("'", "'", Color("#98d68b"), false)
	return hl


func _tpl_smart_look() -> String:
	return """// Smart LOOK + VIP Override + Anti-Starvation
function scoreCar(car, call) {
  let dist = Math.abs(car.floor - call.floor);
  let sameDir = (car.direction == 0) || (car.direction == call.direction);
  let ahead = (car.direction == 0)
    || (car.direction > 0 && call.floor >= car.floor)
    || (car.direction < 0 && call.floor <= car.floor);
  let penalty = (sameDir && ahead) ? 0 : 12;
  return dist + penalty + car.queueSize * 2.5 + car.loadRatio * 6;
}

export function onHallCall(call, building) {
  let cars = building.cars.filter(c => c.isAvailable && c.canServe(call.floor));
  let room = cars.filter(c => c.loadKg < c.maxLoadKg - 80);
  if (room.length > 0) { cars = room; }
  if (cars.length == 0) { return; }
  cars.sort((a, b) => scoreCar(a, call) - scoreCar(b, call));
  if (call.isVip) {
    cars[0].prioritizeStop(call.floor);
  } else {
    cars[0].queueStop(call.floor);
  }
}

export function onCarIdle(car, building) {
  for (let call of building.calls) {
    if (call.waitSec >= 45 && car.canServe(call.floor)) {
      car.prioritizeStop(call.floor);
      return;
    }
  }
  if (building.progress < 0.45) {
    car.moveTo(car.minFloor);
  }
}
"""


func _tpl_dcs_grouping() -> String:
	return """// Destination Control System (DCS) — Destination Clustering
// Groups waiting passengers with nearby targetFloor into the same car!
function scoreDcs(car, call) {
  let score = Math.abs(car.floor - call.floor) + car.queueSize * 2.5;
  if (call.targetFloor > 0) {
    for (let d of car.destinations) {
      if (Math.abs(d - call.targetFloor) <= 2) {
        score -= 7;
      }
    }
  }
  return score;
}

export function onHallCall(call, building) {
  let cars = building.cars.filter(c => c.isAvailable && c.canServe(call.floor) && c.loadKg < c.maxLoadKg - 80);
  if (cars.length == 0) {
    cars = building.cars.filter(c => c.isAvailable && c.canServe(call.floor));
  }
  if (cars.length == 0) { return; }
  cars.sort((a, b) => scoreDcs(a, call) - scoreDcs(b, call));
  cars[0].queueStop(call.floor);
}

export function onCarIdle(car, building) {
  if (building.progress < 0.65) {
    car.moveTo(car.minFloor);
  }
}
"""


func _tpl_brownout() -> String:
	return """// Power-Cap Aware Controller (Staggered Departures & Zero Empty Deadhead)
export function onHallCall(call, building) {
  let cars = building.cars.filter(c => c.isAvailable && c.canServe(call.floor) && c.loadKg < c.maxLoadKg - 80);
  if (cars.length == 0) { return; }
  // Prefer already-moving cars heading in same direction to save motor startups
  cars.sort((a, b) => {
    let sa = Math.abs(a.floor - call.floor) + (a.isIdle ? 4 : 0) + a.queueSize * 3;
    let sb = Math.abs(b.floor - call.floor) + (b.isIdle ? 4 : 0) + b.queueSize * 3;
    return sa - sb;
  });
  cars[0].queueStop(call.floor);
}

export function onCarIdle(car, building) {
  // Stay put under brownout cap unless a call is starving!
  for (let call of building.calls) {
    if (call.waitSec >= 40 && car.canServe(call.floor)) {
      car.prioritizeStop(call.floor);
      return;
    }
  }
}
"""


func _tpl_watchdog_test() -> String:
	return """// Watchdog Sandbox Verification Test
// Demonstrates safe halt on infinite loop instead of freezing!
export function onHallCall(call, building) {
  while (true) {
    // Watchdog will cleanly trip after 3500 ops
  }
}
"""
