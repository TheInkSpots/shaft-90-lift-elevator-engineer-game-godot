class_name LevelConfig
extends Resource

## Data-driven configuration for a SHAFT-90 building contract.

@export var id: String = "1-1"
@export var act: int = 1
@export var index_in_act: int = 1
@export var title: String = "Walk-Up Retrofit"
@export var building_type: String = "Small Clinic"
@export var memo_from: String = "ops@mercy-clinic.local"
@export var memo_subject: String = "CONTRACT 1-1: RETROFIT DISPATCH UNIT"
@export var memo_body: String = ""
@export var core_problem: String = "FCFS vs. SCAN/LOOK basics"

@export var floors: int = 6
@export var cars: int = 1
@export var duration_sec: float = 300.0
@export var start_clock_sec: float = 8.0 * 3600.0 # 08:00 AM
@export var time_scale_display: float = 12.0 # Simulated minutes represented on clock display
@export var base_seed: int = 10101

# Physical parameters
@export var floor_height_m: float = 3.6
@export var car_max_speed_mps: float = 3.2
@export var car_accel_mps2: float = 1.2
@export var car_max_load_kg: float = 640.0
@export var pax_weight_kg: float = 75.0
@export var door_open_sec: float = 1.4
@export var door_dwell_sec: float = 2.2
@export var boarding_sec_per_pax: float = 0.65

# SLA targets
@export var sla_max_wait_sec: float = 90.0
@export var sla_avg_wait_sec: float = 35.0
@export var sla_max_abandoned: int = 0
@export var sla_vip_max_wait_sec: float = 0.0 # 0 = disabled
@export var pax_patience_sec: float = 110.0

# Special mechanics
@export var dcs_enabled: bool = false
@export var power_cap_motors: int = 0 # 0 = unlimited, >0 = max concurrent accelerating cars
@export var vip_floor: int = 0 # 0 = none
@export var sky_lobby_floor: int = 0 # e.g. 20 for 3-2
@export var express_car_count: int = 0 # first N cars only serve floor 1 and sky_lobby_floor
@export var code_blue_times: Array = [] # Array of {start, duration, target_floor}
@export var maintenance_events: Array = [] # Array of {car_index, start, duration}
@export var adversarial_dual_press_prob: float = 0.0
@export var traffic_profile: String = "steady"
# Custom arrival curve: 12 normalized buckets (0.0..1.0) across duration_sec
@export var custom_arrival_curve: Array = []
@export var base_pax_rate_per_min: float = 8.0

# Benchmark Pareto histogram anchors (mean, spread) for simulated global player distribution
@export var bench_avg_wait: Vector2 = Vector2(22.0, 8.0)
@export var bench_max_wait: Vector2 = Vector2(58.0, 18.0)
@export var bench_energy_kwh: Vector2 = Vector2(2.4, 0.8)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"act": act,
		"index_in_act": index_in_act,
		"title": title,
		"building_type": building_type,
		"memo_from": memo_from,
		"memo_subject": memo_subject,
		"memo_body": memo_body,
		"core_problem": core_problem,
		"floors": floors,
		"cars": cars,
		"duration_sec": duration_sec,
		"start_clock_sec": start_clock_sec,
		"base_seed": base_seed,
		"floor_height_m": floor_height_m,
		"car_max_speed_mps": car_max_speed_mps,
		"car_accel_mps2": car_accel_mps2,
		"car_max_load_kg": car_max_load_kg,
		"pax_weight_kg": pax_weight_kg,
		"door_open_sec": door_open_sec,
		"door_dwell_sec": door_dwell_sec,
		"boarding_sec_per_pax": boarding_sec_per_pax,
		"sla_max_wait_sec": sla_max_wait_sec,
		"sla_avg_wait_sec": sla_avg_wait_sec,
		"sla_max_abandoned": sla_max_abandoned,
		"sla_vip_max_wait_sec": sla_vip_max_wait_sec,
		"pax_patience_sec": pax_patience_sec,
		"dcs_enabled": dcs_enabled,
		"power_cap_motors": power_cap_motors,
		"vip_floor": vip_floor,
		"sky_lobby_floor": sky_lobby_floor,
		"express_car_count": express_car_count,
		"adversarial_dual_press_prob": adversarial_dual_press_prob,
		"traffic_profile": traffic_profile,
		"custom_arrival_curve": custom_arrival_curve,
		"base_pax_rate_per_min": base_pax_rate_per_min,
	}


static func from_dict(d: Dictionary) -> LevelConfig:
	var cfg := LevelConfig.new()
	cfg.id = str(d.get("id", "CUSTOM"))
	cfg.act = int(d.get("act", 0))
	cfg.index_in_act = int(d.get("index_in_act", 0))
	cfg.title = str(d.get("title", "Custom Building"))
	cfg.building_type = str(d.get("building_type", "Custom Contract"))
	cfg.memo_from = str(d.get("memo_from", "architect@shaft90.local"))
	cfg.memo_subject = str(d.get("memo_subject", "CUSTOM BUILDING SIMULATION"))
	cfg.memo_body = str(d.get("memo_body", "User-authored building specification."))
	cfg.core_problem = str(d.get("core_problem", "Custom Traffic Curve"))
	cfg.floors = clampi(int(d.get("floors", 12)), 4, 60)
	cfg.cars = clampi(int(d.get("cars", 3)), 1, 10)
	cfg.duration_sec = clampf(float(d.get("duration_sec", 300.0)), 60.0, 1200.0)
	cfg.start_clock_sec = float(d.get("start_clock_sec", 8.0 * 3600.0))
	cfg.base_seed = int(d.get("base_seed", 4242))
	cfg.floor_height_m = float(d.get("floor_height_m", 3.6))
	cfg.car_max_speed_mps = float(d.get("car_max_speed_mps", 3.4))
	cfg.car_accel_mps2 = float(d.get("car_accel_mps2", 1.2))
	cfg.car_max_load_kg = float(d.get("car_max_load_kg", 640.0))
	cfg.pax_weight_kg = float(d.get("pax_weight_kg", 75.0))
	cfg.door_open_sec = float(d.get("door_open_sec", 1.4))
	cfg.door_dwell_sec = float(d.get("door_dwell_sec", 2.2))
	cfg.boarding_sec_per_pax = float(d.get("boarding_sec_per_pax", 0.65))
	cfg.sla_max_wait_sec = float(d.get("sla_max_wait_sec", 90.0))
	cfg.sla_avg_wait_sec = float(d.get("sla_avg_wait_sec", 35.0))
	cfg.sla_max_abandoned = int(d.get("sla_max_abandoned", 0))
	cfg.sla_vip_max_wait_sec = float(d.get("sla_vip_max_wait_sec", 0.0))
	cfg.pax_patience_sec = float(d.get("pax_patience_sec", 110.0))
	cfg.dcs_enabled = bool(d.get("dcs_enabled", false))
	cfg.power_cap_motors = int(d.get("power_cap_motors", 0))
	cfg.vip_floor = int(d.get("vip_floor", 0))
	cfg.sky_lobby_floor = int(d.get("sky_lobby_floor", 0))
	cfg.express_car_count = int(d.get("express_car_count", 0))
	cfg.adversarial_dual_press_prob = float(d.get("adversarial_dual_press_prob", 0.0))
	cfg.traffic_profile = str(d.get("traffic_profile", "custom"))
	cfg.custom_arrival_curve = d.get("custom_arrival_curve", [])
	cfg.base_pax_rate_per_min = float(d.get("base_pax_rate_per_min", 14.0))
	return cfg
