## Headless suit/health test: validates the survival simulation and health
## component against a standalone model, then checks the player HUD, audio and
## hazard wiring in the test world.
##   godot --headless --path . res://tools/suit_test.tscn
## Exits non-zero on any failed check.
extends Node

const LEVEL := "res://src/levels/test_world.tscn"
const SUIT_DEF := preload("res://src/data/suit/default_suit.tres")
const SETTLE_FRAMES := 20
const HAZARD_POS := Vector3(6.0, 0.1, 0.0)
const SAFE_POS := Vector3(0.0, 0.1, 0.0)

var _level: Node3D
var _player: Player
var _hud: HelmetHUD
var _death_screen: DeathScreen
var _hazard: HazardBase
var _stage: int = 0
var _wait: int = SETTLE_FRAMES
var _failures: Array[String] = []
var _contamination_after_exit: float = 0.0

var _model_health: HealthComponent
var _model_suit: SuitComponent
var _died_count: int = 0
var _warning_events: int = 0
var _player_died_events: int = 0


func _ready() -> void:
	_run_model_tests()

	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	add_child(_level)
	_player = _level.get_node_or_null("Player") as Player
	_hud = _level.get_node_or_null("HelmetHUD") as HelmetHUD
	_death_screen = _level.get_node_or_null("DeathScreen") as DeathScreen
	_hazard = _level.get_node_or_null("ToxicSpores") as HazardBase
	if _player == null or _hud == null or _death_screen == null or _hazard == null:
		_fail("test world is missing the Player, HelmetHUD, DeathScreen or ToxicSpores")
		_finish()
		return
	EventBus.player_died.connect(_on_player_died)


func _run_model_tests() -> void:
	_model_health = HealthComponent.new()
	_model_health.max_health = 100.0
	add_child(_model_health)
	_model_health.died.connect(_on_model_died)

	_model_suit = SuitComponent.new()
	_model_suit.definition = SUIT_DEF
	_model_suit.health = _model_health
	_model_suit.auto_update = false
	add_child(_model_suit)
	_model_suit.warnings_changed.connect(_on_model_warnings)

	_check(SUIT_DEF.is_valid(), "default suit definition is valid")
	_check(is_equal_approx(_model_suit.oxygen, 180.0), "suit starts with full oxygen")
	_check(is_equal_approx(_model_suit.temperature, 21.0), "suit starts at normal temperature")
	_check(is_zero_approx(_model_suit.contamination), "suit starts uncontaminated")
	_check(is_equal_approx(_model_suit.integrity, 100.0), "suit starts at full integrity")
	_check(_model_suit.get_warnings().is_empty(), "a fresh suit has no warnings")

	# Exposure helpers clamp into range.
	_model_suit.apply_contamination(30.0)
	_check(is_equal_approx(_model_suit.contamination, 30.0), "contamination is applied")
	_model_suit.apply_heat(10.0)
	_check(is_equal_approx(_model_suit.temperature, 31.0), "heat is applied")
	_model_suit.advance(10.0)
	_check(_model_suit.temperature < 31.0, "the suit begins cooling toward normal")
	_check(_model_suit.temperature > 21.0, "cooling does not overshoot in one step")
	_check(_model_suit.oxygen < 180.0, "advancing drains oxygen")

	_model_suit.reset()
	_model_suit.consume_oxygen(100.0)
	_check(is_equal_approx(_model_suit.oxygen, 80.0), "oxygen can be consumed")
	_model_suit.restore_oxygen(50.0)
	_check(is_equal_approx(_model_suit.oxygen, 130.0), "oxygen can be restored")
	_model_suit.apply_contamination(40.0)
	_model_suit.decontaminate(15.0)
	_check(is_equal_approx(_model_suit.contamination, 25.0), "contamination can be reduced")
	_model_suit.damage_integrity(30.0)
	_model_suit.repair_integrity(20.0)
	_check(is_equal_approx(_model_suit.integrity, 90.0), "integrity can be repaired")

	# Warning bands.
	_model_suit.reset()
	_model_suit.apply_contamination(70.0)
	_check(_model_suit.get_warnings().has("CONTAMINATION HIGH"), "contamination warning appears")
	_model_suit.apply_contamination(30.0)
	_check(
		_model_suit.get_warnings().has("CONTAMINATION CRITICAL"),
		"critical contamination warning appears at the cap"
	)
	_check(_model_suit.is_critical(), "critical contamination marks the suit critical")
	_check(_warning_events > 0, "warnings_changed fired")

	# Oxygen depletion damages health.
	_model_suit.reset()
	_model_health.reset()
	_model_suit.consume_oxygen(999.0)
	_check(is_zero_approx(_model_suit.oxygen), "oxygen bottoms out at zero")
	_model_suit.advance(1.0)
	_check(is_equal_approx(_model_health.health, 96.0), "suffocation deals four damage per second")

	# Heat damages health once the threshold is crossed.
	_model_suit.reset()
	_model_health.reset()
	_model_suit.apply_heat(30.0)
	_check(is_equal_approx(_model_suit.temperature, 51.0), "heat can push the suit past the threshold")
	_model_suit.advance(1.0)
	_check(is_equal_approx(_model_health.health, 95.0), "overheating deals five damage per second")

	# Full contamination damages health.
	_model_suit.reset()
	_model_health.reset()
	_model_suit.apply_contamination(100.0)
	_model_suit.advance(1.0)
	_check(is_equal_approx(_model_health.health, 97.0), "toxins deal three damage per second")

	# Damaged integrity scales incoming suit damage.
	_model_suit.reset()
	_model_health.reset()
	_model_suit.damage_integrity(50.0)
	_model_suit.consume_oxygen(999.0)
	_model_suit.advance(1.0)
	_check(
		is_equal_approx(_model_health.health, 94.0),
		"half integrity increases suffocation damage to six"
	)

	# Health healing, death and reset.
	_model_health.reset()
	_check(is_equal_approx(_model_health.apply_damage(30.0, &"test"), 30.0), "damage reports applied amount")
	_check(is_equal_approx(_model_health.health, 70.0), "damage reduces health")
	_check(is_equal_approx(_model_health.heal(10.0), 10.0), "healing reports restored amount")
	_check(is_equal_approx(_model_health.health, 80.0), "healing restores health")
	_model_health.apply_damage(999.0, &"test")
	_check(_model_health.is_dead, "lethal damage sets the death state")
	_check(_died_count == 1, "died fired once")
	_check(is_zero_approx(_model_health.heal(10.0)), "dead players cannot heal")
	_check(is_zero_approx(_model_health.apply_damage(10.0, &"test")), "dead players ignore damage")
	_model_health.reset()
	_check(not _model_health.is_dead, "reset revives the health component")
	_check(is_equal_approx(_model_health.health, 100.0), "reset restores full health")


func _physics_process(_delta: float) -> void:
	if _player == null or _hud == null or _hazard == null:
		return
	if _wait > 0:
		_wait -= 1
		return

	match _stage:
		0:
			_stage_ready()
		1:
			_stage_inside_hazard()
		2:
			_stage_record_exit()
		3:
			_stage_cleared()


func _stage_ready() -> void:
	_check(_player.suit != null, "player has a suit component")
	_check(_player.health != null, "player has a health component")
	_check(_player.audio != null, "player has an audio component")
	_check(_hud.suit == _player.suit, "HUD is bound to the player suit")
	_check(_hud.health == _player.health, "HUD is bound to the player health")
	_check(_hud.has_row("oxygen"), "HUD has an oxygen row")
	_check(_hud.get_value_text("oxygen") == "100%", "oxygen starts at 100%")
	_check(_hud.get_value_text("contamination") == "0%", "contamination starts at 0%")
	_check(_hud.get_value_text("temperature") == "21 C", "temperature starts at 21 C")
	_check(_hud.get_value_text("health") == "100%", "health starts at 100%")
	_check(_hud.get_status_text() == "SYSTEMS NOMINAL", "HUD reports nominal systems")
	_check(_player.audio.has_streams(), "breathing and warning streams exist")
	_check(not _player.audio.is_warning_active(), "audio has no active warning")
	_check(_hazard.effect == HazardBase.Effect.CONTAMINATION, "test hazard contaminates")
	_check(_hazard.rate_per_second >= 100.0, "test hazard contaminates quickly")
	_check(is_zero_approx(_player.suit.contamination), "player suit starts clean")
	_check(not _death_screen.visible, "death screen starts hidden")

	_player.global_position = HAZARD_POS
	_player.velocity = Vector3.ZERO
	_next(80)


func _stage_inside_hazard() -> void:
	_check(_player.suit.contamination >= 90.0, "the hazard contaminates the suit")
	_check(
		_hud.get_status_text().contains("CONTAMINATION"),
		"the HUD shows a contamination warning"
	)
	_check(_hud.get_value_text("contamination") != "0%", "the HUD contamination value updates")
	_check(_player.audio.is_warning_active(), "audio warning starts")
	_check(_player.health.health < 100.0, "full contamination damages health")

	_player.global_position = SAFE_POS
	_player.velocity = Vector3.ZERO
	_next(40)


func _stage_record_exit() -> void:
	_contamination_after_exit = _player.suit.contamination
	_next(40)


func _stage_cleared() -> void:
	_check(
		is_equal_approx(_player.suit.contamination, _contamination_after_exit),
		"leaving the hazard stops further contamination"
	)

	_player.suit.decontaminate(999.0)
	_check(is_zero_approx(_player.suit.contamination), "decontamination clears the suit")
	_check(_hud.get_status_text() == "SYSTEMS NOMINAL", "the HUD returns to nominal")
	_check(not _player.audio.is_warning_active(), "audio warning stops")

	# Move away from the spawn before dying so respawn is observable.
	_player.global_position = Vector3(2.0, 0.1, 2.0)
	_player.velocity = Vector3.ZERO
	_player.health.apply_damage(999.0, &"test")
	_check(_player.health.is_dead, "lethal damage kills the player")
	_check(_player_died_events == 1, "player death is announced on EventBus")
	_check(_death_screen.visible, "death screen appears")
	_check(_death_screen.player == _player, "death screen binds to the player")
	_check(
		_death_screen.get_cause_text().contains("VITAL FAILURE"),
		"death screen reports the cause"
	)
	_check(GameManager.state == GameManager.GameState.GAME_OVER, "death enters game-over")
	_check(get_tree().paused, "death pauses the session")

	_death_screen.respawn()
	_check(not _death_screen.visible, "respawn hides the death screen")
	_check(not get_tree().paused, "respawn unpauses the session")
	_check(GameManager.state == GameManager.GameState.PLAYING, "respawn returns to playing")
	_check(not _player.health.is_dead, "respawn revives the player")
	_check(is_equal_approx(_player.health.health, 100.0), "respawn restores health")
	_check(is_equal_approx(_player.suit.oxygen, 180.0), "respawn restores oxygen")
	_check(is_zero_approx(_player.suit.contamination), "respawn clears contamination")
	_check(
		_player.global_position.distance_to(Vector3(0.0, 0.1, 0.0)) < 0.05,
		"respawn returns the player to the spawn point"
	)
	_finish()


func _next(wait_frames: int = SETTLE_FRAMES) -> void:
	_stage += 1
	_wait = wait_frames


func _on_model_died() -> void:
	_died_count += 1


func _on_model_warnings(_warnings: Array) -> void:
	_warning_events += 1


func _on_player_died(_player_node: Node) -> void:
	_player_died_events += 1


func _check(condition: bool, label: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", label)
	if not condition:
		_failures.append(label)


func _fail(label: String) -> void:
	_failures.append(label)


func _finish() -> void:
	if _failures.is_empty():
		print("SUIT TEST PASSED")
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("SUIT TEST FAILED: ", failure)
		get_tree().quit(1)
