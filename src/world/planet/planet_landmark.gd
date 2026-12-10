## A discoverable handcrafted planet landmark.
##
## Scenes root in this node with ordinary collision children. The player's
## generic interaction component can scan it; later discovery/save systems can
## listen for `scanned` and use the stable `landmark_id`. See docs/PLANET.md.
class_name PlanetLandmark
extends Interactable

signal scanned(landmark: PlanetLandmark)

@export var landmark_id: StringName = &""
@export var display_name: String = "Landmark"
@export var prompt: String = "Scan landmark"
## Optional beacon light that pulses gently while the landmark is loaded.
@export var beacon_light_path: NodePath
@export var beacon_energy: float = 2.0
@export var beacon_pulse: float = 0.35

@onready var beacon_light: OmniLight3D = get_node_or_null(beacon_light_path)

var visited: bool = false
var scan_count: int = 0
var _elapsed: float = 0.0


func _process(delta: float) -> void:
	if beacon_light == null:
		return
	_elapsed += delta
	beacon_light.light_energy = maxf(
		beacon_energy + sin(_elapsed * 2.4) * beacon_pulse, 0.0
	)


func can_interact(_interactor: Node) -> bool:
	return true


func get_interaction_prompt(_interactor: Node) -> String:
	if not visited:
		return "Scan %s" % display_name
	return prompt if not prompt.is_empty() else "Inspect %s" % display_name


func interact(interactor: Node) -> void:
	visited = true
	scan_count += 1
	scanned.emit(self)
	super.interact(interactor)
