## Shared palette and style helpers for Lost Waves UI panels. Presentation only:
## no gameplay state lives here. See docs/PROJECT_STATE.md for the visual intent.
class_name UITheme
extends RefCounted

const BG_PANEL := Color(0.07, 0.058, 0.045, 0.94)
const BG_CARD := Color(0.105, 0.088, 0.065, 0.96)
const BG_SLOT := Color(0.115, 0.096, 0.072, 0.96)
const BG_EMPTY := Color(0.085, 0.073, 0.056, 0.85)
const BORDER := Color(0.38, 0.3, 0.18, 0.85)
const BORDER_BRIGHT := Color(0.86, 0.62, 0.28, 0.95)
const AMBER := Color(0.96, 0.76, 0.42)
const AMBER_DIM := Color(0.63, 0.53, 0.37)
const TEXT := Color(0.9, 0.86, 0.77)
const TEXT_DIM := Color(0.52, 0.48, 0.39)
const DANGER := Color(0.88, 0.37, 0.26)
const OK := Color(0.72, 0.78, 0.52)


static func panel_style(
	bg: Color = BG_PANEL,
	border: Color = BORDER,
	border_width: int = 1
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(5)
	style.anti_aliasing = true
	return style


static func slot_style(filled: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = BG_SLOT if filled else BG_EMPTY
	style.border_color = BORDER_BRIGHT if filled else BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.anti_aliasing = true
	return style


static func card_style(ready: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = BG_CARD
	style.border_color = BORDER_BRIGHT if ready else BORDER
	style.set_border_width_all(1)
	style.border_width_left = 3 if ready else 2
	style.set_corner_radius_all(4)
	style.anti_aliasing = true
	return style


static func separator_style() -> StyleBoxLine:
	var style := StyleBoxLine.new()
	style.color = Color(BORDER.r, BORDER.g, BORDER.b, 0.65)
	style.thickness = 1
	return style


static func apply_title(label: Label) -> void:
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", AMBER)


static func apply_small(label: Label) -> void:
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", TEXT_DIM)


static func apply_status(label: Label) -> void:
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", DANGER)


static func category_color(category: StringName) -> Color:
	match category:
		&"resource":
			return AMBER
		&"component":
			return Color(0.62, 0.58, 0.44)
		&"consumable":
			return OK
		_:
			return BORDER_BRIGHT
