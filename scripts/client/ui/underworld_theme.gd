class_name UnderworldTheme
extends RefCounted
## Official 1929 GAME ST. — THE UNDERWORLD UI theme helper.
## Palette: deep black, concrete gray, crisp white, restrained electric gold/amber.

const COLOR_BG := Color(0.043, 0.043, 0.051, 1.0) # #0B0B0D deep black
const COLOR_PANEL := Color(0.141, 0.153, 0.173, 0.96) # #24272C concrete panel
const COLOR_PANEL_ALT := Color(0.169, 0.180, 0.200, 1.0) # #2B2E33 concrete gray
const COLOR_BORDER := Color(0.243, 0.263, 0.294, 1.0) # #3E434B steel border
const COLOR_TEXT := Color(0.957, 0.957, 0.941, 1.0) # #F4F4F0 crisp white
const COLOR_MUTED := Color(0.678, 0.698, 0.729, 1.0) # #ADB2BA muted concrete
const COLOR_GOLD := Color(0.878, 0.659, 0.180, 1.0) # #E0A82E electric gold/amber
const COLOR_GOLD_DIM := Color(0.560, 0.420, 0.115, 1.0)
const COLOR_ERROR := Color(0.878, 0.310, 0.310, 1.0)
const COLOR_SUCCESS := Color(0.320, 0.760, 0.480, 1.0)


static func _make_box(bg: Color, border: Color, border_w: int = 1, radius: int = 3, pad_h: int = 12, pad_v: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 15

	var panel_sb := _make_box(COLOR_PANEL, COLOR_BORDER, 1, 4, 20, 18)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)

	var btn_normal := _make_box(COLOR_PANEL_ALT, COLOR_BORDER, 1, 3, 14, 9)
	var btn_hover := _make_box(Color(0.21, 0.225, 0.25, 1.0), COLOR_GOLD_DIM, 1, 3, 14, 9)
	var btn_pressed := _make_box(Color(0.11, 0.12, 0.14, 1.0), COLOR_GOLD, 1, 3, 14, 9)
	var btn_disabled := _make_box(Color(0.10, 0.11, 0.12, 0.8), Color(0.18, 0.19, 0.21, 1.0), 1, 3, 14, 9)

	for cls_name: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", cls_name, btn_normal)
		theme.set_stylebox("hover", cls_name, btn_hover)
		theme.set_stylebox("pressed", cls_name, btn_pressed)
		theme.set_stylebox("focus", cls_name, btn_hover)
		theme.set_stylebox("disabled", cls_name, btn_disabled)
		theme.set_color("font_color", cls_name, COLOR_TEXT)
		theme.set_color("font_hover_color", cls_name, COLOR_GOLD)
		theme.set_color("font_pressed_color", cls_name, COLOR_GOLD)
		theme.set_color("font_disabled_color", cls_name, COLOR_MUTED)

	var input_normal := _make_box(Color(0.075, 0.080, 0.095, 1.0), COLOR_BORDER, 1, 3, 10, 8)
	var input_focus := _make_box(Color(0.075, 0.080, 0.095, 1.0), COLOR_GOLD, 1, 3, 10, 8)
	theme.set_stylebox("normal", "LineEdit", input_normal)
	theme.set_stylebox("focus", "LineEdit", input_focus)
	theme.set_color("font_color", "LineEdit", COLOR_TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", COLOR_MUTED)

	var list_bg := _make_box(Color(0.082, 0.088, 0.102, 1.0), COLOR_BORDER, 1, 3, 8, 8)
	var list_sel := _make_box(Color(0.24, 0.19, 0.08, 0.9), COLOR_GOLD, 1, 2, 8, 6)
	theme.set_stylebox("panel", "ItemList", list_bg)
	theme.set_stylebox("selected", "ItemList", list_sel)
	theme.set_stylebox("selected_focus", "ItemList", list_sel)
	theme.set_color("font_color", "ItemList", COLOR_TEXT)
	theme.set_color("font_selected_color", "ItemList", COLOR_GOLD)

	theme.set_color("font_color", "Label", COLOR_TEXT)
	return theme


static func style_primary_button(btn: Button) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", _make_box(Color(0.22, 0.165, 0.055, 1.0), COLOR_GOLD, 1, 3, 16, 10))
	btn.add_theme_stylebox_override("hover", _make_box(Color(0.30, 0.225, 0.070, 1.0), COLOR_GOLD, 2, 3, 16, 10))
	btn.add_theme_stylebox_override("pressed", _make_box(Color(0.16, 0.120, 0.040, 1.0), COLOR_GOLD, 2, 3, 16, 10))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.65, 1.0))
