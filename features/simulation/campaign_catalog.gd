class_name CampaignCatalog
extends RefCounted

## Provides all 16 mandatory SHAFT-90 campaign contracts across 4 Acts
## directly matching the Game Design Document.


static func get_all_contracts() -> Array[LevelConfig]:
	var list: Array[LevelConfig] = []

	# =========================================================================
	# ACT 1 — FUNDAMENTALS
	# =========================================================================
	list.append(_make_contract({
		"id": "1-1", "act": 1, "index_in_act": 1,
		"title": "Walk-Up Retrofit", "building_type": "Small Clinic",
		"memo_from": "facility.ops@mercy-clinic.local",
		"memo_subject": "CONTRACT 1-1: SINGLE-SHAFT RETROFIT CONTROLLER",
		"memo_body": "Welcome to SHAFT-90, Engineer.\n\nMercy Outpatient Clinic installed a single 6-floor hydraulic lift to serve steady patient arrivals. Replace the naive FCFS relay board with a directional sweep (SCAN or LOOK) so waiting patients aren't ping-ponged across floors.\n\nSLA: Max Wait < 75s | Avg Wait < 32s | 0 Abandoned.",
		"core_problem": "FCFS vs. SCAN/LOOK basics",
		"floors": 6, "cars": 1, "duration_sec": 240.0, "base_seed": 1101,
		"car_max_speed_mps": 2.8, "car_accel_mps2": 1.2,
		"sla_max_wait_sec": 75.0, "sla_avg_wait_sec": 32.0, "pax_patience_sec": 95.0,
		"traffic_profile": "steady", "base_pax_rate_per_min": 5.5,
		"bench_avg_wait": Vector2(18.0, 6.0), "bench_max_wait": Vector2(46.0, 14.0), "bench_energy_kwh": Vector2(0.45, 0.14),
	}))

	list.append(_make_contract({
		"id": "1-2", "act": 1, "index_in_act": 2,
		"title": "Twin Shafts", "building_type": "Boutique Hotel",
		"memo_from": "gm@veranda-hotel.local",
		"memo_subject": "CONTRACT 1-2: TWIN CAR COORDINATION",
		"memo_body": "Our 10-story boutique hotel suffers from severe car bunching during morning checkout waves. Both shafts chase the same hall button simultaneously while guests on upper floors wait.\n\nAssign calls intelligently by distance & direction to keep the shafts separated.\n\nSLA: Max Wait < 80s | Avg Wait < 30s | 0 Abandoned.",
		"core_problem": "Preventing two cars from answering the same call",
		"floors": 10, "cars": 2, "duration_sec": 260.0, "base_seed": 1202,
		"car_max_speed_mps": 3.2, "car_accel_mps2": 1.2,
		"sla_max_wait_sec": 80.0, "sla_avg_wait_sec": 30.0, "pax_patience_sec": 100.0,
		"traffic_profile": "hotel_checkout", "base_pax_rate_per_min": 10.5,
		"bench_avg_wait": Vector2(20.0, 6.5), "bench_max_wait": Vector2(52.0, 15.0), "bench_energy_kwh": Vector2(0.95, 0.28),
	}))

	list.append(_make_contract({
		"id": "1-3", "act": 1, "index_in_act": 3,
		"title": "The Morning Rush", "building_type": "Regional Office",
		"memo_from": "bldg.mgmt@apex-regional.local",
		"memo_subject": "CONTRACT 1-3: 08:45 UP-PEAK LOBBY SURGE",
		"memo_body": "85% of our workforce arrives at Floor 1 Lobby between 08:45 and 09:15. Cars finish dropping passengers on Floor 14 and sit idle upstairs while the lobby overflows.\n\nEnable Return-to-Lobby idle parking (or pre-position in code) to drain the morning wave.\n\nSLA: Max Wait < 85s | Avg Wait < 34s | 0 Abandoned.",
		"core_problem": "Lobby starvation & idle return-to-lobby",
		"floors": 14, "cars": 3, "duration_sec": 280.0, "base_seed": 1303,
		"car_max_speed_mps": 3.8, "car_accel_mps2": 1.3,
		"sla_max_wait_sec": 85.0, "sla_avg_wait_sec": 34.0, "pax_patience_sec": 105.0,
		"traffic_profile": "up_peak", "base_pax_rate_per_min": 12.0,
		"bench_avg_wait": Vector2(22.0, 7.0), "bench_max_wait": Vector2(58.0, 16.0), "bench_energy_kwh": Vector2(1.55, 0.42),
	}))

	list.append(_make_contract({
		"id": "1-4", "act": 1, "index_in_act": 4,
		"title": "Lunch Crunch", "building_type": "Tech Hub",
		"memo_from": "workplace@silicon-loft.local",
		"memo_subject": "CONTRACT 1-4: TWO-WAY CAFETERIA PEAK (FLOOR 2)",
		"memo_body": "At 12:00 sharp, engineers flood DOWN to the Floor 2 cafeteria while early diners head UP back to Floors 3-16. Classic two-way peak traffic causes directional thrashing and car bunching.\n\nBalance directional sweeps with full-car bypass and anti-starvation.\n\nSLA: Max Wait < 90s | Avg Wait < 36s | 0 Abandoned.",
		"core_problem": "Severe car bunching & directional thrashing",
		"floors": 16, "cars": 3, "duration_sec": 300.0, "base_seed": 1404,
		"car_max_speed_mps": 4.2, "car_accel_mps2": 1.3,
		"sla_max_wait_sec": 90.0, "sla_avg_wait_sec": 36.0, "pax_patience_sec": 110.0,
		"traffic_profile": "lunch_two_way", "base_pax_rate_per_min": 12.0,
		"bench_avg_wait": Vector2(25.0, 8.0), "bench_max_wait": Vector2(64.0, 18.0), "bench_energy_kwh": Vector2(1.9, 0.5),
	}))

	# =========================================================================
	# ACT 2 — ZONING, PRIORITY & CAPACITY
	# =========================================================================
	list.append(_make_contract({
		"id": "2-1", "act": 2, "index_in_act": 1,
		"title": "Dead Zones", "building_type": "Mixed-Use Tower",
		"memo_from": "leasing@meridian-tower.local",
		"memo_subject": "CONTRACT 2-1: BIMODAL FLOOR DEMAND",
		"memo_body": "Retail occupies Floors 1-5 and executive suites occupy Floors 16-20. Middle floors 6-15 are nearly vacant storage. Unzoned cars waste energy traversing empty middle shafts.\n\nTry splitting Car Zones (Low-Rise / High-Rise) or adaptive zoning in code.\n\nSLA: Max Wait < 90s | Avg Wait < 35s | 0 Abandoned.",
		"core_problem": "Static zoning vs. dynamic demand",
		"floors": 20, "cars": 4, "duration_sec": 300.0, "base_seed": 2101,
		"car_max_speed_mps": 4.8, "car_accel_mps2": 1.4,
		"sla_max_wait_sec": 90.0, "sla_avg_wait_sec": 35.0, "pax_patience_sec": 110.0,
		"traffic_profile": "dead_zones", "base_pax_rate_per_min": 21.0,
		"bench_avg_wait": Vector2(24.0, 7.5), "bench_max_wait": Vector2(62.0, 17.0), "bench_energy_kwh": Vector2(2.3, 0.65),
	}))

	list.append(_make_contract({
		"id": "2-2", "act": 2, "index_in_act": 2,
		"title": "The Penthouse", "building_type": "Luxury Condo",
		"memo_from": "concierge@aether-residences.local",
		"memo_subject": "CONTRACT 2-2: FLOOR 24 VIP SLA OVERRIDE",
		"memo_body": "Volume is modest across our 24 floors, HOWEVER the Penthouse owner on Floor 24 holds a strict contractual guarantee: every VIP call from Floor 24 MUST be answered within 30 seconds.\n\nPrioritize VIP calls without starving standard residents below.\n\nSLA: Max Wait < 95s | VIP Wait < 30s | Avg Wait < 36s | 0 Abandoned.",
		"core_problem": "Priority queues without starving lower floors",
		"floors": 24, "cars": 3, "duration_sec": 300.0, "base_seed": 2202,
		"car_max_speed_mps": 6.8, "car_accel_mps2": 1.6,
		"vip_floor": 24, "sla_vip_max_wait_sec": 35.0,
		"sla_max_wait_sec": 95.0, "sla_avg_wait_sec": 36.0, "pax_patience_sec": 115.0,
		"traffic_profile": "vip_penthouse", "base_pax_rate_per_min": 10.0,
		"bench_avg_wait": Vector2(23.0, 7.0), "bench_max_wait": Vector2(65.0, 18.0), "bench_energy_kwh": Vector2(2.1, 0.6),
	}))

	list.append(_make_contract({
		"id": "2-3", "act": 2, "index_in_act": 3,
		"title": "Freight & Fragile", "building_type": "Logistics Center",
		"memo_from": "dispatch@ironclad-freight.local",
		"memo_subject": "CONTRACT 2-3: HEAVY CARGO LOAD LIMITS",
		"memo_body": "Palletized cargo carts weigh 280 kg each—a car hits its 600 kg max capacity with just 2 riders, and heavy doors dwell longer.\n\nStopping a full car at intermediate hall calls wastes critical door cycles. Enable Full-Car Bypass and keep load awareness tight.\n\nSLA: Max Wait < 95s | Avg Wait < 38s | 0 Abandoned.",
		"core_problem": "Capacity-aware dispatch & full-car bypass",
		"floors": 12, "cars": 3, "duration_sec": 300.0, "base_seed": 2303,
		"car_max_speed_mps": 3.2, "car_accel_mps2": 1.1,
		"car_max_load_kg": 600.0, "pax_weight_kg": 280.0,
		"door_open_sec": 1.9, "door_dwell_sec": 3.0, "boarding_sec_per_pax": 1.1,
		"sla_max_wait_sec": 95.0, "sla_avg_wait_sec": 38.0, "pax_patience_sec": 120.0,
		"traffic_profile": "freight", "base_pax_rate_per_min": 6.4,
		"bench_avg_wait": Vector2(27.0, 8.5), "bench_max_wait": Vector2(68.0, 18.0), "bench_energy_kwh": Vector2(1.8, 0.5),
	}))

	list.append(_make_contract({
		"id": "2-4", "act": 2, "index_in_act": 4,
		"title": "Shift Change", "building_type": "Factory Annex",
		"memo_from": "plant.mgr@kestrel-mfg.local",
		"memo_subject": "CONTRACT 2-4: PERIODIC STEP-WAVE SURGES",
		"memo_body": "Every 75 seconds a shift bell rings and bursts of workers hit call buttons across assembly floors simultaneously, followed by total silence.\n\nUse the quiet lulls to spread or pre-stage idle cars before the next wave strikes.\n\nSLA: Max Wait < 95s | Avg Wait < 38s | 0 Abandoned.",
		"core_problem": "Batching, pre-staging, and queue smoothing",
		"floors": 18, "cars": 4, "duration_sec": 300.0, "base_seed": 2404,
		"car_max_speed_mps": 4.6, "car_accel_mps2": 1.4,
		"sla_max_wait_sec": 95.0, "sla_avg_wait_sec": 38.0, "pax_patience_sec": 115.0,
		"traffic_profile": "step_waves", "base_pax_rate_per_min": 22.0,
		"bench_avg_wait": Vector2(26.0, 8.0), "bench_max_wait": Vector2(70.0, 19.0), "bench_energy_kwh": Vector2(2.5, 0.65),
	}))

	# =========================================================================
	# ACT 3 — REAL-WORLD SYSTEMS & CONSTRAINTS
	# =========================================================================
	list.append(_make_contract({
		"id": "3-1", "act": 3, "index_in_act": 1,
		"title": "St. Jude General", "building_type": "Hospital",
		"memo_from": "chief.eng@stjude-med.local",
		"memo_subject": "CONTRACT 3-1: CODE BLUE EMERGENCY LOCKOUTS",
		"memo_body": "Hospital lifts handle normal visitor traffic PLUS unpredictable CODE BLUE trauma lockouts that immediately seize 1 car for emergency transport.\n\nYour controller must detect unavailable cars (`car.isAvailable`) and gracefully rebalance remaining shafts.\n\nSLA: Max Wait < 95s | Avg Wait < 36s | 0 Abandoned.",
		"core_problem": "Dynamic reallocation under sudden capacity loss",
		"floors": 15, "cars": 4, "duration_sec": 300.0, "base_seed": 3101,
		"car_max_speed_mps": 4.2, "car_accel_mps2": 1.3,
		"code_blue_times": [
			{"start": 55.0, "duration": 38.0, "target_floor": 12},
			{"start": 165.0, "duration": 42.0, "target_floor": 9},
		],
		"sla_max_wait_sec": 95.0, "sla_avg_wait_sec": 36.0, "pax_patience_sec": 115.0,
		"traffic_profile": "hospital", "base_pax_rate_per_min": 16.5,
		"bench_avg_wait": Vector2(25.0, 7.5), "bench_max_wait": Vector2(68.0, 18.0), "bench_energy_kwh": Vector2(2.2, 0.55),
	}))

	list.append(_make_contract({
		"id": "3-2", "act": 3, "index_in_act": 2,
		"title": "Sky Lobby", "building_type": "Supertall Tower",
		"memo_from": "vertical.sys@stratos-40.local",
		"memo_subject": "CONTRACT 3-2: HUB-AND-SPOKE SKY LOBBY (F20)",
		"memo_body": "Cars A & B are high-speed Express Shuttles running strictly between Floor 1 and the Floor 20 Sky Lobby. Cars C-F are Local lifts serving Floors 20-40 (plus local riders transfer at F20).\n\nSynchronize express shuttle cadence with upper local banks to prevent Sky Lobby congestion.\n\nSLA: Max Wait < 105s | Avg Wait < 42s | 0 Abandoned.",
		"core_problem": "Multi-stage hub-and-spoke synchronization",
		"floors": 40, "cars": 6, "duration_sec": 320.0, "base_seed": 3202,
		"car_max_speed_mps": 7.5, "car_accel_mps2": 1.6,
		"sky_lobby_floor": 20, "express_car_count": 2,
		"sla_max_wait_sec": 105.0, "sla_avg_wait_sec": 42.0, "pax_patience_sec": 130.0,
		"traffic_profile": "sky_lobby", "base_pax_rate_per_min": 22.0,
		"bench_avg_wait": Vector2(30.0, 9.0), "bench_max_wait": Vector2(78.0, 20.0), "bench_energy_kwh": Vector2(4.6, 1.1),
	}))

	list.append(_make_contract({
		"id": "3-3", "act": 3, "index_in_act": 3,
		"title": "Destination Keypads", "building_type": "Financial HQ",
		"memo_from": "cio@monolith-capital.local",
		"memo_subject": "CONTRACT 3-3: DCS DESTINATION DISPATCH ENABLED",
		"memo_body": "Destination Control System (DCS) keypads are live! Every hall call now exposes `call.targetFloor` BEFORE boarding.\n\nDuring the 08:59 trading-floor burst, group passengers headed to nearby floors into the same car (or use zone bands) to slash intermediate stops.\n\nSLA: Max Wait < 100s | Avg Wait < 38s | 0 Abandoned.",
		"core_problem": "Grouping passengers by destination to cut stops",
		"floors": 32, "cars": 6, "duration_sec": 300.0, "base_seed": 3303,
		"car_max_speed_mps": 6.8, "car_accel_mps2": 1.5,
		"dcs_enabled": true,
		"sla_max_wait_sec": 100.0, "sla_avg_wait_sec": 38.0, "pax_patience_sec": 125.0,
		"traffic_profile": "up_peak_extreme", "base_pax_rate_per_min": 18.0,
		"bench_avg_wait": Vector2(27.0, 8.0), "bench_max_wait": Vector2(72.0, 19.0), "bench_energy_kwh": Vector2(4.2, 1.0),
	}))

	list.append(_make_contract({
		"id": "3-4", "act": 3, "index_in_act": 4,
		"title": "Brownout Protocol", "building_type": "Old High-Rise",
		"memo_from": "grid.ops@edison-plaza.local",
		"memo_subject": "CONTRACT 3-4: 2-MOTOR SIMULTANEOUS POWER CAP",
		"memo_body": "Our aging substation trips the main breaker if more than 2 traction motors accelerate simultaneously. A hardware interlock holds additional cars at zero speed until a power slot opens.\n\nAvoid frantic empty-car repositioning and stagger departures to keep flow moving.\n\nSLA: Max Wait < 105s | Avg Wait < 42s | 0 Abandoned.",
		"core_problem": "Power scheduling & staggered departures",
		"floors": 22, "cars": 4, "duration_sec": 300.0, "base_seed": 3404,
		"car_max_speed_mps": 4.8, "car_accel_mps2": 1.3,
		"power_cap_motors": 2,
		"sla_max_wait_sec": 105.0, "sla_avg_wait_sec": 42.0, "pax_patience_sec": 130.0,
		"traffic_profile": "steady_heavy", "base_pax_rate_per_min": 20.0,
		"bench_avg_wait": Vector2(30.0, 9.0), "bench_max_wait": Vector2(78.0, 21.0), "bench_energy_kwh": Vector2(2.6, 0.7),
	}))

	# =========================================================================
	# ACT 4 — FAULT TOLERANCE & CAPSTONE
	# =========================================================================
	list.append(_make_contract({
		"id": "4-1", "act": 4, "index_in_act": 1,
		"title": "Maintenance Window", "building_type": "Metro Plaza",
		"memo_from": "maint@metro-plaza.local",
		"memo_subject": "CONTRACT 4-1: MID-DAY SHAFT #3 OUTAGE",
		"memo_body": "Car C (Shaft #3) goes OFFLINE for cable inspection right as mid-day traffic surges. Static assignments referencing Car C will stall calls.\n\nEnsure failover dispatch redistributes load seamlessly across active shafts.\n\nSLA: Max Wait < 105s | Avg Wait < 40s | 0 Abandoned.",
		"core_problem": "Graceful degradation & fault tolerance",
		"floors": 28, "cars": 5, "duration_sec": 320.0, "base_seed": 4101,
		"car_max_speed_mps": 6.0, "car_accel_mps2": 1.5,
		"maintenance_events": [
			{"car_index": 2, "start": 80.0, "duration": 110.0},
		],
		"sla_max_wait_sec": 105.0, "sla_avg_wait_sec": 40.0, "pax_patience_sec": 130.0,
		"traffic_profile": "midday_surge", "base_pax_rate_per_min": 15.0,
		"bench_avg_wait": Vector2(29.0, 8.5), "bench_max_wait": Vector2(76.0, 20.0), "bench_energy_kwh": Vector2(3.6, 0.9),
	}))

	list.append(_make_contract({
		"id": "4-2", "act": 4, "index_in_act": 2,
		"title": "Adversarial Crowd", "building_type": "Convention Hall",
		"memo_from": "events@expo-center.local",
		"memo_subject": "CONTRACT 4-2: DUAL-BUTTON PRESSERS & IMPATIENT CROWD",
		"memo_body": "Convention attendees impatiently mash BOTH UP and DOWN hall buttons—creating phantom ghost calls—and abandon queues after just 55 seconds!\n\nFast directional turnover and tight anti-starvation are mandatory to keep abandonments within SLA.\n\nSLA: Max Wait < 55s | Avg Wait < 26s | Max Abandoned <= 2.",
		"core_problem": "Ghost-call mitigation & abandonment modeling",
		"floors": 16, "cars": 4, "duration_sec": 280.0, "base_seed": 4202,
		"car_max_speed_mps": 4.8, "car_accel_mps2": 1.5,
		"adversarial_dual_press_prob": 0.45,
		"sla_max_wait_sec": 55.0, "sla_avg_wait_sec": 26.0, "sla_max_abandoned": 2, "pax_patience_sec": 55.0,
		"traffic_profile": "convention", "base_pax_rate_per_min": 24.0,
		"bench_avg_wait": Vector2(19.0, 5.5), "bench_max_wait": Vector2(46.0, 10.0), "bench_energy_kwh": Vector2(2.4, 0.65),
	}))

	list.append(_make_contract({
		"id": "4-3", "act": 4, "index_in_act": 3,
		"title": "24-Hour Stress", "building_type": "Airport Hotel",
		"memo_from": "ops@skyway-international.local",
		"memo_subject": "CONTRACT 4-3: FULL DIURNAL REGIME SHIFT",
		"memo_body": "A compressed 24-hour cycle: early morning down-peak checkouts, midday housekeeping inter-floor hops, evening up-peak flight arrivals, and late-night quiet lulls.\n\nUse the 3-Block Time-of-Day Scheduler in Mode 1 or adaptive clock logic in Mode 2.\n\nSLA: Max Wait < 105s | Avg Wait < 40s | 0 Abandoned.",
		"core_problem": "Adaptive state machines & regime detection",
		"floors": 30, "cars": 6, "duration_sec": 360.0, "base_seed": 4303,
		"car_max_speed_mps": 6.4, "car_accel_mps2": 1.5,
		"sla_max_wait_sec": 105.0, "sla_avg_wait_sec": 40.0, "pax_patience_sec": 130.0,
		"traffic_profile": "diurnal_24h", "base_pax_rate_per_min": 18.0,
		"bench_avg_wait": Vector2(28.0, 8.5), "bench_max_wait": Vector2(74.0, 20.0), "bench_energy_kwh": Vector2(4.4, 1.1),
	}))

	list.append(_make_contract({
		"id": "4-4", "act": 4, "index_in_act": 4,
		"title": "The Spire", "building_type": "Megatall Benchmark",
		"memo_from": "director@apex-spire.local",
		"memo_subject": "CONTRACT 4-4: CAPSTONE — 60-FLOOR MEGATALL SPIRE",
		"memo_body": "The ultimate Vertical Transportation Systems benchmark: 60 floors, 10 shafts (3 Express Shuttles to Floor 30 Sky Lobby + 7 Local high-speed shafts), DCS keypads enabled, Floor 60 VIP Penthouse, and multi-wave surge storms.\n\nSynthesize everything you have mastered.\n\nSLA: Max Wait < 120s | VIP Wait < 45s | Avg Wait < 48s | Max Abandoned <= 2.",
		"core_problem": "Capstone synthesis of all scheduling concepts",
		"floors": 60, "cars": 10, "duration_sec": 360.0, "base_seed": 4404,
		"car_max_speed_mps": 11.5, "car_accel_mps2": 2.0,
		"sky_lobby_floor": 30, "express_car_count": 3,
		"dcs_enabled": true, "vip_floor": 60, "sla_vip_max_wait_sec": 50.0,
		"sla_max_wait_sec": 120.0, "sla_avg_wait_sec": 48.0, "sla_max_abandoned": 2, "pax_patience_sec": 145.0,
		"traffic_profile": "spire_capstone", "base_pax_rate_per_min": 19.5,
		"bench_avg_wait": Vector2(34.0, 10.0), "bench_max_wait": Vector2(92.0, 22.0), "bench_energy_kwh": Vector2(9.2, 2.4),
	}))

	return list


static func get_contract_by_id(level_id: String) -> LevelConfig:
	for c in get_all_contracts():
		if c.id == level_id:
			return c
	return get_all_contracts()[0]


static func _make_contract(d: Dictionary) -> LevelConfig:
	var c := LevelConfig.new()
	for k in d.keys():
		if k in c:
			c.set(k, d[k])
	return c
