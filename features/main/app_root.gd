class_name AppRoot
extends Control

## Root container managing the global Zachtronics terminal Theme
## and clean transitions between StartMenu and TerminalShell.

var _start_menu: StartMenu
var _terminal_shell: TerminalShell


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = ThemeFactory.build_terminal_theme()

	_start_menu = StartMenu.new()
	_start_menu.name = "StartMenu"
	_start_menu.launch_contract.connect(_on_launch_contract)
	_start_menu.import_payload_received.connect(_on_import_from_menu)
	add_child(_start_menu)

	_terminal_shell = TerminalShell.new()
	_terminal_shell.name = "TerminalShell"
	_terminal_shell.visible = false
	_terminal_shell.return_to_inbox.connect(_on_return_to_inbox)
	_terminal_shell.load_next_contract.connect(_on_load_next_contract)
	add_child(_terminal_shell)


func _on_launch_contract(cfg: LevelConfig, mode: int) -> void:
	_start_menu.visible = false
	_terminal_shell.visible = true
	_terminal_shell.open_contract(cfg, mode, 0)


func _on_import_from_menu(payload: Dictionary) -> void:
	_start_menu.visible = false
	_terminal_shell.visible = true
	var fallback := CampaignCatalog.get_contract_by_id("1-1")
	_terminal_shell.open_contract(fallback, SimulationEngine.PlayMode.LAYMAN, 0)
	_terminal_shell.apply_imported_payload(payload)


func _on_return_to_inbox() -> void:
	_terminal_shell.visible = false
	_start_menu.visible = true
	_start_menu.refresh_progress()


func _on_load_next_contract(next_id: String, mode: int) -> void:
	var cfg := CampaignCatalog.get_contract_by_id(next_id)
	_terminal_shell.open_contract(cfg, mode, 0)
