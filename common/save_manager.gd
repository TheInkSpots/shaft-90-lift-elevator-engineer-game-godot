class_name SaveManager
extends RefCounted

## Handles persistent storage in user://shaft90_save.cfg (4 solution slots per contract,
## best Pareto metrics per mode, completion flags) and Base64 share string encoding.

const SAVE_PATH := "user://shaft90_save.cfg"
const NUM_SLOTS := 4


static func load_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		return ConfigFile.new()
	return cfg


static func save_config(cfg: ConfigFile) -> int:
	return cfg.save(SAVE_PATH)


static func save_slot(
	level_id: String,
	slot_idx: int,
	mode: int,
	policy_dict: Dictionary,
	code_text: String,
	slot_label: String = ""
) -> void:
	var cfg := load_config()
	var section := "slot_%s_%d" % [level_id, clampi(slot_idx, 0, NUM_SLOTS - 1)]
	cfg.set_value(section, "mode", mode)
	cfg.set_value(section, "policy", policy_dict)
	cfg.set_value(section, "code", code_text)
	cfg.set_value(section, "label", slot_label)
	save_config(cfg)


static func load_slot(level_id: String, slot_idx: int) -> Dictionary:
	var cfg := load_config()
	var section := "slot_%s_%d" % [level_id, clampi(slot_idx, 0, NUM_SLOTS - 1)]
	if not cfg.has_section(section):
		return {}
	return {
		"mode": int(cfg.get_value(section, "mode", 0)),
		"policy": cfg.get_value(section, "policy", {}),
		"code": str(cfg.get_value(section, "code", "")),
		"label": str(cfg.get_value(section, "label", "")),
	}


static func record_completion(
	level_id: String,
	mode: int,
	avg_wait: float,
	max_wait: float,
	energy_kwh: float
) -> void:
	var cfg := load_config()
	var section := "progress_%s_m%d" % [level_id, mode]
	cfg.set_value(section, "cleared", true)
	var prev_avg := float(cfg.get_value(section, "best_avg_wait", 99999.0))
	var prev_max := float(cfg.get_value(section, "best_max_wait", 99999.0))
	var prev_energy := float(cfg.get_value(section, "best_energy", 99999.0))
	cfg.set_value(section, "best_avg_wait", minf(prev_avg, avg_wait))
	cfg.set_value(section, "best_max_wait", minf(prev_max, max_wait))
	cfg.set_value(section, "best_energy", minf(prev_energy, energy_kwh))
	save_config(cfg)


static func get_progress(level_id: String, mode: int) -> Dictionary:
	var cfg := load_config()
	var section := "progress_%s_m%d" % [level_id, mode]
	if not cfg.has_section(section):
		return {"cleared": false}
	return {
		"cleared": bool(cfg.get_value(section, "cleared", false)),
		"best_avg_wait": float(cfg.get_value(section, "best_avg_wait", 0.0)),
		"best_max_wait": float(cfg.get_value(section, "best_max_wait", 0.0)),
		"best_energy": float(cfg.get_value(section, "best_energy", 0.0)),
	}


static func encode_share_payload(payload: Dictionary) -> String:
	var json_str := JSON.stringify(payload)
	var bytes := json_str.to_utf8_buffer()
	var b64 := Marshalls.raw_to_base64(bytes)
	return "SHAFT90:" + b64


static func decode_share_payload(token: String) -> Dictionary:
	var trimmed := token.strip_edges()
	if trimmed.begins_with("SHAFT90:"):
		trimmed = trimmed.substr(8)
	elif trimmed.contains("#shaft90="):
		var parts := trimmed.split("#shaft90=")
		if parts.size() > 1:
			trimmed = parts[1].strip_edges()
	if trimmed.is_empty():
		return {}
	var bytes := Marshalls.base64_to_raw(trimmed)
	if bytes.is_empty():
		return {}
	var text := bytes.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}
