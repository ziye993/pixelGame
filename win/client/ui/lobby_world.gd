extends SubViewport

## Live diorama behind the lobby's Home hero, after the concept sketch: a small
## neon planet whose curved horizon crosses the frame, a lit road running from
## the viewer over the horizon, and the default character running down that
## road around the globe, firing bursts on the move at the game's flying dragon.
## The planet rolls under the runner and the roadside lamps, trees and the gate
## stream past and wrap. Around them a turret tracks the dragon, a lander
## crosses the sky, meteors streak, the portal turns and motes drift.
##
## Presentation only. It reuses the game's models and clips read-only, owns its
## own World3D, and sends no input or state anywhere: nothing in a match changes.
## It renders and animates only while set_active(true) (Home page shown).

signal shot_fired
signal drone_hit
signal drone_fired
signal bolt_landed
signal meteor_passed
signal footstep

const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const NeonMotesScript = preload("res://presentation/neon_motes.gd")
const CreatureArt = preload("res://presentation/voxel_creature_art.gd")

const RADIUS := 60.0
const SKIN := 4
const CYAN := Color("#00e5ff")
const PURPLE := Color("#9b5bff")
const YELLOW := Color("#ffd600")
const RED := Color("#ff4d4d")
const MAGENTA := Color("#ff3cb4")
const DRONE_HOME := Vector3(4.2, 4.0, -14.0)
const ROAD_HALF := 1.7
## The gate is wide enough that its pillars pass outside the frame as the
## camera runs through it.
const GATE_HALF := 5.2
## The hero runs on the spot while the planet rolls under them at this speed
## (m/s); roadside scenery covers LOOP metres and wraps out of sight.
const RUN_SPEED := 3.2
const LOOP := 50.0
const RUN_CLIP := &"combat/armed_run"
const WINDOW_START := -9.0

const SKY_SHADER := """shader_type sky;
uniform vec3 deep = vec3(0.004, 0.006, 0.03);
uniform vec3 low = vec3(0.07, 0.03, 0.16);
float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
float stars(vec3 dir, float scale, float density) {
	vec3 cell = floor(dir * scale);
	float pick = hash13(cell);
	if (pick > 1.0 - density) {
		vec3 centre = (cell + 0.5) / scale;
		float d = length(normalize(centre) - dir) * scale;
		float twinkle = 0.55 + 0.45 * sin(TIME * (1.1 + pick * 3.5) + pick * 50.0);
		return smoothstep(0.6, 0.0, d) * twinkle;
	}
	return 0.0;
}
void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(low, deep, smoothstep(-0.35, 0.65, h));
	float band = sin(d.x * 2.6 + d.y * 4.0 + 1.3) + 0.6 * sin(d.z * 3.4 - d.x * 1.7 + TIME * 0.015);
	col += vec3(0.55, 0.12, 0.5) * 0.11 * smoothstep(0.3, 1.5, band);
	float band2 = sin(d.x * 3.7 - d.y * 2.2 + 4.0) + 0.5 * sin(d.z * 2.1 + d.y * 5.0 - TIME * 0.012);
	col += vec3(0.0, 0.55, 0.75) * 0.07 * smoothstep(0.5, 1.5, band2);
	col += vec3(1.0, 0.95, 0.9) * stars(d, 260.0, 0.005) * 0.8;
	col += vec3(0.7, 0.85, 1.0) * stars(d, 150.0, 0.0018) * 0.7;
	COLOR = col;
}
"""

const GROUND_SHADER := """shader_type spatial;
uniform float radius = 60.0;
uniform float road_half = 1.7;
varying vec3 obj;
void vertex() { obj = VERTEX; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec3 p = normalize(obj);
	float s = atan(-p.z, p.y) * radius;
	float x = asin(clamp(p.x, -1.0, 1.0)) * radius;
	vec2 at = vec2(x, s);
	vec2 tile = floor(at);
	float h = hash(tile);
	vec3 base = mix(vec3(0.06, 0.05, 0.14), vec3(0.1, 0.075, 0.2), h);
	vec2 f = fract(at);
	float grid = max(step(f.x, 0.035), step(f.y, 0.035));
	base = mix(base, vec3(0.15, 0.18, 0.38), grid * 0.4);
	vec3 emit = vec3(0.0);
	vec2 cell = floor(at / 7.0);
	float pick = hash(cell + 3.1);
	if (pick > 0.5) {
		vec2 c = (cell + vec2(0.2 + 0.6 * hash(cell + 1.7), 0.2 + 0.6 * hash(cell + 9.2))) * 7.0;
		float d = length(at - c) + 0.35 * sin(atan(at.y - c.y, at.x - c.x) * 7.0 + pick * 20.0);
		float r = 1.0 + pick * 1.6;
		if (d < r) {
			float k = hash(cell + 5.5);
			vec3 paint = k < 0.25 ? vec3(0.0, 0.9, 1.0) : (k < 0.5 ? vec3(0.61, 0.36, 1.0) : (k < 0.75 ? vec3(1.0, 0.84, 0.0) : vec3(1.0, 0.24, 0.7)));
			base = mix(base, paint * 0.55, 0.75);
			emit += paint * 0.18;
		}
	}
	float ax = abs(x);
	if (ax < road_half) {
		base = vec3(0.035, 0.04, 0.07) + h * 0.025;
		float dash = step(fract(s / 2.6), 0.5) * step(ax, 0.07);
		base = mix(base, vec3(1.0, 0.84, 0.0), dash);
		emit += vec3(1.0, 0.84, 0.0) * dash * 0.9;
	}
	float edge = smoothstep(0.09, 0.0, abs(ax - road_half));
	float pulse = smoothstep(0.88, 1.0, fract((s - TIME * 6.0) / 15.0));
	emit += vec3(0.0, 0.9, 1.0) * edge * (0.7 + 3.0 * pulse);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 14.0);
	emit += vec3(0.0, 0.75, 1.0) * rim * 0.9;
	ALBEDO = base;
	EMISSION = emit;
	ROUGHNESS = 0.82;
}
"""

const GIANT_SHADER := """shader_type spatial;
render_mode unshaded;
varying vec3 obj;
void vertex() { obj = VERTEX; }
void fragment() {
	float y = obj.y / 26.0;
	float bands = sin(y * 15.0 + sin(obj.x * 0.2 + TIME * 0.05) * 1.4) * 0.5 + 0.5;
	vec3 col = mix(vec3(0.17, 0.07, 0.36), vec3(0.42, 0.14, 0.55), bands);
	col = mix(col, vec3(0.9, 0.3, 0.6), smoothstep(0.82, 1.0, bands) * 0.35);
	float lit = clamp(dot(normalize(obj), normalize(vec3(0.6, 0.35, 0.7))) * 0.8 + 0.35, 0.08, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = col * lit + vec3(0.0, 0.8, 1.0) * rim * 0.7;
}
"""

var _world: Node3D
var _planet: MeshInstance3D
var _scrolling: Array = []
var _travelled := 0.0
var _stride := 0
var _bob := 0.0
var _kick := 0.0
var _catalog := ModelCatalog.new()
var _camera: Camera3D
var _camera_rest := Transform3D.IDENTITY
var _actor: Node3D
var _animator: AnimationPlayer
var _gun: Node3D
var _drone: Node3D
var _dragon: Node3D
var _dragon_animator: AnimationPlayer
var _breath_wait := -1.0
var _drone_light: OmniLight3D
var _flash: OmniLight3D
var _flash_mesh: MeshInstance3D
var _hit_sparks: CPUParticles3D
var _bolt_sparks: CPUParticles3D
var _ground_flash: OmniLight3D
var _turret: Node3D
var _lander: Node3D
var _lander_blink: MeshInstance3D
var _scout: Node3D
var _meteor: MeshInstance3D
var _portal_ring: MeshInstance3D
var _portal_light: OmniLight3D
var _sign: MeshInstance3D
var _lamps: Array = []
var _tracers: Array = []
var _bolt: MeshInstance3D
var _bolt_from := Vector3.ZERO
var _bolt_to := Vector3.ZERO
var _bolt_t := -1.0
var _meteor_from := Vector3.ZERO
var _meteor_to := Vector3.ZERO
var _meteor_t := -1.0
var _active := false
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _next_burst := 1.6
var _burst_left := 0
var _next_shot := 0.0
var _next_bolt := 5.5
var _next_meteor := 2.5
var _shake := 0.0
var _flinch := 0.0
var _pointer := Vector2.ZERO
var _pointer_goal := Vector2.ZERO
var _yaw := PI
var _font: Font

func build(view_size: Vector2i, font: Font = null) -> void:
	name = "LOBBY_WORLD"
	_font = font
	size = view_size
	own_world_3d = true
	transparent_bg = false
	msaa_3d = Viewport.MSAA_4X
	audio_listener_enable_3d = false
	_rng.seed = 7311
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	_catalog.load_index()
	_build_environment()
	_build_planet()
	_build_road_lamps()
	_build_props()
	_build_actor()
	_build_drone()
	_build_sky_traffic()
	_build_fx()
	_build_camera()
	set_active(false)

## Renders and animates only while the Home hero is on screen.
func set_active(on: bool) -> void:
	_active = on
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if _world != null:
		_world.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	set_process(on)

func is_active() -> bool:
	return _active

## Pointer across the hero, -1..1 on each axis; the camera leans toward it.
func set_pointer(normalized: Vector2) -> void:
	_pointer_goal = normalized.clamp(Vector2(-1, -1), Vector2(1, 1))

## Steps the scene by hand (renders/tests); _process does this while active.
func advance(seconds: float) -> void:
	var step := 1.0 / 30.0
	var left := seconds
	while left > 0.0:
		_tick(minf(step, left))
		left -= step
	if _animator != null:
		_animator.advance(0.0)

func _process(delta: float) -> void:
	if _active:
		_tick(delta)

# ------------------------------------------------------------------ build

func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	var sky_shader := Shader.new()
	sky_shader.code = SKY_SHADER
	sky_material.shader = sky_shader
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#6a62b8")
	environment.ambient_light_energy = 0.95
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.glow_enabled = true
	environment.glow_intensity = 0.85
	environment.glow_bloom = 0.06
	environment.glow_hdr_threshold = 0.85
	environment.fog_enabled = true
	environment.fog_light_color = Color("#241a52")
	environment.fog_density = 0.01
	environment.fog_sky_affect = 0.0
	var holder := WorldEnvironment.new()
	holder.environment = environment
	_world.add_child(holder)
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color("#a9b8ff")
	moon.light_energy = 0.9
	moon.rotation_degrees = Vector3(-38.0, 28.0, 0.0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 40.0
	_world.add_child(moon)
	var rim := DirectionalLight3D.new()
	rim.name = "NeonRim"
	rim.light_color = MAGENTA
	rim.light_energy = 0.7
	rim.rotation_degrees = Vector3(-14.0, 200.0, 0.0)
	_world.add_child(rim)

func _build_planet() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Planet"
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 256
	sphere.rings = 128
	ground.mesh = sphere
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = GROUND_SHADER
	material.shader = shader
	material.set_shader_parameter("radius", RADIUS)
	material.set_shader_parameter("road_half", ROAD_HALF)
	ground.material_override = material
	ground.position = Vector3(0, -RADIUS, 0)
	_world.add_child(ground)
	_planet = ground
	# A ringed gas giant hangs in the sky to the upper left.
	var giant := MeshInstance3D.new()
	var giant_mesh := SphereMesh.new()
	giant_mesh.radius = 26.0
	giant_mesh.height = 52.0
	giant.mesh = giant_mesh
	var giant_material := ShaderMaterial.new()
	var giant_shader := Shader.new()
	giant_shader.code = GIANT_SHADER
	giant_material.shader = giant_shader
	giant.material_override = giant_material
	giant.position = Vector3(-95.0, 62.0, -190.0)
	giant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(giant)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 34.0
	torus.outer_radius = 44.0
	torus.rings = 64
	ring.mesh = torus
	ring.material_override = _glow_material(Color("#00b8d4"), CYAN, 0.9, true, 0.7)
	ring.position = giant.position
	ring.rotation_degrees = Vector3(14.0, 0.0, 22.0)
	ring.scale = Vector3(1.0, 0.04, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(ring)

func _build_road_lamps() -> void:
	var index := 0
	var s := 0.0
	while s < LOOP - 0.1:
		for side in [-1.0, 1.0]:
			var color := CYAN if (index % 2 == 0) == (side < 0.0) else MAGENTA
			var lamp := Node3D.new()
			_scroll(lamp, side * (ROAD_HALF + 0.75), s, 0.0)
			var pole := _box(Vector3(0.1, 2.8, 0.1), Color("#1b1f33"), Color.BLACK, 0.0)
			pole.position = Vector3(0, 1.4, 0)
			lamp.add_child(pole)
			var arm := _box(Vector3(0.7, 0.08, 0.08), Color("#1b1f33"), Color.BLACK, 0.0)
			arm.position = Vector3(-side * 0.3, 2.78, 0)
			lamp.add_child(arm)
			var head := _box(Vector3(0.36, 0.12, 0.22), color, color, 3.2)
			head.position = Vector3(-side * 0.58, 2.7, 0)
			lamp.add_child(head)
			var light := OmniLight3D.new()
			light.light_color = color
			light.light_energy = 1.4
			light.omni_range = 5.5
			light.position = Vector3(-side * 0.58, 2.4, 0)
			lamp.add_child(light)
			_lamps.append({"light": light, "head": head, "phase": _rng.randf() * TAU, "base": 1.4})
			index += 1
		s += 6.25

## Roadside scenery for one LOOP of road; it scrolls past and wraps, so the
## run never ends and never repeats too obviously.
func _build_props() -> void:
	var kinds := [
		["cell_tree", 2.0, 4.5, 13.0], ["cell_tree", 2.0, 4.5, 13.0], ["cell_tree", 2.0, 5.0, 14.0],
		["cell_iron", 1.2, 3.2, 10.0], ["cell_crate", 0.9, 2.8, 5.0], ["cell_grass", 0.9, 2.6, 9.0],
		["cell_grass", 0.9, 2.6, 9.0], ["structure_wall", 1.6, 3.2, 5.0], ["structure_wire", 1.6, 2.9, 4.5],
		["supply_package", 0.8, 3.0, 5.0],
	]
	var count := 30
	for i in count:
		var kind: Array = kinds[_rng.randi() % kinds.size()]
		var model := _catalog.instantiate_any([str(kind[0])], float(kind[1]))
		if model == null:
			continue
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var s := (float(i) + _rng.randf_range(0.1, 0.9)) * LOOP / count
		_scroll(model, side * _rng.randf_range(float(kind[2]), float(kind[3])), s, _rng.randf() * TAU)
	_turret = _catalog.instantiate_any(["structure_machineGun"], 1.4)
	if _turret != null:
		var base := Node3D.new()
		base.add_child(_turret)
		_scroll(base, -3.4, 6.0, 0.0)
	var portal_holder := Node3D.new()
	_scroll(portal_holder, -8.5, 34.0, 0.5)
	var portal := _catalog.instantiate_any(["activity_guardian_portal"], 3.0)
	if portal != null:
		portal_holder.add_child(portal)
	_portal_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.55
	torus.outer_radius = 1.75
	torus.rings = 48
	_portal_ring.mesh = torus
	_portal_ring.material_override = _glow_material(PURPLE, PURPLE, 4.0, true)
	_portal_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portal_ring.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 2.2, 0))
	portal_holder.add_child(_portal_ring)
	_portal_light = OmniLight3D.new()
	_portal_light.light_color = PURPLE
	_portal_light.light_energy = 2.5
	_portal_light.omni_range = 9.0
	_portal_light.position = Vector3(0, 2.0, 0)
	portal_holder.add_child(_portal_light)
	# A neon gate over the road; its light strip is the one the sign flicker drives.
	var gate := Node3D.new()
	_scroll(gate, 0.0, 20.0, 0.0)
	for side in [-1.0, 1.0]:
		var pillar := _box(Vector3(0.4, 4.2, 0.4), Color("#1b1f33"), Color.BLACK, 0.0)
		pillar.position = Vector3(side * (GATE_HALF), 2.1, 0)
		gate.add_child(pillar)
		var strip := _box(Vector3(0.08, 3.8, 0.42), YELLOW, YELLOW, 2.6)
		strip.position = Vector3(side * (GATE_HALF - 0.22), 2.1, 0)
		gate.add_child(strip)
	var beam := _box(Vector3((GATE_HALF + 0.2) * 2.0, 0.5, 0.45), Color("#1b1f33"), Color.BLACK, 0.0)
	beam.position = Vector3(0, 4.35, 0)
	gate.add_child(beam)
	_sign = _box(Vector3((GATE_HALF - 0.2) * 2.0, 0.12, 0.47), MAGENTA, MAGENTA, 3.0)
	_sign.position = Vector3(0, 4.2, 0)
	gate.add_child(_sign)
	var motes := NeonMotesScript.new()
	motes.position = Vector3(0, 2.2, -12.0)
	_world.add_child(motes)

func _build_actor() -> void:
	_actor = CharacterArt.instantiate(SKIN, _catalog)
	if _actor == null:
		return
	_actor.name = "LobbyHero"
	_world.add_child(_actor)
	_actor.rotation.y = _yaw
	_animator = _actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := _actor.find_child("Skeleton3D", true, false) as Skeleton3D
	if _animator == null or skeleton == null or not _animator.has_animation(&"combat/rifle_ready"):
		return
	_animator.playback_default_blend_time = 0.08
	_animator.animation_finished.connect(_on_clip_done)
	_gun = _catalog.instantiate_any(["weapon_rifle"], 0.9)
	var socket := _weapon_socket(skeleton)
	if _gun != null and socket != null:
		socket.add_child(_gun)
		_gun.position = Vector3.ZERO
		_gun.rotation = Vector3.ZERO
		var bounds := _catalog.model_bounds(_gun)
		var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var inherited := socket.global_basis.get_scale().abs()
		var scale_now := maxf(inherited.x, maxf(inherited.y, inherited.z))
		if longest > 0.0001 and scale_now > 0.0001:
			_gun.scale *= 0.9 * float(CharacterArt.HELD_GUN_SCALE.get("hero2", 1.0)) / (longest * scale_now)
	if _animator.has_animation(RUN_CLIP):
		# The clip is paced for the game's run speed; match the roll speed.
		_animator.speed_scale = RUN_SPEED / CharacterArt.RUN_SPEED
		_animator.play(RUN_CLIP)
	else:
		_animator.play(&"combat/rifle_ready")

## The game's own rule for a rig's gun socket: the gun sits in the right hand
## the way the clip's rifle_ready frame was authored.
func _weapon_socket(skeleton: Skeleton3D) -> Node3D:
	if skeleton.find_bone("mixamorig_RightHand") < 0:
		return null
	_animator.play(&"combat/rifle_ready")
	_animator.advance(0.0)
	skeleton.force_update_all_bone_transforms()
	var hand := BoneAttachment3D.new()
	hand.name = "WeaponGrip"
	hand.bone_name = "mixamorig_RightHand"
	skeleton.add_child(hand)
	hand.transform = skeleton.get_bone_global_pose(hand.bone_idx)
	var socket := Node3D.new()
	socket.name = "RightHandWeaponSocket"
	var ready_basis := (_actor.global_basis.inverse() * hand.global_basis).orthonormalized()
	socket.basis = ready_basis.inverse() * Basis(Vector3.RIGHT, PI / 2)
	socket.position = ready_basis.inverse() * Vector3(0, 0.014, 0.030)
	hand.add_child(socket)
	return socket

func _build_drone() -> void:
	_drone = Node3D.new()
	_drone.name = "Drone"
	_drone.position = DRONE_HOME
	_world.add_child(_drone)
	# The game's own flying enemy, with its idle wing beat, breath and flinch.
	_dragon = CreatureArt.compose("flying")
	_dragon.scale = Vector3.ONE * 1.3
	_dragon.position = Vector3(0, -1.1, 0)
	_drone.add_child(_dragon)
	_dragon_animator = _dragon.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _dragon_animator != null:
		_dragon_animator.playback_default_blend_time = 0.12
		_dragon_animator.animation_finished.connect(_on_dragon_clip_done)
		_dragon_animator.play(&"idle")
	_drone_light = OmniLight3D.new()
	_drone_light.light_color = MAGENTA
	_drone_light.light_energy = 1.2
	_drone_light.omni_range = 4.0
	_drone_light.position = Vector3(0, -0.4, 0)
	_drone.add_child(_drone_light)

func _build_sky_traffic() -> void:
	_lander = Node3D.new()
	_world.add_child(_lander)
	var ship := _catalog.instantiate_any(["activity_human_lander"], 5.0)
	if ship != null:
		ship.scale *= 1.6
		ship.rotation.z = PI / 2.0
		_lander.add_child(ship)
	_lander_blink = MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.35
	dot.height = 0.7
	_lander_blink.mesh = dot
	_lander_blink.material_override = _glow_material(RED, RED, 6.0, true)
	_lander_blink.position = Vector3(0, -1.6, 0)
	_lander.add_child(_lander_blink)
	_scout = Node3D.new()
	_world.add_child(_scout)
	var scout_model := CreatureArt.compose("flying")
	_scout.add_child(scout_model)
	var scout_animator := scout_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if scout_animator != null:
		scout_animator.play(&"idle")
		scout_animator.speed_scale = 0.8
	var scout_light := OmniLight3D.new()
	scout_light.light_color = PURPLE
	scout_light.light_energy = 1.0
	scout_light.omni_range = 3.0
	_scout.add_child(scout_light)
	_meteor = MeshInstance3D.new()
	var streak := BoxMesh.new()
	streak.size = Vector3(0.25, 0.25, 14.0)
	_meteor.mesh = streak
	_meteor.material_override = _glow_material(Color("#bff6ff"), Color("#bff6ff"), 5.0, true)
	_meteor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_meteor.visible = false
	_world.add_child(_meteor)

func _build_fx() -> void:
	for i in 6:
		var tracer := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.035, 0.035, 1.5)
		tracer.mesh = mesh
		tracer.material_override = _glow_material(Color("#fff3a0"), YELLOW, 7.0, true)
		tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tracer.visible = false
		_world.add_child(tracer)
		_tracers.append({"node": tracer, "t": -1.0, "from": Vector3.ZERO, "to": Vector3.ZERO})
	_flash = OmniLight3D.new()
	_flash.light_color = Color("#ffd36b")
	_flash.light_energy = 0.0
	_flash.omni_range = 4.0
	_world.add_child(_flash)
	_flash_mesh = MeshInstance3D.new()
	var bloom := SphereMesh.new()
	bloom.radius = 0.09
	bloom.height = 0.18
	_flash_mesh.mesh = bloom
	_flash_mesh.material_override = _glow_material(Color("#fff0b0"), YELLOW, 9.0, true)
	_flash_mesh.visible = false
	_world.add_child(_flash_mesh)
	_hit_sparks = _sparks(Color("#ffcf5a"), 26)
	_bolt_sparks = _sparks(MAGENTA, 34)
	_bolt = MeshInstance3D.new()
	var bolt_mesh := SphereMesh.new()
	bolt_mesh.radius = 0.28
	bolt_mesh.height = 0.56
	_bolt.mesh = bolt_mesh
	_bolt.material_override = _glow_material(Color("#ff9ad8"), MAGENTA, 8.0, true)
	var bolt_light := OmniLight3D.new()
	bolt_light.light_color = MAGENTA
	bolt_light.light_energy = 2.5
	bolt_light.omni_range = 4.0
	_bolt.add_child(bolt_light)
	_bolt.visible = false
	_world.add_child(_bolt)
	_ground_flash = OmniLight3D.new()
	_ground_flash.light_color = MAGENTA
	_ground_flash.light_energy = 0.0
	_ground_flash.omni_range = 4.5
	_world.add_child(_ground_flash)

func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 52.0
	_camera.near = 0.1
	_camera.far = 400.0
	_camera_rest = Transform3D(Basis.IDENTITY, Vector3(-0.8, 2.4, 5.8)).looking_at(Vector3(1.2, 0.0, -11.5), Vector3.UP)
	_camera.transform = _camera_rest
	_world.add_child(_camera)
	_camera.current = true

# ------------------------------------------------------------------ motion

func _tick(delta: float) -> void:
	_clock += delta
	_roll(delta)
	_move_drone(delta)
	_aim_actor(delta)
	_run_combat(delta)
	_move_fx(delta)
	_move_world(delta)
	_move_camera(delta)

func _move_drone(delta: float) -> void:
	if _drone == null:
		return
	var t := _clock
	var path := Vector3(sin(t * 0.37) * 3.6 + sin(t * 0.11) * 1.2, sin(t * 0.71) * 0.7 + sin(t * 1.9) * 0.12, cos(t * 0.29) * 2.2)
	_flinch = maxf(0.0, _flinch - delta * 3.0)
	_drone.position = DRONE_HOME + path + Vector3(0, _flinch * 0.25, 0)
	var velocity_x := cos(t * 0.37) * 0.37 * 3.6
	var look := Vector3(0, 1.4, 0) - _drone.position
	_drone.rotation = Vector3(-0.12 + _flinch * 0.35 * sin(t * 40.0), atan2(look.x, look.z), -velocity_x * 0.12)
	_drone_light.light_energy = 1.0 + 0.5 * sin(t * 6.0) + _flinch * 4.0

## The run: the planet turns under the hero (its road, grid and paint ride the
## sphere's own surface) and the roadside scenery streams past, while the
## armed run clip keeps the rifle up. Footsteps follow the clip's stride.
func _roll(delta: float) -> void:
	_travelled += RUN_SPEED * delta
	if _planet != null:
		_planet.rotation.x = _travelled / RADIUS
	for item in _scrolling:
		_place(item)
	if _animator == null or not _animator.is_playing():
		return
	var length := _animator.current_animation_length
	if length <= 0.0:
		return
	var phase := _animator.current_animation_position / length
	_bob = absf(sin(phase * TAU))
	var stride := int(floor(phase * 2.0))
	if stride != _stride:
		_stride = stride
		footstep.emit()

func _aim_actor(delta: float) -> void:
	if _actor == null or _drone == null:
		return
	# Running straight down the road (-Z), the body turns only a little toward
	# the dragon so the feet still read as running forward.
	var to := _drone.position - _actor.position
	var lean := clampf(wrapf(atan2(to.x, to.z) - PI, -PI, PI), -0.38, 0.38)
	var goal := PI + lean + 0.12
	_yaw = lerp_angle(_yaw, goal, clampf(delta * 2.4, 0.0, 1.0))
	_actor.rotation.y = _yaw
	if _turret != null:
		var base := _turret.get_parent() as Node3D
		var turret_to := _drone.position - base.global_position
		_turret.rotation.y = lerp_angle(_turret.rotation.y, atan2(turret_to.x, turret_to.z) + PI, clampf(delta * 1.5, 0.0, 1.0))

func _run_combat(delta: float) -> void:
	_next_burst -= delta
	if _burst_left <= 0 and _next_burst <= 0.0:
		_burst_left = _rng.randi_range(3, 6)
		_next_shot = 0.0
		_next_burst = _rng.randf_range(2.8, 5.2)
	if _burst_left > 0:
		_next_shot -= delta
		if _next_shot <= 0.0:
			_fire()
			_burst_left -= 1
			_next_shot = 0.13
	_next_bolt -= delta
	if _next_bolt <= 0.0 and _bolt_t < 0.0 and _breath_wait < 0.0 and _drone != null:
		_next_bolt = _rng.randf_range(5.5, 9.0)
		_breath_wait = CreatureArt.FLYER_BREATH_AT
		if _dragon_animator != null:
			_dragon_animator.play(&"attack")
	if _breath_wait >= 0.0:
		_breath_wait -= delta
		if _breath_wait < 0.0:
			_breathe()

func _breathe() -> void:
	if _drone == null:
		return
	# The breath always lands wide of the hero: this is a scene, not a fight.
	_bolt_from = _dragon_mouth()
	var miss := Vector2(_rng.randf_range(-3.2, 3.2), _rng.randf_range(-1.5, 3.5))
	if absf(miss.x) < 1.2:
		miss.x = 1.2 * signf(miss.x + 0.001)
	_bolt_to = _surface(miss.x, miss.y).origin
	_bolt_t = 0.0
	_bolt.visible = true
	drone_fired.emit()

func _fire() -> void:
	if _drone == null:
		return
	# Shooting on the move: the legs keep the armed run; recoil is in the
	# gun kick, the flash and the camera.
	_kick = 1.0
	var muzzle := _muzzle()
	var target := _drone.global_position + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.25, 0.3), _rng.randf_range(-0.3, 0.3))
	for tracer in _tracers:
		if float(tracer.t) < 0.0:
			tracer.t = 0.0
			tracer.from = muzzle
			tracer.to = target
			(tracer.node as Node3D).visible = true
			break
	_flash.position = muzzle
	_flash.light_energy = 3.0
	_flash_mesh.position = muzzle
	_flash_mesh.scale = Vector3.ONE * _rng.randf_range(0.8, 1.4)
	_flash_mesh.visible = true
	_shake = minf(_shake + 0.35, 1.0)
	shot_fired.emit()

func _muzzle() -> Vector3:
	if _gun != null and is_instance_valid(_gun):
		var basis := _gun.global_basis
		return _gun.global_position + basis.y.normalized() * 0.62 + basis.z.normalized() * -0.04
	if _actor != null:
		return _actor.global_position + Vector3(0, 1.4, 0) + (_drone.global_position - _actor.global_position).normalized() * 0.7
	return Vector3(0, 1.4, 0)

func _dragon_mouth() -> Vector3:
	var head := _dragon.find_child("Head", true, false) as Node3D if _dragon != null else null
	if head != null:
		return head.global_position + (Vector3(0, 1.0, 0) - head.global_position).normalized() * 0.5
	return _drone.global_position

func _on_dragon_clip_done(clip: StringName) -> void:
	if clip != &"idle" and _dragon_animator != null:
		_dragon_animator.play(&"idle")

func _on_clip_done(clip: StringName) -> void:
	if clip != RUN_CLIP and _animator != null:
		_animator.play(RUN_CLIP)

func _move_fx(delta: float) -> void:
	for tracer in _tracers:
		var t := float(tracer.t)
		if t < 0.0:
			continue
		t += delta / 0.11
		var node := tracer.node as Node3D
		if t >= 1.0:
			tracer.t = -1.0
			node.visible = false
			_hit_sparks.global_position = tracer.to
			_hit_sparks.restart()
			_flinch = 1.0
			if _dragon_animator != null and _breath_wait < 0.0 and _dragon_animator.current_animation == &"idle" and _rng.randf() < 0.35:
				_dragon_animator.play(&"hurt")
			drone_hit.emit()
			continue
		tracer.t = t
		var at: Vector3 = (tracer.from as Vector3).lerp(tracer.to, t)
		node.global_position = at
		if not at.is_equal_approx(tracer.to):
			node.look_at(tracer.to, Vector3.UP)
	_kick = maxf(0.0, _kick - delta * 14.0)
	if _gun != null and is_instance_valid(_gun):
		_gun.position = _gun.transform.basis.y.normalized() * -0.05 * _kick
	_flash.light_energy = maxf(0.0, _flash.light_energy - delta * 40.0)
	if _flash.light_energy <= 0.05:
		_flash_mesh.visible = false
	if _bolt_t >= 0.0:
		_bolt_t += delta / 0.38
		if _bolt_t >= 1.0:
			_bolt_t = -1.0
			_bolt.visible = false
			_bolt_sparks.global_position = _bolt_to + Vector3(0, 0.1, 0)
			_bolt_sparks.restart()
			_ground_flash.position = _bolt_to + Vector3(0, 0.6, 0)
			_ground_flash.light_energy = 5.0
			_shake = minf(_shake + 0.6, 1.0)
			bolt_landed.emit()
		else:
			var at := _bolt_from.lerp(_bolt_to, _bolt_t)
			_bolt.global_position = at
			_bolt.look_at(_bolt_to, Vector3.UP)
	_ground_flash.light_energy = maxf(0.0, _ground_flash.light_energy - delta * 12.0)

func _move_world(delta: float) -> void:
	var t := _clock
	for lamp in _lamps:
		var flicker := 1.0 + 0.08 * sin(t * 7.0 + float(lamp.phase)) + (0.0 if fmod(t + float(lamp.phase) * 3.0, 9.0) > 0.12 else -0.7)
		(lamp.light as OmniLight3D).light_energy = float(lamp.base) * flicker
	if _portal_ring != null:
		_portal_ring.rotate_object_local(Vector3.UP, delta * 0.9)
		var pulse := 0.5 + 0.5 * sin(t * 1.7)
		_portal_ring.scale = Vector3.ONE * (1.0 + 0.05 * pulse)
		_portal_light.light_energy = 1.8 + 1.6 * pulse
	if _sign != null:
		var cycle := fmod(t, 6.7)
		var off := cycle < 0.32 and fmod(cycle * 37.0, 1.0) < 0.5
		_sign.visible = not off
	var lap := fmod(t / 46.0, 1.0)
	_lander.position = Vector3(lerpf(-110.0, 110.0, lap), 30.0 + sin(lap * TAU) * 3.0, -85.0)
	_lander.rotation = Vector3(0.0, -PI / 2.0, sin(t * 0.6) * 0.04)
	_lander_blink.visible = fmod(t, 1.3) < 0.18
	var orbit := t * 0.21
	_scout.position = Vector3(10.0, 7.5, -26.0) + Vector3(cos(orbit) * 9.0, sin(t * 0.8) * 0.8, sin(orbit) * 5.0)
	_scout.rotation.y = -orbit
	_next_meteor -= delta
	if _next_meteor <= 0.0 and _meteor_t < 0.0:
		_next_meteor = _rng.randf_range(4.5, 10.0)
		var x := _rng.randf_range(-60.0, 40.0)
		_meteor_from = Vector3(x, _rng.randf_range(55.0, 75.0), -150.0)
		_meteor_to = _meteor_from + Vector3(_rng.randf_range(45.0, 70.0), -_rng.randf_range(22.0, 34.0), 0.0)
		_meteor_t = 0.0
		_meteor.visible = true
		meteor_passed.emit()
	if _meteor_t >= 0.0:
		_meteor_t += delta / 0.75
		if _meteor_t >= 1.0:
			_meteor_t = -1.0
			_meteor.visible = false
		else:
			_meteor.position = _meteor_from.lerp(_meteor_to, _meteor_t)
			_meteor.look_at(_meteor_to, Vector3.UP)
			_meteor.scale = Vector3.ONE * sin(_meteor_t * PI)

func _move_camera(delta: float) -> void:
	if _camera == null:
		return
	var t := _clock
	_pointer = _pointer.lerp(_pointer_goal, clampf(delta * 2.0, 0.0, 1.0))
	_shake = maxf(0.0, _shake - delta * 4.0)
	var drift := Vector3(sin(t * 0.21) * 0.22 + _pointer.x * 0.45, sin(t * 0.17) * 0.1 - _pointer.y * 0.22, sin(t * 0.13) * 0.18)
	var jitter := Vector3(sin(t * 61.0), cos(t * 53.0), 0.0) * 0.018 * _shake
	# A follow camera jogging behind the runner: a small bounce per stride.
	drift.y += _bob * 0.035
	var transform := _camera_rest
	transform.origin += transform.basis * (drift + jitter)
	transform.basis = transform.basis * Basis(Vector3.UP, -_pointer.x * 0.025 + sin(t * 0.09) * 0.01) * Basis(Vector3.RIGHT, -_pointer.y * 0.012)
	_camera.transform = transform

# ------------------------------------------------------------------ helpers

## Placement on the planet: s metres along the road (away from the viewer),
## x metres to its side, standing upright on the curved surface.
func _surface(x: float, s: float) -> Transform3D:
	var basis := Basis(Vector3.RIGHT, -s / RADIUS) * Basis(Vector3.BACK, -x / RADIUS)
	return Transform3D(basis, Vector3(0, -RADIUS, 0) + basis * Vector3(0, RADIUS, 0))

## Adds a piece of scenery that rides the rolling planet: x metres beside the
## road, s metres along it (from the hero), wrapped over one LOOP.
func _scroll(node: Node3D, x: float, s: float, yaw: float) -> void:
	_scrolling.append({"node": node, "x": x, "s": s, "yaw": yaw, "scale": node.scale})
	_world.add_child(node)
	_place(_scrolling[-1])

func _place(item: Dictionary) -> void:
	var s := wrapf(float(item.s) - _travelled, WINDOW_START, WINDOW_START + LOOP)
	var node := item.node as Node3D
	node.transform = _surface(float(item.x), s) * Transform3D(Basis(Vector3.UP, float(item.yaw)), Vector3.ZERO)
	node.scale = item.scale
	# Once scenery has slipped past the frame edge beside the camera it is
	# hidden, so a lamp head never smears across the lens on its way out.
	node.visible = s > -3.0

func _box(extent: Vector3, albedo: Color, emission: Color, energy: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = extent
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = 0.6
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = energy
	node.material_override = material
	return node

func _glow_material(albedo: Color, emission: Color, energy: float, unshaded: bool, alpha := 1.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(albedo, alpha)
	material.emission_enabled = true
	material.emission = emission
	material.emission_energy_multiplier = energy
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(emission * minf(energy, 2.0), alpha)
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

func _sparks(color: Color, count: int) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.amount = count
	sparks.lifetime = 0.5
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 2.5
	sparks.initial_velocity_max = 6.0
	sparks.gravity = Vector3(0, -9.0, 0)
	sparks.scale_amount_min = 0.6
	sparks.scale_amount_max = 1.2
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	sparks.scale_amount_curve = fade
	var quad := BoxMesh.new()
	quad.size = Vector3(0.06, 0.06, 0.06)
	sparks.mesh = quad
	sparks.material_override = _glow_material(color, color, 6.0, true)
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(sparks)
	return sparks
