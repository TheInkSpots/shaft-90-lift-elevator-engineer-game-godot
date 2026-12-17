class_name ShareModal
extends PanelContainer

## Base64 Share & Import Dialog for Mode 1 presets, Mode 2 scripts, and Custom Levels.

signal payload_imported(payload: Dictionary)
signal closed()

var _export_edit: TextEdit
var _import_edit: TextEdit
var _status_lbl: Label


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(580, 340)
	var sb := ThemeFactory.make_inset_panel_style(ThemeFactory.COL_AMBER)
	sb.bg_color = Color("#181d24")
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)

	var hdr := Label.new()
	hdr.text = "SHARE / IMPORT SOLUTION LINK (BASE64 PORTABLE TOKEN)"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	v.add_child(hdr)

	var l1 := Label.new()
	l1.text = "Current Solution Export Token (share in chat, class, or URL hash):"
	v.add_child(l1)

	_export_edit = TextEdit.new()
	_export_edit.editable = false
	_export_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_export_edit.custom_minimum_size = Vector2(0, 72)
	v.add_child(_export_edit)

	var copy_btn := Button.new()
	copy_btn.text = "COPY TOKEN TO CLIPBOARD"
	copy_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_export_edit.text)
		_status_lbl.text = "✓ Copied Base64 token to clipboard!"
		_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
	)
	v.add_child(copy_btn)

	v.add_child(HSeparator.new())

	var l2 := Label.new()
	l2.text = "Import Solution or Custom Level Token:"
	v.add_child(l2)

	_import_edit = TextEdit.new()
	_import_edit.placeholder_text = "Paste SHAFT90:... Base64 string here..."
	_import_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_import_edit.custom_minimum_size = Vector2(0, 72)
	v.add_child(_import_edit)

	_status_lbl = Label.new()
	_status_lbl.text = ""
	v.add_child(_status_lbl)

	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(brow)

	var close_btn := Button.new()
	close_btn.text = "CLOSE"
	close_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	brow.add_child(close_btn)

	var imp_btn := Button.new()
	imp_btn.text = "IMPORT & APPLY"
	imp_btn.add_theme_color_override("font_color", ThemeFactory.COL_TEAL)
	imp_btn.pressed.connect(func() -> void:
		var parsed := SaveManager.decode_share_payload(_import_edit.text)
		if parsed.is_empty():
			_status_lbl.text = "✕ Invalid SHAFT-90 share token."
			_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_RED)
			return
		visible = false
		payload_imported.emit(parsed)
	)
	brow.add_child(imp_btn)


func open_with_payload(payload: Dictionary) -> void:
	_export_edit.text = SaveManager.encode_share_payload(payload)
	_import_edit.text = ""
	_status_lbl.text = ""
	visible = true
