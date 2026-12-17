class_name ThemeFactory
extends RefCounted

## Builds the diegetic 1990s Zachtronics SHENZHEN I/O / Building Management Terminal theme.
## Palette: Industrial Slate + Phosphor Amber + CRT Teal + Warm Schematic Cream.

const COL_BG_DARK := Color("#16191d")
const COL_BG_PANEL := Color("#1f242b")
const COL_BG_INSET := Color("#121519")
const COL_BG_ELEVATED := Color("#2a313b")
const COL_BORDER := Color("#3d4754")
const COL_BORDER_BRIGHT := Color("#5b6a7d")
const COL_AMBER := Color("#f0a830")
const COL_AMBER_DIM := Color("#9a6a1c")
const COL_TEAL := Color("#4ecdc4")
const COL_GREEN := Color("#5cd67d")
const COL_RED := Color("#e85d5d")
const COL_TEXT := Color("#dde3ea")
const COL_TEXT_DIM := Color("#8b97a6")
const COL_PAPER := Color("#d8d3c4")
const COL_PAPER_INK := Color("#1f2328")


static func build_terminal_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 13

	# Global colors
	theme.set_color("font_color", "Label", COL_TEXT)
	theme.set_color("font_color", "RichTextLabel", COL_TEXT)
	theme.set_color("default_color", "RichTextLabel", COL_TEXT)

	# Panel & PanelContainer
	var panel_sb := _flat_box(COL_BG_PANEL, COL_BORDER, 1, 2, 8, 6)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)
	theme.set_stylebox("panel", "Panel", panel_sb)

	# Buttons (tactile 1990s bevel)
	var btn_normal := _flat_box(COL_BG_ELEVATED, COL_BORDER, 1, 2, 10, 5)
	btn_normal.border_width_bottom = 2
	var btn_hover := _flat_box(Color("#353f4c"), COL_AMBER, 1, 2, 10, 5)
	btn_hover.border_width_bottom = 2
	var btn_pressed := _flat_box(Color("#2a2417"), COL_AMBER, 2, 2, 10, 5)
	var btn_disabled := _flat_box(Color("#1c2026"), Color("#2c323b"), 1, 2, 10, 5)
	var btn_focus := _flat_box(Color(0, 0, 0, 0), COL_AMBER, 2, 2, 0, 0)

	for cls in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", cls, btn_normal)
		theme.set_stylebox("hover", cls, btn_hover)
		theme.set_stylebox("pressed", cls, btn_pressed)
		theme.set_stylebox("disabled", cls, btn_disabled)
		theme.set_stylebox("focus", cls, btn_focus)
		theme.set_color("font_color", cls, COL_TEXT)
		theme.set_color("font_hover_color", cls, Color("#ffffff"))
		theme.set_color("font_pressed_color", cls, COL_AMBER)
		theme.set_color("font_disabled_color", cls, Color("#57616e"))

	# CheckButton / CheckBox
	theme.set_color("font_color", "CheckButton", COL_TEXT)
	theme.set_color("font_pressed_color", "CheckButton", COL_AMBER)
	theme.set_color("font_color", "CheckBox", COL_TEXT)
	theme.set_color("font_pressed_color", "CheckBox", COL_AMBER)

	# TabContainer / TabBar
	var tab_panel := _flat_box(COL_BG_PANEL, COL_BORDER, 1, 0, 8, 8)
	var tab_unselected := _flat_box(COL_BG_INSET, COL_BORDER, 1, 0, 12, 6)
	var tab_selected := _flat_box(COL_BG_PANEL, COL_AMBER, 1, 0, 12, 6)
	tab_selected.border_width_top = 2
	tab_selected.border_width_bottom = 0
	var tab_hover := _flat_box(COL_BG_ELEVATED, COL_BORDER_BRIGHT, 1, 0, 12, 6)

	theme.set_stylebox("panel", "TabContainer", tab_panel)
	theme.set_stylebox("tab_unselected", "TabContainer", tab_unselected)
	theme.set_stylebox("tab_selected", "TabContainer", tab_selected)
	theme.set_stylebox("tab_hovered", "TabContainer", tab_hover)
	theme.set_color("font_selected_color", "TabContainer", COL_AMBER)
	theme.set_color("font_unselected_color", "TabContainer", COL_TEXT_DIM)
	theme.set_color("font_hovered_color", "TabContainer", COL_TEXT)

	# LineEdit / TextEdit / CodeEdit
	var edit_normal := _flat_box(COL_BG_INSET, COL_BORDER, 1, 2, 8, 6)
	var edit_focus := _flat_box(COL_BG_INSET, COL_AMBER, 1, 2, 8, 6)
	for cls in ["LineEdit", "TextEdit", "CodeEdit"]:
		theme.set_stylebox("normal", cls, edit_normal)
		theme.set_stylebox("focus", cls, edit_focus)
		theme.set_stylebox("read_only", cls, edit_normal)
		theme.set_color("font_color", cls, COL_TEXT)
		theme.set_color("caret_color", cls, COL_AMBER)
		theme.set_color("selection_color", cls, Color(0.94, 0.66, 0.19, 0.28))

	theme.set_color("background_color", "CodeEdit", COL_BG_INSET)
	theme.set_color("current_line_color", "CodeEdit", Color(0.94, 0.66, 0.19, 0.08))
	theme.set_color("line_number_color", "CodeEdit", Color("#5c6878"))

	# Sliders
	var slider_bg := _flat_box(COL_BG_INSET, COL_BORDER, 1, 2, 0, 3)
	var slider_fill := _flat_box(COL_AMBER_DIM, COL_AMBER, 1, 2, 0, 3)
	theme.set_stylebox("slider", "HSlider", slider_bg)
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	# ProgressBar
	var prog_bg := _flat_box(COL_BG_INSET, COL_BORDER, 1, 2, 0, 0)
	var prog_fill := _flat_box(COL_AMBER, COL_AMBER, 0, 2, 0, 0)
	theme.set_stylebox("background", "ProgressBar", prog_bg)
	theme.set_stylebox("fill", "ProgressBar", prog_fill)

	# Separators
	var hsep := StyleBoxLine.new()
	hsep.color = COL_BORDER
	hsep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", hsep)
	var vsep := StyleBoxLine.new()
	vsep.color = COL_BORDER
	vsep.thickness = 1
	vsep.vertical = true
	theme.set_stylebox("separator", "VSeparator", vsep)

	# ScrollBar
	var scroll_grabber := _flat_box(COL_BORDER, COL_BORDER_BRIGHT, 0, 2, 2, 2)
	var scroll_bg := _flat_box(COL_BG_INSET, Color(0, 0, 0, 0), 0, 0, 0, 0)
	for cls in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", cls, scroll_bg)
		theme.set_stylebox("grabber", cls, scroll_grabber)
		theme.set_stylebox("grabber_highlight", cls, _flat_box(COL_AMBER_DIM, COL_AMBER, 0, 2, 2, 2))
		theme.set_stylebox("grabber_pressed", cls, _flat_box(COL_AMBER, COL_AMBER, 0, 2, 2, 2))

	# PopupMenu
	var popup_sb := _flat_box(COL_BG_ELEVATED, COL_AMBER_DIM, 1, 2, 6, 6)
	theme.set_stylebox("panel", "PopupMenu", popup_sb)
	theme.set_color("font_color", "PopupMenu", COL_TEXT)
	theme.set_color("font_hover_color", "PopupMenu", COL_AMBER)

	# Margins & spacing
	theme.set_constant("separation", "VBoxContainer", 6)
	theme.set_constant("separation", "HBoxContainer", 6)

	return theme


static func make_inset_panel_style(border_col: Color = COL_BORDER) -> StyleBoxFlat:
	return _flat_box(COL_BG_INSET, border_col, 1, 2, 8, 6)


static func make_paper_memo_style() -> StyleBoxFlat:
	var sb := _flat_box(COL_PAPER, Color("#8c8676"), 1, 2, 12, 10)
	sb.border_width_left = 4
	sb.border_color = COL_AMBER_DIM
	return sb


static func _flat_box(
	bg: Color,
	border: Color,
	border_w: int,
	radius: int,
	pad_x: int,
	pad_y: int
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb
