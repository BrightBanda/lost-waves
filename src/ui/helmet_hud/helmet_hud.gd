## Diagetic suit telemetry. Reads the player's SuitComponent and HealthComponent
## through the `player_suit` / `player_health` groups and renders bars, values
## and the combined warning line. Presentation only.
##
## See docs/SUIT_HEALTH.md.
class_name HelmetHUD
extends Control

@export var start_visible: bool = true

var suit: SuitComponent
var health: HealthComponent

var _rows: Dictionary = {}
var _radio_network
var _player: Player

@onready var _panel: PanelContainer = $Panel
@onready var _title: Label = $Panel/Margin/VBox/Header/Title
@onready var _model: Label = $Panel/Margin/VBox/Header/Model
@onready var _grid: GridContainer = $Panel/Margin/VBox/Grid
@onready var _status: Label = $Panel/Margin/VBox/Status


func _ready() -> void:
	visible = start_visible
	_panel.add_theme_stylebox_override("panel", UITheme.panel_style())
	UITheme.apply_title(_title)
	UITheme.apply_small(_model)
	UITheme.apply_status(_status)
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 4)
	_build_rows()
	_bind()


func _process(_delta: float) -> void:
	if suit == null or health == null:
		_bind()


## Current formatted value for a row key (oxygen, temperature, contamination,
## integrity, health). Used by tests.
func get_value_text(key: String) -> String:
	if not _rows.has(key):
		return ""
	return (_rows[key]["value"] as Label).text


func get_status_text() -> String:
	return _status.text


func has_row(key: String) -> bool:
	return _rows.has(key)


func _build_rows() -> void:
	_add_row("oxygen", "OXYGEN", 100.0)
	_add_row("temperature", "TEMP", 60.0)
	_add_row("contamination", "CONTAM", 100.0)
	_add_row("integrity", "INTEGRITY", 100.0)
	_add_row("health", "HEALTH", 100.0)
	_add_row("signal", "SIGNAL", 100.0)


func _add_row(key: String, label_text: String, maximum: float) -> void:
	var name_label := Label.new()
	name_label.text = label_text
	name_label.custom_minimum_size = Vector2(70, 0)
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_child(name_label)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = maximum
	bar.value = maximum
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(120, 7)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _bar_background())
	bar.add_theme_stylebox_override("fill", _bar_fill(UITheme.AMBER))
	_grid.add_child(bar)

	var value_label := Label.new()
	value_label.text = "%d%%" % int(maximum)
	value_label.custom_minimum_size = Vector2(52, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 10)
	value_label.add_theme_color_override("font_color", UITheme.TEXT)
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_child(value_label)

	_rows[key] = {"bar": bar, "value": value_label}


func _bind() -> void:
	var suit_node := get_tree().get_first_node_in_group("player_suit")
	if suit_node is SuitComponent:
		if suit != suit_node:
			suit = suit_node
			if not suit.suit_changed.is_connected(_refresh):
				suit.suit_changed.connect(_refresh)
			if not suit.warnings_changed.is_connected(_on_warnings_changed):
				suit.warnings_changed.connect(_on_warnings_changed)

	var health_node := get_tree().get_first_node_in_group("player_health")
	if health_node is HealthComponent:
		if health != health_node:
			health = health_node
			if not health.health_changed.is_connected(_on_health_changed):
				health.health_changed.connect(_on_health_changed)
			if not health.died.is_connected(_refresh):
				health.died.connect(_refresh)

	# Radio network and player for signal
	if _radio_network == null:
		_radio_network = RadioNetworkSystem
	var player_node := get_tree().get_first_node_in_group("players")
	if player_node is Player:
		_player = player_node

	_refresh()


func _refresh() -> void:
	if suit != null and suit.definition != null:
		var def := suit.definition
		_set_row(
			"oxygen",
			suit.oxygen,
			def.max_oxygen,
			"%d%%" % roundi(_percent(suit.oxygen, def.max_oxygen)),
			_oxygen_severity()
		)
		_set_row(
			"temperature",
			suit.temperature,
			60.0,
			"%d C" % roundi(suit.temperature),
			_temperature_severity()
		)
		_set_row(
			"contamination",
			suit.contamination,
			def.max_contamination,
			"%d%%" % roundi(_percent(suit.contamination, def.max_contamination)),
			_contamination_severity()
		)
		_set_row(
			"integrity",
			suit.integrity,
			def.max_integrity,
			"%d%%" % roundi(_percent(suit.integrity, def.max_integrity)),
			_integrity_severity()
		)

	if health != null:
		_set_row(
			"health",
			health.health,
			health.max_health,
			"%d%%" % roundi(_percent(health.health, health.max_health)),
			_health_severity()
		)

	# Signal strength
	if _radio_network != null and _player != null:
		var signal_dict = _radio_network.get_signal_at(_player.global_position)
		var strength = signal_dict.strength
		var strength_pct = roundi(strength * 100.0)
		var station_id = signal_dict.station_id
		var text = "%d%%" % strength_pct
		if station_id != "":
			text += "  %s" % station_id
		_set_row("signal", strength * 100.0, 100.0, text, _signal_severity(strength))

	_update_status()


func _set_row(
	key: String,
	value: float,
	maximum: float,
	text: String,
	severity: int
) -> void:
	if not _rows.has(key):
		return
	var bar := _rows[key]["bar"] as ProgressBar
	bar.max_value = maximum
	bar.value = clampf(value, 0.0, maximum)

	var value_label := _rows[key]["value"] as Label
	value_label.text = text
	var color := _severity_color(severity)
	value_label.add_theme_color_override("font_color", color)
	bar.add_theme_stylebox_override("fill", _bar_fill(color))


func _update_status() -> void:
	var warnings: Array[String] = []
	var worst := 0

	if suit != null:
		warnings.append_array(suit.get_warnings())
		if suit.is_critical():
			worst = 2
		elif not warnings.is_empty():
			worst = 1

	if health != null:
		if health.is_dead:
			warnings.append("VITAL SIGNS LOST")
			worst = 2
		elif health.health <= health.max_health * 0.25:
			warnings.append("HEALTH CRITICAL")
			worst = 2
		elif health.health <= health.max_health * 0.5:
			warnings.append("HEALTH LOW")
			worst = maxi(worst, 1)

	# Signal warnings
	if _radio_network != null and _player != null:
		var signal_dict = _radio_network.get_signal_at(_player.global_position)
		var strength = signal_dict.strength
		if strength <= 0.0:
			warnings.append("SIGNAL LOST")
			worst = 2
		elif strength < 0.3:
			warnings.append("SIGNAL WEAK")
			worst = maxi(worst, 1)

	if warnings.is_empty():
		_status.text = "SYSTEMS NOMINAL"
		_status.add_theme_color_override("font_color", _severity_color(0))
	else:
		_status.text = "  |  ".join(warnings)
		_status.add_theme_color_override("font_color", _severity_color(worst))


func _oxygen_severity() -> int:
	if suit == null or suit.definition == null:
		return 0
	if suit.oxygen <= 0.0:
		return 2
	if suit.oxygen <= suit.definition.low_oxygen_threshold:
		return 1
	return 0


func _temperature_severity() -> int:
	if suit == null or suit.definition == null:
		return 0
	if suit.temperature >= suit.definition.heat_damage_threshold:
		return 2
	if suit.temperature > suit.definition.max_safe_temperature:
		return 1
	return 0


func _contamination_severity() -> int:
	if suit == null or suit.definition == null:
		return 0
	if suit.contamination >= suit.definition.max_contamination:
		return 2
	if suit.contamination >= suit.definition.contamination_warning_threshold:
		return 1
	return 0


func _integrity_severity() -> int:
	if suit == null or suit.definition == null:
		return 0
	if suit.integrity <= 0.0:
		return 2
	if suit.integrity <= suit.definition.integrity_warning_threshold:
		return 1
	return 0


func _health_severity() -> int:
	if health == null:
		return 0
	if health.is_dead or health.health <= health.max_health * 0.25:
		return 2
	if health.health <= health.max_health * 0.5:
		return 1
	return 0


func _signal_severity(strength: float) -> int:
	if strength <= 0.0:
		return 2  # No signal
	if strength < 0.3:
		return 1  # Weak signal
	return 0  # Good signal


func _severity_color(severity: int) -> Color:
	match severity:
		2:
			return UITheme.DANGER
		1:
			return Color(0.95, 0.58, 0.24)
		_:
			return UITheme.AMBER


func _percent(value: float, maximum: float) -> float:
	if maximum <= 0.0:
		return 0.0
	return clampf(value / maximum * 100.0, 0.0, 100.0)


func _bar_background() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.1, 0.075, 0.95)
	style.set_corner_radius_all(3)
	return style


func _bar_fill(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	return style


func _on_health_changed(_current: float, _maximum: float) -> void:
	_refresh()


func _on_warnings_changed(_warnings: Array) -> void:
	_refresh()
