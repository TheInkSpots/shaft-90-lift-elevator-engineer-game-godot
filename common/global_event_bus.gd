class_name GlobalEventBusNode
extends Node

## Lean global signal bus for cross-screen lifecycle events (< 15 signals).
signal contract_selected(level_id: String, mode: int)
signal return_to_menu_requested()
signal mode_changed(new_mode: int)
signal solution_saved(level_id: String, slot_index: int)
signal verification_completed(level_id: String, passed: bool, summary: Dictionary)
signal sfx_requested(sfx_name: StringName)
signal custom_level_launched(config: Resource)
