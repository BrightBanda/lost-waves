# Spherical planet generation

World-generation track for the connected spherical planet. It runs in parallel
with the gameplay roadmap in `PROJECT_STATE.md`; the gameplay phases keep their
own numbering. The authoritative design is
`DEAD_FREQUENCY_World_Generation_Implementation_Plan.txt`.

**Status: Phases 1–8 complete (sphere, planetary movement, fixed-resolution
chunk streaming, layered natural terrain, biomes, landmarks/resources,
batched MultiMesh decoration with distance LOD, and save/restore persistence).
Phase 9 (profiling and optimization) is next on this track.**

## Coordinate model

- The planet is centred on its `PlanetBody` node origin.
- `up = normalize(player_position - planet_position)`. Gravity is `-up`.
- There is no latitude/longitude grid, so there is no pole singularity. Surface
  identity is a direction vector; chunks use a stable cube-face coordinate.
- Generated geometry depends only on direction, seed and config. Changing the
  mapping, noise, chunk layout or displacement must bump
  `PlanetConfig.generation_version`; `fingerprint()` includes the chunk layout
  and is the stable hash to store in save data.

## Phase 1 — sphere prototype

### Files

| Path | Role |
|---|---|
| `src/world/planet/planet_config.gd` | `PlanetConfig` resource: seed, radius, resolution, chunk layout, noise |
| `src/world/planet/planet_terrain_noise.gd` | `PlanetTerrainNoise`: deterministic direction-sampled displacement |
| `src/world/planet/planet_mesh_builder.gd` | Full reference mesh and per-chunk mesh construction |
| `src/world/planet/planet_body.gd` / `.tscn` | `PlanetBody`: configures chunk streaming and surface queries |
| `src/data/planet/default_planet.tres` | Default prototype config (seed 1337, radius 500 m) |
| `src/levels/planet_world.tscn` / `.gd` | Prototype world: planet, light, player |
| `tools/planet_test.gd` / `.tscn` | Headless Phase 1 test |

### Mesh construction

1. Six cube faces, each with a grid of `[-1, 1]` coordinates.
2. Each grid point is offset from the face centre, normalized to a direction,
   then displaced radially: `position = direction * (radius + height(direction))`.
3. `height()` samples one seeded `FastNoiseLite` fractal layer in 3D, so values
   are continuous across face boundaries.
4. The Phase 1 full-mesh builder welds shared edge and corner vertices by
   quantizing the direction at `1e-5`.
5. Full-mesh normals are area-weighted triangle normals accumulated over the
   welded vertices. Chunk normals are direction-only finite differences, which
   guarantees identical normals on shared chunk and face edges.
6. Triangles are built counter-clockwise around the outward normal, then
   reversed: Godot treats clockwise triangles as front faces for rendering and
   one-sided collision.
7. The mesh uses no UVs and a triplanar-capable material, avoiding cube-sphere
   UV seams.
8. `PlanetMeshBuilder.build_at_resolution()` remains available for reference
   tests and geometry checks. Runtime terrain uses chunks.

### Default config

| Field | Default |
|---|---|
| `generation_version` | 1 |
| `world_seed` | 1337 |
| `planet_radius` | 500 m |
| `resolution` | 32 (full reference mesh, per face edge) |
| `chunks_per_face` | 4 |
| `chunk_resolution` | 8 cells per chunk edge |
| `terrain_amplitude` | 12 m |
| `continental_frequency` / octaves / weight | 2.0 / 4 / 0.55 |
| `mountain_frequency` / octaves / weight | 20.0 / 4 / 0.30 |
| `mountain_mask_start` / end | 0.0 / 0.55 |
| `detail_frequency` / octaves / weight | 6.0 / 2 / 0.15 |
| `temperature_frequency` / octaves / noise | 0.9 / 3 / 0.15 |
| `moisture_frequency` / octaves / noise | 1.1 / 3 / 0.5 |
| latitude / altitude temperature falloff | 1.15 / 0.35 |

`chunked_face_resolution()` reports `chunks_per_face * chunk_resolution`. The
default is 32, matching the full reference mesh.

## Phase 2 — planetary movement and gravity

The existing controller was adapted, not replaced. Flat levels are unchanged.

### Player changes (`src/player/player.gd`)

- Optional `@export var planet: PlanetBody`. When empty, the player falls back
  to the original global-Y behaviour. A `planets` group lookup covers scenes
  that do not wire the reference.
- `up` is the radial surface direction; `up_direction` is set to it before
  movement, so `is_on_floor()` and `floor_max_angle` keep working on a sphere.
- `_update_orientation()` aligns the body basis to the floor normal when
  grounded and to radial up in the air, preserving the current heading by
  projecting forward onto the tangent plane. The basis is slerped at
  `planet_orientation_speed`.
- Movement helpers solve in the tangent plane: `accelerate_horizontal` and
  `decelerate_horizontal` leave the vertical component untouched.
- `apply_ground_gravity` presses slightly into the surface via
  `planet_ground_stick_speed`, so the body follows the curve instead of hopping.
- `apply_air_gravity` pulls along `-up`.
- New jump helpers: `get_vertical_speed()`, `set_vertical_speed()`,
  `launch()`, `cut_jump()`.
- `snap_to_surface()` aligns immediately on spawn; `set_spawn_transform()` lets
  the world register a surface spawn for respawns.

### Camera changes (`src/core/components/first_person_camera.gd`)

- Yaw uses `body.rotate_object_local(Vector3.UP, ...)` instead of `rotate_y()`,
  so it turns around the local up on a planet. On flat levels the two are
  equivalent.
- Head bob measures speed in the body's tangent plane instead of only x/z.

### Tuning (`src/core/resources/scripts/movement_data.gd`)

| Field | Default | Meaning |
|---|---|---|
| `planet_orientation_speed` | 18.0 | How quickly the body re-aligns to the surface |
| `planet_ground_stick_speed` | 1.0 m/s | Downward speed while grounded on a planet |

## Phase 3 — fixed-resolution chunk streaming

### Files

| Path | Role |
|---|---|
| `src/world/planet/planet_chunk.gd` | `PlanetChunk`: one mesh/collision node in chunk-local space |
| `src/world/planet/planet_chunk_manager.gd` | `PlanetChunkManager`: load/unload, collision selection, viewer tracking |
| `src/world/planet/planet_mesh_builder.gd` | `build_chunk()`, `face_direction()`, `surface_point()` |
| `src/world/planet/planet_body.gd` | Owns the manager, exposes `refresh_chunks()` and surface queries |
| `tools/planet_chunk_test.gd` / `.tscn` | Headless Phase 3 test |

### Chunk coordinates and ownership

Each chunk has a stable key `Vector3i(face, chunk_x, chunk_y)`:

- `face` is 0–5 for +X, -X, +Y, -Y, +Z, -Z.
- `chunk_x` and `chunk_y` are fixed grid indices in `[0, chunks_per_face)`.
- A face is split into `chunks_per_face²` equal parameter spans. Every chunk has
  `chunk_resolution²` cells.
- Chunk keys do not depend on the viewer, so loaded terrain can be unloaded and
  regenerated deterministically.

`PlanetChunkManager` owns the loaded set. `PlanetBody` owns one manager. Chunks
are not stored in the planet config or as pre-placed scene nodes.

### Chunk geometry

1. Chunk corners come from `PlanetMeshBuilder.face_direction(face, u, v)`.
2. Every vertex is displaced with the same direction-based noise field used by
   the full reference mesh.
3. `PlanetMeshBuilder.build_chunk()` returns an `origin` (the displaced surface
   point at the chunk centre) and vertices/collision faces local to it. The
   `PlanetChunk` node is positioned at `origin`.
4. Local coordinates keep precision high and give every chunk a small AABB.
5. Indices are reversed for Godot's clockwise front faces, as in Phase 1.
6. Visual and collision meshes use the same resolution; there is currently no
   lower-resolution collision proxy.

### Seams

- Shared chunk edge samples come from the same global face coordinates, so
  positions match. The test measures a worst gap of **0.00001 m** at a 30 m
  planet.
- Chunk normals are computed from the direction alone using a central finite
  difference of the displaced surface. They do not depend on which chunk or
  face requests them, so normal seams do not appear. The test measures a worst
  shared-normal difference of **0.0000°**.
- Cube-face boundaries use the same rule. There is no special-case stitching or
  duplicated edge mesh.

### Streaming

`PlanetChunkManager`:

- Finds the viewer from `viewer_path`, or from the `players` group.
- Checks for changes every `stream_interval` seconds (default 0.2 s).
- Converts the viewer to planet-local space and finds the nearest chunk centre.
- Loads visual chunks within `(load_radius + 0.75)` chunk spans. Default
  `load_radius = 2`.
- Builds collision only within `(collision_radius + 0.75)` spans. Default
  `collision_radius = 1`; all collision chunks are also loaded visually.
- Does nothing while the viewer remains in the same nearest chunk and the load
  sets have not changed, so stationary players do not rebuild terrain.
- Removes chunks from the scene tree before queueing them for deletion, so a
  reload cannot briefly duplicate a chunk.
- Keeps an explicit registry (`Dictionary`) as the source of truth for loaded
  coordinates.

`PlanetBody.refresh_chunks(viewer_position, force)` lets spawns and teleports
preload the right area immediately. `planet_world.gd` calls it after placing the
player; `PlanetBody.generate()` initially loads around the north pole so the
body is usable before a player exists.

### Collision

Each loaded chunk can own a `StaticBody3D` with one `CollisionShape3D` using a
`ConcavePolygonShape3D`. Collision is created lazily with `ensure_collision()`
and removed with `clear_collision()`, which drops the shape but keeps the visual
mesh. Far visual chunks therefore cost no physics shapes, and a returning player
does not rebuild the chunk mesh.

### Phase 3 verification

`tools/planet_chunk_test.tscn` uses a 30 m planet split into 3×3 chunks per face
with 4×4 cells per chunk:

- all 54 chunks have valid local meshes and outward normals
- chunk vertices cover all 866 full-grid samples
- shared positions match within 0.00001 m and normals within 0.0000°
- 33 nearby chunks load, 9 of them get collision
- moving to the opposite pole unloads the old viewer chunk (12 of 33 remain in
  the overlap band) and loads new terrain
- returning reloads the same chunk set with identical vertices
- three repeated load/unload cycles stay duplicate-free and node-consistent
- a player settles on streamed chunk collision at 29.80 m, matching the surface

Default planet measurement during tests: 32 nearby chunks, 2,592 vertices and
4,096 triangles, about 75–90 ms for the initial single-palette load. With biome
materials and environment sampling it is roughly 85–115 ms.

## Phase 4 — layered natural terrain

### Files

| Path | Role |
|---|---|
| `src/world/planet/planet_terrain_noise.gd` | Three deterministic noise layers and combined height sampling |
| `src/world/planet/planet_terrain.gdshader` | Elevation and slope palette shader |
| `src/world/planet/planet_terrain_material.gd` | `PlanetTerrainMaterial` resource that builds the shader material |
| `src/data/planet/default_terrain_material.tres` | Default lowland/mid/highland/rock colours |
| `tools/planet_terrain_test.gd` / `.tscn` | Headless Phase 4 test |

### Height layers

`PlanetTerrainNoise` samples three seeded 3D noise fields using the surface
direction, so values remain continuous across cube-face and chunk boundaries:

1. **Continental** — low-frequency FBM producing broad uplift and depressions.
2. **Mountain** — ridged FBM (`1 - |noise|`, squared) gated by a smoothstep mask
   over the continental value. Mountains therefore rise mainly on uplifted
   terrain instead of uniformly across the planet.
3. **Detail** — higher-frequency FBM adding small-scale relief.

Layer weights are normalised before multiplying by `terrain_amplitude`, so the
combined height always stays inside `[-terrain_amplitude, +terrain_amplitude]`.
`height_components()` exposes the scaled contribution of each layer for tests
and debugging. The mountain layer receives a derived seed (`world_seed + 101`)
and detail another (`world_seed + 202`) so the fields are independent.

Defaults produce approximately:

- high ground up to **7.7 m**
- depressions down to **-4.7 m**
- ridged mountain contribution up to **3.6 m**
- detail variation around **3.2 m** peak-to-peak
- reference-mesh relief around **13.3 m**

### Terrain material

`PlanetTerrainMaterial` builds a `ShaderMaterial` from
`planet_terrain.gdshader`. The shader blends:

- lowland, mid and highland colours by radial height;
- exposed rock colour on slopes, using the angle between the surface normal and
  the radial direction.

The material receives the planet centre, base radius and height range, so it
works with chunk-local meshes without UVs or seam-sensitive texture coordinates.
Assign `terrain_material` on `PlanetBody` to tune colours in the Inspector. An
empty palette falls back to the built-in defaults.

### Phase 4 verification

`tools/planet_terrain_test.tscn` samples 2,048 directions and checks:

- uplift, valleys/depressions, mountain contribution and detail variation are
  all present
- layer components sum exactly to `height_at()`
- combined height stays inside the amplitude band
- same seed is identical; different seeds and changed layer weights differ
- height depends only on normalized direction and is continuous across
  representative cube-face edges
- layer settings are part of `fingerprint()`
- the full reference mesh stays inside the radius band with outward normals
- chunks use the shader material and receive the correct uniforms

## Phase 5 — biomes

### Files

| Path | Role |
|---|---|
| `src/world/planet/planet_biome.gd` | `PlanetBiome`: selection ranges, palette and spawn rules |
| `src/world/planet/planet_biome_set.gd` | `PlanetBiomeSet`: priority-ordered definitions and fallback |
| `src/world/planet/planet_biome_map.gd` | Deterministic elevation/temperature/moisture fields and biome selection |
| `src/data/planet/default_biomes.tres` | Default six-biome set |
| `src/data/planet/*.tres` (biomes) | `polar`, `alpine`, `desert`, `wetland`, `highland`, `plains` |
| `src/data/planet/*_material.tres` | One terrain palette per biome |
| `tools/planet_biome_test.gd` / `.tscn` | Headless Phase 5 test |

### Environmental fields

`PlanetBiomeMap` samples three fields by surface direction:

- **Elevation** — terrain height divided by `terrain_amplitude`, in `[-1, 1]`.
- **Temperature** — latitude baseline (warm equator, cold poles), shifted by
  seeded 3D noise and cooled by altitude, clamped to `[0, 1]`.
- **Moisture** — a second seeded 3D noise field around the neutral `0.5`,
  clamped to `[0, 1]`.

The temperature and moisture frequencies, octaves, noise strengths and
latitude/altitude falloff are configurable on `PlanetConfig`. Both fields use
derived seeds (`world_seed + 303`, `world_seed + 404`), so they are
deterministic and independent.

### Biome selection

Each `PlanetBiome` defines inclusive elevation, temperature and moisture ranges.
Selection sorts biomes by descending priority and returns the first matching
definition, with `plains` as the broad fallback. Higher-priority specific
biomes therefore win where ranges overlap.

| Biome | Priority | Main constraint | Palette |
|---|---:|---|---|
| `polar` | 100 | temperature ≤ 0.28 | pale ice and blue-grey rock |
| `alpine` | 90 | elevation ≥ 0.38 | dark rock and pale peaks |
| `desert` | 80 | dry, warm lowland | sand and ochre rock |
| `wetland` | 70 | low, moist ground | dark saturated green |
| `highland` | 60 | raised inland terrain | muted upland green |
| `plains` | 0 | fallback | temperate green |

A 4,096-direction sample produced every biome:

| Biome | Samples |
|---|---:|
| `polar` | 1,644 |
| `plains` | 994 |
| `wetland` | 507 |
| `desert` | 493 |
| `highland` | 370 |
| `alpine` | 88 |

Biome selection depends only on direction and resources, so regions remain
stable across cube faces, chunks and unload/reload cycles.

### Biome-specific materials

`PlanetMeshBuilder.build_chunk()` can group its triangles by the biome at each
cell centre. The chunk result then contains `surface_indices`, a dictionary of
biome id to that biome's triangle indices. `PlanetChunk` creates one `ArrayMesh`
surface per biome and assigns the matching `PlanetTerrainMaterial`. All chunk
triangles stay in the combined `indices` array for collision.

`PlanetBody.biome_set` is optional. When empty, terrain keeps the single
fallback palette and no biome surfaces. When assigned, `PlanetBody` builds a
shader material per biome palette and passes the biome map to the chunk manager.
`planet_world.tscn` assigns `default_biomes.tres`.

Biome boundaries follow triangle edges at the chunk resolution. They are
deterministic but not alpha-blended; smooth transitions can be a later visual
pass.

### Spawn rules

Every biome exposes `spawn_rules()`:

```gdscript
{
    "biome_id": StringName,
    "tags": PackedStringArray,
    "landmark_density": float,
    "resource_density": float,
    "decoration_density": float,
}
```

`PlanetBody.get_spawn_rules_at(direction)` returns this payload for the current
biome. Phase 6 and Phase 7 can consume it for landmarks, resource deposits and
decoration without coupling those systems to biome selection internals.

### Fingerprints

- `PlanetConfig.fingerprint()` includes the temperature and moisture tuning.
- `PlanetBiomeSet.fingerprint()` includes biome order, ranges, spawn rules and
  terrain palettes.
- `PlanetBody.world_fingerprint()` combines the config and biome fingerprints.
  Use it as the world save key when biome content must remain stable.

### Phase 5 verification

`tools/planet_biome_test.tscn` checks:

- biome resources are valid, unique, priority-ordered and have palettes
- environment fields stay normalized and selected biomes contain their values
- all six biomes appear; poles are colder than the equator
- same seed reproduces identical fields and biome regions
- different seeds change fields and distribution
- environment and biomes depend only on normalized direction and are continuous
  across representative cube-face edges
- every chunk triangle belongs to exactly one biome surface
- 70 of the 96 default chunks span more than one biome surface
- every streamed chunk surface has a terrain shader material
- environment and biome remain stable after chunk unload/reload
- spawn rules and fingerprints are complete and deterministic

## Phase 6 — landmarks, resources and living environment

### Files

| Path | Role |
|---|---|
| `src/world/planet/planet_landmark_definition.gd` | `PlanetLandmarkDefinition`: reusable landmark scene, count, constraints and spacing |
| `src/world/planet/planet_resource_spawn_definition.gd` | `PlanetResourceSpawnDefinition`: `ResourceDefinition`, scene, count, constraints and scale range |
| `src/world/planet/planet_decor_definition.gd` | `PlanetDecorDefinition`: weighted scene, biome tags, slope/elevation and scale range |
| `src/world/planet/planet_content_set.gd` | `PlanetContentSet`: landmark/resource/decor arrays, spawn-area and streaming tuning |
| `src/world/planet/planet_content_manager.gd` | `PlanetContentManager`: deterministic anchors, streamed loading and per-chunk decor |
| `src/world/planet/planet_landmark.gd` | `PlanetLandmark`: discoverable `Interactable` with a stable id and pulsing beacon |
| `src/world/planet/content/` | Handcrafted landmark, deposit and decor scenes |
| `src/data/planet/content/` | Default content set and per-definition resources |
| `tools/planet_content_test.gd` / `.tscn` | Headless Phase 6 test |

### Deterministic placement

`PlanetContentManager` generates global landmark and resource anchors once from
the world seed. Each candidate direction is evaluated for displaced surface
point, direction-only surface normal, biome, elevation and slope. A definition
accepts a candidate only when:

- elevation is inside its min/max band;
- slope is at or below `max_slope_degrees`;
- the biome shares at least one tag with `biome_tags` (empty tags accept all);
- the biome density roll passes (`landmark_density` or `resource_density`);
- the distance to every existing anchor is at least the larger of the two
  definitions' `min_spacing` values.

The default set targets 10 landmarks including the spawn beacon, and about 194
resource deposits. A fixed `spawn_beacon` is placed 58 m from the north-pole
spawn, with two deposits of each resource definition in a 28–120 m ring around
the player. This keeps the first view populated while global anchors still
distribute content across the planet. Decor keeps an 8 m clearance around the
spawn point.

`PlanetMeshBuilder.surface_normal()` is now public so props use the same
direction-only normal as terrain chunks and remain flush across face and chunk
edges. Every anchor id is stable (`landmark:<definition>:<index>`,
`resource:<definition>:<index>` or `:spawn`).

### Streaming and gameplay interfaces

`PlanetBody.content_set` is optional. When assigned, `PlanetBody` creates and
configures a `PlanetContentManager` child:

- landmarks load within `landmark_load_radius` (default 700 m chord distance);
- resource deposits load within `resource_load_radius` (default 320 m);
- anchors unload with a 1.2× hysteresis radius;
- decor is generated per loaded terrain chunk, so it appears and disappears
  exactly with that chunk;
- an automatic viewer update runs every 0.25 s, with immediate refresh on
  spawn/teleport through `PlanetBody.refresh_chunks()`.

Landmarks use `PlanetLandmark`, an `Interactable` with `landmark_id`,
`display_name`, a scan prompt, a `scanned` signal and an optional pulsing
`OmniLight3D`. Resource scenes use the existing `ResourceNode`; the manager
assigns `definition` and `persistent_id` before `_ready`, so the player's
existing interaction, inventory, yield, cooldown and depletion behaviour works
unchanged. Collected/visited state is not saved yet.

### Living environment

Decor is weighted by `PlanetDecorDefinition.weight` × the selected biome's
`decoration_density`, and uses the same elevation, slope and biome-tag filters
as landmarks. The default content set places 4–7 props per loaded chunk:

| Decor | Biome tags | Purpose |
|---|---|---|
| `rock_cluster` | all | Grounding, collision and silhouette variation |
| `crystal_cluster` | rocky, mountain, upland, polar, cold | Emissive biome accents |
| `dead_shrub` | temperate, open, wet, organic | Soft, organic silhouettes |
| `scrap_debris` | dry, open, upland, rocky, temperate | Wreckage and human traces |

Landmark beacons, camp lamps and probe lights pulse gently; copper crystals and
crystal clusters use emissive materials. Scenes are handcrafted from reusable
Godot primitives with `PackedScene` definitions, so they can later be swapped
for Blender GLB assets without changing placement code.

### Phase 6 verification

`tools/planet_content_test.tscn` checks:

- content definitions are valid, unique and scened; the spawn landmark is not
  duplicated in global placement;
- deterministic anchors respect elevation, slope, biome tags and spacing;
- anchors sit on the displaced surface and receive unique stable ids;
- a spawn beacon is generated 57.9 m from the player spawn;
- landmarks and resource deposits load near the viewer and use the existing
  `PlanetLandmark` / `ResourceNode` contracts;
- decor follows biome tags and leaves the spawn point clear;
- distant deposits unload, decor streams to the new position, and
  load/unload/reload returns exactly the same ids;
- regenerating the same seed reproduces every anchor, while a different seed
  changes placement;
- the default run generated 10 landmarks and 194 resource deposits, and the
  spawn area contained all four decor types.

Initial load with terrain, biomes, anchors and the first decor pass is roughly
200–220 ms in the headless test environment.

## Tests

```bash
godot --headless --path . --import
godot --headless --path . res://tools/planet_test.tscn
godot --headless --path . res://tools/planet_movement_test.tscn
godot --headless --path . res://tools/planet_chunk_test.tscn
godot --headless --path . res://tools/planet_terrain_test.tscn
godot --headless --path . res://tools/planet_biome_test.tscn
godot --headless --path . res://tools/planet_content_test.tscn
```

Each prints a `... PASSED` line and exits non-zero on failure.

## Known limitations

- Chunk generation is synchronous. A load can briefly stall the frame on slower
  hardware; background generation is a later optimization.
- There is no LOD or quadtree. All chunks use the same fixed resolution.
- Chunks are not saved; they are regenerated from the seed and config.
- `resolution` remains as a full-reference-mesh setting for geometry tests and
  comparisons. Runtime detail is controlled by `chunks_per_face` and
  `chunk_resolution`.
- The prototype world still uses a fixed north-pole spawn. The spawn beacon and
  nearby deposits make that first site purposeful, but spawn selection is not a
  gameplay choice yet.
- Biome materials are colour/slope based. There are no textures, water,
  atmosphere or vegetation yet.
- Biome transitions are per-triangle hard edges, not blended gradients.
- Landmarks, resources and decor are streamed from deterministic anchors; only
  the loaded content exists as nodes. Visited landmarks and harvested deposits
  are not persisted or restored yet.
- Decor is batched into MultiMesh instances with near/far LOD and
  distance-based visibility ranges. Visited/harvested state is persisted.
  Profiling, terrain LOD and further optimization remain Phase 9 work.
- There is still no water, atmosphere, clouds, weather or textured vegetation.

## Next — Phase 9 (profiling and optimization)

Phase 8 delivered deterministic save/restore for visited landmarks and harvested
deposits, with world fingerprint validation to reject incompatible states.
Phase 9 should address profiling and optimization:

- Profile terrain generation and streaming; optimize chunk loading and collision.
- Introduce LOD for terrain meshes if measurements justify it.
- Test repeated world loading and save compatibility.
- Optional: background chunk generation if frame-time spikes are measurable.

## Phase 5+ checklist

- [x] Spherical terrain generates with six faces.
- [x] Face boundaries are welded and watertight.
- [x] Normals are continuous and outward.
- [x] Same seed reproduces identical terrain.
- [x] Collision works from outside the sphere.
- [x] Player stands on the surface.
- [x] Gravity points toward the centre.
- [x] Body follows the surface.
- [x] Jumping and landing work.
- [x] Face transitions are seamless.
- [x] Full circumnavigation works.
- [x] Nearby chunks load.
- [x] Distant chunks unload.
- [x] No duplicate chunks are generated.
- [x] Chunk edges match.
- [x] Collision is available where needed.
- [x] Repeated loading does not corrupt terrain.
- [x] Layered continental, mountain and detail terrain.
- [x] Deterministic layered height, with layer settings in the fingerprint.
- [x] Elevation/slope terrain material.
- [x] Biome resources with deterministic environmental fields.
- [x] Biome distribution stable across faces and chunk reloads.
- [x] Biome-specific terrain materials.
- [x] Biome-specific spawn-rule payloads.
- [x] Deterministic landmarks with biome/slope/elevation/spacing constraints.
- [x] Deterministic resource deposits using the existing `ResourceNode` contract.
- [x] Biome-driven rocks, crystals, shrubs, scrap debris, glow moss and ice shards.
- [x] MultiMesh batches with near/far LOD, distance-based visibility ranges and
      per-chunk collision shape baking.
- [x] Save/restore of visited landmarks and harvested deposits with fingerprint
      validation.
- [ ] Profiling, terrain/chunk LOD and world optimization.
