class_name PolicyConfig
extends RefCounted

## Mode 1 (Layman / Dispatch Console) configuration state + Mode 1 -> Mode 2 code generator bridge.

const STRATEGIES: Array[String] = ["FCFS", "NEAREST", "SCAN", "LOOK"]
const IDLE_MODES: Array[String] = ["STAY", "LOBBY", "SPREAD"]

# Default / active block parameters
var strategy: String = "LOOK"
var idle_parking: String = "LOBBY"
var full_car_bypass: bool = true
var anti_starvation_enabled: bool = true
var anti_starvation_sec: float = 60.0
var vip_priority: bool = true

# Time-of-Day 3-block scheduler: Morning (0-33%), Midday (33-66%), Evening (66-100%)
var tod_enabled: bool = false
var tod_blocks: Array = [
	{"name": "MORNING", "strategy": "LOOK", "idle_parking": "LOBBY"},
	{"name": "MIDDAY", "strategy": "NEAREST", "idle_parking": "SPREAD"},
	{"name": "EVENING", "strategy": "SCAN", "idle_parking": "SPREAD"},
]

# Per-car zone splits: Array of {min_floor: int, max_floor: int}
var car_zones: Array = []


func ensure_zones_for_level(cfg: LevelConfig) -> void:
	if car_zones.size() == cfg.cars:
		for i in range(cfg.cars):
			car_zones[i]["min_floor"] = clampi(int(car_zones[i].get("min_floor", 1)), 1, cfg.floors)
			car_zones[i]["max_floor"] = clampi(int(car_zones[i].get("max_floor", cfg.floors)), car_zones[i]["min_floor"], cfg.floors)
		return
	car_zones.clear()
	for i in range(cfg.cars):
		if cfg.sky_lobby_floor > 0 and i < cfg.express_car_count:
			car_zones.append({"min_floor": 1, "max_floor": cfg.sky_lobby_floor, "express": true})
		elif cfg.sky_lobby_floor > 0 and i >= cfg.express_car_count:
			car_zones.append({"min_floor": cfg.sky_lobby_floor, "max_floor": cfg.floors, "express": false})
		else:
			car_zones.append({"min_floor": 1, "max_floor": cfg.floors, "express": false})


func apply_auto_zone_split(cfg: LevelConfig, split_type: String) -> void:
	ensure_zones_for_level(cfg)
	var n := cfg.cars
	var fl := cfg.floors
	match split_type:
		"ALL":
			for i in range(n):
				if cfg.sky_lobby_floor > 0 and i < cfg.express_car_count:
					car_zones[i] = {"min_floor": 1, "max_floor": cfg.sky_lobby_floor, "express": true}
				elif cfg.sky_lobby_floor > 0:
					car_zones[i] = {"min_floor": cfg.sky_lobby_floor, "max_floor": fl, "express": false}
				else:
					car_zones[i] = {"min_floor": 1, "max_floor": fl, "express": false}
		"LOW_HIGH":
			var mid := maxi(2, fl / 2)
			for i in range(n):
				if cfg.sky_lobby_floor > 0 and i < cfg.express_car_count:
					car_zones[i] = {"min_floor": 1, "max_floor": cfg.sky_lobby_floor, "express": true}
				elif i < (n + 1) / 2:
					car_zones[i] = {"min_floor": 1, "max_floor": mid, "express": false}
				else:
					car_zones[i] = {"min_floor": mid, "max_floor": fl, "express": false}
		"EQUAL_BANDS":
			var start_idx := cfg.express_car_count if cfg.sky_lobby_floor > 0 else 0
			var local_count := maxi(1, n - start_idx)
			var base_fl := cfg.sky_lobby_floor if cfg.sky_lobby_floor > 0 else 1
			var span := fl - base_fl + 1
			for j in range(local_count):
				var lo := base_fl + int(floor(float(j * span) / float(local_count)))
				var hi := base_fl + int(floor(float((j + 1) * span) / float(local_count)))
				if j == local_count - 1:
					hi = fl
				car_zones[start_idx + j] = {"min_floor": clampi(lo, 1, fl), "max_floor": clampi(hi, lo, fl), "express": false}


func get_active_strategy(progress_01: float) -> String:
	if not tod_enabled:
		return strategy
	var idx := 0 if progress_01 < 0.333 else (1 if progress_01 < 0.666 else 2)
	return str(tod_blocks[idx].get("strategy", strategy))


func get_active_idle_parking(progress_01: float) -> String:
	if not tod_enabled:
		return idle_parking
	var idx := 0 if progress_01 < 0.333 else (1 if progress_01 < 0.666 else 2)
	return str(tod_blocks[idx].get("idle_parking", idle_parking))


func duplicate_policy() -> PolicyConfig:
	return PolicyConfig.from_dict(to_dict())


func to_dict() -> Dictionary:
	return {
		"strategy": strategy,
		"idle_parking": idle_parking,
		"full_car_bypass": full_car_bypass,
		"anti_starvation_enabled": anti_starvation_enabled,
		"anti_starvation_sec": anti_starvation_sec,
		"vip_priority": vip_priority,
		"tod_enabled": tod_enabled,
		"tod_blocks": tod_blocks.duplicate(true),
		"car_zones": car_zones.duplicate(true),
	}


static func from_dict(d: Dictionary) -> PolicyConfig:
	var p := PolicyConfig.new()
	if d.is_empty():
		return p
	p.strategy = str(d.get("strategy", "LOOK"))
	p.idle_parking = str(d.get("idle_parking", "LOBBY"))
	p.full_car_bypass = bool(d.get("full_car_bypass", true))
	p.anti_starvation_enabled = bool(d.get("anti_starvation_enabled", true))
	p.anti_starvation_sec = clampf(float(d.get("anti_starvation_sec", 60.0)), 30.0, 180.0)
	p.vip_priority = bool(d.get("vip_priority", true))
	p.tod_enabled = bool(d.get("tod_enabled", false))
	if d.has("tod_blocks") and d["tod_blocks"] is Array and d["tod_blocks"].size() == 3:
		p.tod_blocks = d["tod_blocks"].duplicate(true)
	if d.has("car_zones") and d["car_zones"] is Array:
		p.car_zones = d["car_zones"].duplicate(true)
	return p


## THE BRIDGE: "Inspect Underlying Logic"
## Generates clean, runnable Mode 2 Controller IDE JavaScript-like code matching current switchboard settings!
func generate_mode2_code(cfg: LevelConfig) -> String:
	var lines: Array[String] = []
	lines.append("// AUTO-GENERATED FROM MODE 1 DISPATCH CONSOLE")
	lines.append("// Contract %s: %s (%dF / %d Cars)" % [cfg.id, cfg.title, cfg.floors, cfg.cars])
	lines.append("// Strategy: %s | Idle: %s | Full-Bypass: %s | Anti-Starve: %ds" % [
		strategy,
		idle_parking,
		"ON" if full_car_bypass else "OFF",
		int(anti_starvation_sec) if anti_starvation_enabled else 0
	])
	lines.append("")
	lines.append("function scoreCar(car, call, building) {")
	lines.append("  let dist = Math.abs(car.floor - call.floor);")
	if strategy == "FCFS":
		lines.append("  // FCFS: prefer idle car with smallest queue")
		lines.append("  return car.queueSize * 12 + dist * 0.5;")
	elif strategy == "NEAREST":
		lines.append("  // NEAREST: minimize raw floor distance + light queue penalty")
		lines.append("  return dist + car.queueSize * 4;")
	elif strategy == "SCAN":
		lines.append("  // SCAN: strong directional sweep alignment")
		lines.append("  let sameDir = (car.direction == 0) || (car.direction == call.direction);")
		lines.append("  let ahead = (car.direction > 0 && call.floor >= car.floor) || (car.direction < 0 && call.floor <= car.floor);")
		lines.append("  let penalty = (sameDir && ahead) ? 0 : 18;")
		lines.append("  return dist + penalty + car.queueSize * 3;")
	else:
		lines.append("  // LOOK: directional alignment + queue balance")
		lines.append("  let sameDir = (car.direction == 0) || (car.direction == call.direction);")
		lines.append("  let ahead = (car.direction == 0) || (car.direction > 0 && call.floor >= car.floor) || (car.direction < 0 && call.floor <= car.floor);")
		lines.append("  let penalty = (sameDir && ahead) ? 0 : 12;")
		lines.append("  return dist + penalty + car.queueSize * 2.5;")
	lines.append("}")
	lines.append("")
	lines.append("export function onHallCall(call, building) {")
	lines.append("  let candidates = building.cars.filter(c => c.isAvailable && c.canServe(call.floor));")
	if full_car_bypass:
		lines.append("  let withRoom = candidates.filter(c => c.loadKg < c.maxLoadKg - %d);" % int(cfg.pax_weight_kg))
		lines.append("  if (withRoom.length > 0) { candidates = withRoom; }")
	lines.append("  if (candidates.length == 0) { return; }")
	lines.append("  candidates.sort((a, b) => scoreCar(a, call, building) - scoreCar(b, call, building));")
	lines.append("  let bestCar = candidates[0];")
	if vip_priority:
		lines.append("  if (call.isVip) {")
		lines.append("    bestCar.prioritizeStop(call.floor);")
		lines.append("    return;")
		lines.append("  }")
	lines.append("  bestCar.queueStop(call.floor);")
	lines.append("}")
	lines.append("")
	lines.append("export function onCarIdle(car, building) {")
	if anti_starvation_enabled:
		lines.append("  // Anti-starvation override check (%ds)" % int(anti_starvation_sec))
		lines.append("  for (let call of building.calls) {")
		lines.append("    if ((building.simSec - call.timestamp) >= %d && car.canServe(call.floor)) {" % int(anti_starvation_sec))
		lines.append("      car.prioritizeStop(call.floor);")
		lines.append("      return;")
		lines.append("    }")
		lines.append("  }")
	if tod_enabled:
		lines.append("  // Time-of-day dynamic parking")
		lines.append("  let p = building.progress;")
		lines.append("  if (p < 0.33) { car.moveTo(car.minFloor); return; }")
		lines.append("  if (p >= 0.66) { car.moveTo(Math.floor((car.minFloor + car.maxFloor) / 2)); return; }")
	elif idle_parking == "LOBBY":
		lines.append("  // Return to lobby / zone base")
		lines.append("  car.moveTo(car.minFloor);")
	elif idle_parking == "SPREAD":
		lines.append("  // Spread idle cars evenly across building")
		lines.append("  let span = car.maxFloor - car.minFloor;")
		lines.append("  let home = car.minFloor + Math.floor((car.id * span) / Math.max(1, building.cars.length - 1));")
		lines.append("  car.moveTo(home);")
	else:
		lines.append("  // Stay Put: conserve motor energy")
	lines.append("}")
	return "\n".join(lines)
