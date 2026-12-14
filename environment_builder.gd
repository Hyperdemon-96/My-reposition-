class_name EnvironmentBuilder
extends RefCounted

## Desert late-afternoon lighting: warm angled sun, procedural sky,
## depth fog with an exponential fallback for older 4.x builds, and
## filmic tonemapping with a slight saturation/contrast lift.


static func build(parent: Node, quality: int = 1) -> Dictionary:
    var sun: DirectionalLight3D = DirectionalLight3D.new()
    sun.name = "Sun"
    sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
    sun.light_color = Color(1.0, 0.82, 0.62)
    sun.light_energy = 1.25
    sun.light_specular = 0.55
    sun.shadow_enabled = true
    sun.shadow_bias = 0.06
    sun.shadow_normal_bias = 1.2
    sun.shadow_opacity = 0.82
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 84.0
    sun.directional_shadow_blend_splits = true
    sun.directional_shadow_fade_start = 0.8
    sun.directional_shadow_split_1 = 0.12
    sun.directional_shadow_split_2 = 0.32
    sun.directional_shadow_split_3 = 0.62

    var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.24, 0.44, 0.62)
    sky_material.sky_horizon_color = Color(0.93, 0.68, 0.44)
    sky_material.sky_curve = 0.11
    sky_material.sky_energy_multiplier = 1.0
    sky_material.ground_bottom_color = Color(0.3, 0.21, 0.13)
    sky_material.ground_horizon_color = Color(0.79, 0.55, 0.34)
    sky_material.ground_curve = 0.07
    sky_material.ground_energy_multiplier = 0.85
    sky_material.sun_angle_max = 24.0
    sky_material.sun_curve = 0.07

    var sky: Sky = Sky.new()
    sky.sky_material = sky_material

    var env: Environment = Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_BG
    env.ambient_light_color = Color(0.58, 0.5, 0.41)
    env.ambient_light_energy = 0.55
    env.ambient_light_sky_contribution = 0.72
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.05
    env.tonemap_white = 1.0
    env.adjustment_enabled = true
    env.adjustment_brightness = 1.0
    env.adjustment_contrast = 1.05
    env.adjustment_saturation = 1.08
    env.fog_enabled = true
    env.fog_light_color = Color(0.86, 0.63, 0.43)
    env.fog_light_energy = 1.0
    env.fog_sun_scatter = 0.25
    env.fog_sky_affect = 0.35
    env.fog_density = 0.0026
    env.fog_depth_begin = 60.0
    env.fog_depth_end = 520.0
    env.fog_depth_curve = 1.0
    # Newer 4.x builds select depth fog explicitly; older builds use the
    # depth range directly alongside the exponential density above.
    if "fog_mode" in env:
        env.set("fog_mode", 1)
    env.glow_enabled = false
    env.glow_bloom = 0.05
    env.glow_intensity = 0.55
    env.glow_strength = 0.85

    var world_env: WorldEnvironment = WorldEnvironment.new()
    world_env.name = "WorldEnvironment"
    world_env.environment = env

    if parent != null and is_instance_valid(parent):
        parent.add_child(sun)
        parent.add_child(world_env)

    var data: Dictionary = {"light": sun, "world_env": world_env, "env": env}
    apply_quality(data, quality, true)
    return data


static func apply_quality(data: Dictionary, quality: int, shadows: bool) -> void:
    if data.is_empty():
        return
    var clamped_quality: int = clampi(quality, 0, 2)

    var sun: DirectionalLight3D = data.get("light", null) as DirectionalLight3D
    if sun != null and is_instance_valid(sun):
        sun.shadow_enabled = shadows
        match clamped_quality:
            0:
                sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
                sun.directional_shadow_max_distance = 70.0
            2:
                sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
                sun.directional_shadow_max_distance = 160.0
            _:
                sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
                sun.directional_shadow_max_distance = 84.0

    var env: Environment = data.get("env", null) as Environment
    if env == null:
        var world_env: WorldEnvironment = data.get("world_env", null) as WorldEnvironment
        if world_env != null and is_instance_valid(world_env):
            env = world_env.environment
    if env == null:
        return
    env.fog_enabled = true
    match clamped_quality:
        0:
            env.fog_depth_begin = 45.0
            env.fog_depth_end = 430.0
            env.fog_density = 0.0038
            env.glow_enabled = false
        2:
            env.fog_depth_begin = 75.0
            env.fog_depth_end = 640.0
            env.fog_density = 0.0018
            env.glow_enabled = true
        _:
            env.fog_depth_begin = 60.0
            env.fog_depth_end = 520.0
            env.fog_density = 0.0026
            env.glow_enabled = false
    env.fog_depth_curve = 1.0
    if "fog_mode" in env:
        env.set("fog_mode", 1)
