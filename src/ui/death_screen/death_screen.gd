## Full-screen death overlay. Shows the cause, pauses the session through
## GameManager and offers a respawn. The overlay itself runs while the tree is
## paused so it can receive the click or key.
##
## See docs/SUIT_HEALTH.md.
class_name DeathScreen
extends Control

@export var start_visible: bool = false

var player: Player
var health: HealthComponent

var _last_damage_source: StringName = &"unknown"

@onready var _panel: PanelContainer = $Center/Panel
@onready var _title: Label = $Center/Panel/Margin/VBox/Title
@onready var _subtitle: Label = $Center/Panel/Margin/VBox/Subtitle
@onready var _cause: Label = $Center/Panel/Margin/VBox/Cause
@onready var _respawn_button: Button = $Center/Panel/Margin/VBox/Respawn
@onready var _hint: Label = $Center/Panel/Margin/VBox/Hint


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = start_visible

	_panel.add_theme_stylebox_override(
		"panel",
		UITheme.panel_style(UITheme.BG_PANEL, UITheme.DANGER, 2)
	)
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", UITheme.DANGER)
	_subtitle.add_theme_font_size_override("font_size", 11)
	_subtitle.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	_cause.add_theme_font_size_override("font_size", 12)
	_cause.add_theme_color_override("font_color", UITheme.AMBER)
	UITheme.apply_small(_hint)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_respawn_button()

	_respawn_button.pressed.connect(respawn)
	EventBus.player_died.connect(_on_player_died)
	_bind_health()


func _process(_delta: float) -> void:
	if health == null:
		_bind_health()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = (
			event.physical_keycode if event.physical_keycode != 0 else event.keycode
		)
		if code == KEY_R:
			respawn()
			get_viewport().set_input_as_handled()


## Restores the player and unpauses the session. Safe to call from the button
## or the R key.
func respawn() -> void:
	if not visible:
		return
	visible = false
	if player == null:
		player = get_tree().get_first_node_in_group("players") as Player
	if player != null:
		player.respawn()
	GameManager.start_game()


func get_cause_text() -> String:
	return _cause.text


func _bind_health() -> void:
	var node := get_tree().get_first_node_in_group("player_health")
	if not node is HealthComponent or node == health:
		return
	health = node
	if not health.damaged.is_connected(_on_damaged):
		health.damaged.connect(_on_damaged)


func _on_damaged(_amount: float, source: StringName) -> void:
	_last_damage_source = source


func _on_player_died(player_node: Node) -> void:
	if visible:
		return
	if player_node is Player:
		player = player_node
	_cause.text = "CAUSE: %s" % _cause_label()
	visible = true
	_respawn_button.grab_focus()


func _cause_label() -> String:
	match _last_damage_source:
		&"suffocation":
			return "OXYGEN DEPLETION"
		&"heat":
			return "THERMAL FAILURE"
		&"contamination":
			return "TOXIC EXPOSURE"
		_:
			return "VITAL FAILURE"


func _style_respawn_button() -> void:
	_respawn_button.add_theme_stylebox_override(
		"normal", _button_style(UITheme.BG_CARD, UITheme.BORDER_BRIGHT, 1)
	)
	_respawn_button.add_theme_stylebox_override(
		"hover", _button_style(Color(0.16, 0.13, 0.09, 1.0), UITheme.AMBER, 1)
	)
	_respawn_button.add_theme_stylebox_override(
		"pressed", _button_style(Color(0.22, 0.17, 0.1, 1.0), UITheme.AMBER, 1)
	)
	_respawn_button.add_theme_stylebox_override(
		"focus", _button_style(Color(0.0, 0.0, 0.0, 0.0), UITheme.AMBER, 2)
	)
	_respawn_button.add_theme_color_override("font_color", UITheme.AMBER)
	_respawn_button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.7))
	_respawn_button.add_theme_color_override("font_pressed_color", Color(1.0, 0.9, 0.7))
	_respawn_button.add_theme_font_size_override("font_size", 14)


func _button_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style
