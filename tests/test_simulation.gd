# res://tests/test_simulation.gd
# Run: /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_simulation.gd
extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	var tests: Array[String] = [
		"test_catalog_has_16_contracts",
		"test_determinism",
		"test_mode1_strategies_and_bridge",
		"test_controller_vm_gdd_example",
		"test_controller_vm_watchdog_infinite_loop",
		"test_special_level_mechanics",
		"test_four_pass_verification_clears_act1",
		"test_share_encode_decode",
	]
	for t in tests:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s: did not complete (runtime error?)" % t)

	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_true(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s" % label)


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func test_catalog_has_16_contracts() -> bool:
	var all_c := CampaignCatalog.get_all_contracts()
	assert_eq(all_c.size(), 16, "16 campaign contracts exist")
	assert_eq(all_c[0].id, "1-1", "first contract is 1-1")
	assert_eq(all_c[15].id, "4-4", "last contract is 4-4")
	assert_eq(all_c[15].floors, 60, "Spire has 60 floors")
	assert_eq(all_c[15].cars, 10, "Spire has 10 cars")
	return true


func test_determinism() -> bool:
	var cfg := CampaignCatalog.get_contract_by_id("1-3")
	var pol := PolicyConfig.new()
	pol.strategy = "LOOK"
	pol.idle_parking = "LOBBY"

	var e1 := SimulationEngine.new()
	e1.setup(cfg, SimulationEngine.PlayMode.LAYMAN, pol, "", 0)
	e1.step_seconds(120.0)
	var m1 := e1.get_metrics_snapshot()

	var e2 := SimulationEngine.new()
	e2.setup(cfg, SimulationEngine.PlayMode.LAYMAN, pol, "", 0)
	e2.step_seconds(120.0)
	var m2 := e2.get_metrics_snapshot()

	assert_eq(m1["delivered"], m2["delivered"], "deterministic delivered count")
	assert_true(is_equal_approx(float(m1["avg_wait"]), float(m2["avg_wait"])), "deterministic avg wait")
	assert_true(is_equal_approx(float(m1["energy_kwh"]), float(m2["energy_kwh"])), "deterministic energy")
	assert_true(int(m1["delivered"]) > 0, "passengers actually delivered in 120s")
	return true


func test_mode1_strategies_and_bridge() -> bool:
	var cfg := CampaignCatalog.get_contract_by_id("1-2")
	var pol := PolicyConfig.new()
	pol.strategy = "LOOK"
	pol.idle_parking = "SPREAD"
	pol.full_car_bypass = true
	pol.anti_starvation_sec = 50.0

	var code := pol.generate_mode2_code(cfg)
	assert_true(code.contains("onHallCall"), "bridge code contains onHallCall")
	assert_true(code.contains("onCarIdle"), "bridge code contains onCarIdle")

	var eng := SimulationEngine.new()
	eng.setup(cfg, SimulationEngine.PlayMode.ENGINEER, pol, code, 0)
	assert_eq(eng.vm.compile_error, "", "generated Mode 2 code compiles cleanly")
	eng.step_seconds(120.0)
	assert_eq(eng.vm.runtime_error, "", "generated Mode 2 code runs with zero runtime errors")
	assert_true(eng.delivered_count > 5, "Mode 2 bridge delivers passengers")
	return true


func test_controller_vm_gdd_example() -> bool:
	var gdd_code := """
function scoreCar(a, call) {
  return Math.abs(a.floor - call.floor) + a.queueSize * 3;
}

export function onHallCall(call, building) {
  const bestCar = building.cars
    .filter(c => c.loadKg < c.maxLoadKg - 80)
    .sort((a, b) => scoreCar(a, call) - scoreCar(b, call))[0];

  if (bestCar) bestCar.queueStop(call.floor);
}

export function onCarIdle(car, building) {
  if (building.clockSec < 36000) car.moveTo(1);
}
"""
	var cfg := CampaignCatalog.get_contract_by_id("1-1")
	var eng := SimulationEngine.new()
	eng.setup(cfg, SimulationEngine.PlayMode.ENGINEER, PolicyConfig.new(), gdd_code, 0)
	assert_eq(eng.vm.compile_error, "", "GDD example compiles cleanly")
	eng.step_seconds(140.0)
	assert_eq(eng.vm.runtime_error, "", "GDD example runs cleanly")
	assert_true(eng.delivered_count > 4, "GDD example delivers passengers")
	return true


func test_controller_vm_watchdog_infinite_loop() -> bool:
	var bad_code := """
export function onHallCall(call, building) {
  while (true) {
    let x = 1;
  }
}
"""
	var cfg := CampaignCatalog.get_contract_by_id("1-1")
	var eng := SimulationEngine.new()
	eng.setup(cfg, SimulationEngine.PlayMode.ENGINEER, PolicyConfig.new(), bad_code, 0)
	assert_eq(eng.vm.compile_error, "", "infinite loop script parses")
	eng.step_seconds(25.0)
	assert_true(eng.vm.watchdog_fault, "watchdog catches infinite loop cleanly")
	assert_true(eng.vm.runtime_error.contains("Watchdog"), "watchdog error message set")
	return true


func test_special_level_mechanics() -> bool:
	# Test all 16 contracts run cleanly for 60s without crashing
	for cfg in CampaignCatalog.get_all_contracts():
		var pol := PolicyConfig.new()
		pol.strategy = "LOOK"
		pol.idle_parking = "LOBBY"
		var eng := SimulationEngine.new()
		eng.setup(cfg, SimulationEngine.PlayMode.LAYMAN, pol, "", 0)
		eng.step_seconds(95.0)
		assert_true(eng.delivered_count > 0, "contract %s delivers pax" % cfg.id)

	# Verify Hospital 3-1 triggers Code Blue lockout at t=60s
	var hosp := CampaignCatalog.get_contract_by_id("3-1")
	var h_eng := SimulationEngine.new()
	h_eng.setup(hosp, SimulationEngine.PlayMode.LAYMAN, PolicyConfig.new(), "", 0)
	h_eng.step_seconds(60.0)
	assert_true(h_eng.cars[h_eng.cars.size() - 1].is_code_blue, "3-1 Code Blue lockout activates")

	# Verify Maintenance 4-1 drains & takes Car #3 (index 2) offline during window (80..190s)
	var maint := CampaignCatalog.get_contract_by_id("4-1")
	var m_eng := SimulationEngine.new()
	m_eng.setup(maint, SimulationEngine.PlayMode.LAYMAN, PolicyConfig.new(), "", 0)
	m_eng.step_seconds(115.0)
	assert_true(m_eng.cars[2].is_offline, "4-1 Maintenance takes car index 2 offline")

	# Verify Sky Lobby 3-2 configures 2 express cars strictly serving [1, 20]
	var sky := CampaignCatalog.get_contract_by_id("3-2")
	var s_eng := SimulationEngine.new()
	s_eng.setup(sky, SimulationEngine.PlayMode.LAYMAN, PolicyConfig.new(), "", 0)
	assert_eq(s_eng.cars[0].express_floors, [1, 20], "3-2 express shuttle floors")
	return true


func test_four_pass_verification_clears_act1() -> bool:
	var cfg := CampaignCatalog.get_contract_by_id("1-1")
	var pol := PolicyConfig.new()
	pol.strategy = "LOOK"
	pol.idle_parking = "STAY"
	var res := SimulationEngine.run_four_pass_verification(cfg, SimulationEngine.PlayMode.LAYMAN, pol, "")
	assert_eq(res["passes"].size(), 4, "verification runs all 4 seeds")
	assert_true(bool(res["all_passed"]), "1-1 passes all 4 verification seeds with LOOK")
	return true


func test_share_encode_decode() -> bool:
	var payload := {"kind": "solution", "level_id": "1-3", "mode": 1, "code": "export function onHallCall(c,b){}"}
	var tok := SaveManager.encode_share_payload(payload)
	assert_true(tok.begins_with("SHAFT90:"), "share token prefix")
	var decoded := SaveManager.decode_share_payload(tok)
	assert_eq(str(decoded.get("level_id", "")), "1-3", "share round-trip level_id")
	assert_eq(int(decoded.get("mode", -1)), 1, "share round-trip mode")
	return true
