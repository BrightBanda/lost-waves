## Ordered collection of biome definitions and the fallback biome.
##
## Biome selection checks valid biomes in descending priority and returns the
## first matching range set. `fallback` is used when nothing matches. Keep the
## fallback broad (all ranges 0..1 / -1..1) so the planet always has a biome.
##
## See docs/PLANET.md.
class_name PlanetBiomeSet
extends Resource

@export var biomes: Array[PlanetBiome] = []
@export var fallback: PlanetBiome


## True when the set has at least one valid biome and a usable fallback.
func is_valid() -> bool:
	if fallback == null or not fallback.is_valid():
		return false
	var ids := {}
	for biome in biomes:
		if biome == null or not biome.is_valid():
			return false
		if ids.has(biome.id):
			return false
		ids[biome.id] = true
	return not biomes.is_empty()


## Valid biomes in deterministic selection order (highest priority first).
func sorted_biomes() -> Array[PlanetBiome]:
	var result: Array[PlanetBiome] = []
	for biome in biomes:
		if biome != null and biome.is_valid():
			result.append(biome)
	result.sort_custom(_priority_before)
	return result


func get_biome(id: StringName) -> PlanetBiome:
	for biome in biomes:
		if biome != null and biome.id == id:
			return biome
	return null


func get_fallback() -> PlanetBiome:
	if fallback != null and fallback.is_valid():
		return fallback
	return null


## Stable hash of biome order, selection ranges, palettes and spawn rules.
func fingerprint() -> String:
	var text := "fallback:"
	if fallback != null:
		text += fallback.fingerprint()
	else:
		text += "none"
	text += "|"
	for biome in biomes:
		if biome != null:
			text += biome.fingerprint() + "|"
		else:
			text += "none|"
	return text.md5_text()


func _priority_before(first: PlanetBiome, second: PlanetBiome) -> bool:
	if first.priority == second.priority:
		return String(first.id) < String(second.id)
	return first.priority > second.priority
