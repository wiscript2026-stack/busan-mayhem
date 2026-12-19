extends Node3D

signal quality_changed(which: int)

const DAY = preload("res://art/kloofendal_48d_partly_cloudy_puresky.exr")
const SUNSET = preload("res://art/qwantani_sunset_puresky.exr")
const SEA := -1.65
const Terrain = preload("res://game/terrain.gd")
const BRIDGE := Vector2(-513.613,802.517)
const DECK := 45.
var terrain := Terrain.new()
const EYE := 1.78

var env := Environment.new()
var sun := DirectionalLight3D.new()
var panorama := PanoramaSkyMaterial.new()
var moonlight := ShaderMaterial.new()
var ocean := ShaderMaterial.new()
var grain: Texture2D
var lighting: Array[ShaderMaterial] = []
var quality := 1
var hour := 0

static func height(x: float,z: float) -> float:
	return Terrain.height(x,z)

static func district(p: Vector3) -> String:
	var delta := Vector2(p.x,p.z)-BRIDGE
	if absf(delta.dot(Vector2(.785,.62)))<26. and delta.length()<1120 and p.y>8: return "광안대교"
	if height(p.x,p.z)< -1.:
		return "수영강" if p.z< -800 else "수영만"
	if p.x>1800:return "해운대"
	if p.x>1250 and p.z> -600:return "동백섬"
	if p.x>440 and p.z> -710:return "마린시티"
	if p.x> -380 and p.z< -1020:return "센텀시티"
	if p.x< -1700 and p.z>640:return "남천동"
	if p.x< -1550 and p.z< -1360:return "수영동"
	if p.x> -960:return "민락동"
	if p.x> -1850 and p.z> -265 and p.z<760 and height(p.x+90,p.z+50)< -1.:return "광안리 해수욕장"
	return "광안리"

func setup() -> void:
	add_child(terrain)
	var noise := FastNoiseLite.new()
	noise.frequency = .092
	noise.fractal_octaves = 4
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var img := noise.get_seamless_image(384,384)
	img.generate_mipmaps()
	grain = ImageTexture.create_from_image(img)
	terrain.setup(grain)
	moonlight.shader=preload("res://materials/night.gdshader")
	moonlight.set_shader_parameter("clouds",grain)
	var world := WorldEnvironment.new()
	add_child(world)
	world.environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky.sky_material = panorama
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = .93
	env.tonemap_white = 6.4
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = .54
	env.ambient_light_color = Color("#c9d5ee")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_sky_affect = .08
	env.fog_light_energy = .64
	env.fog_sun_scatter = .085
	env.glow_intensity = .32
	env.glow_bloom = .008
	env.glow_hdr_threshold = 1.18
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.ssao_radius = 1.9
	env.ssao_intensity = 2.15
	env.ssao_light_affect = .26
	env.ssao_detail = .85
	env.ssao_power = 1.46
	env.ssr_depth_tolerance = 1.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.035
	env.adjustment_saturation = .99
	add_child(sun)
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = .033
	sun.shadow_normal_bias = 1.
	sun.shadow_blur = 1.18
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(15200,15200)
	plane.subdivide_depth = 280
	plane.subdivide_width = 280
	water.mesh = plane
	ocean.shader = preload("res://materials/ocean.gdshader")
	ocean.set_shader_parameter("ripple",grain)
	ocean.set_shader_parameter("cover",terrain.tex)
	water.material_override = ocean
	water.position.y = SEA
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lighting.append(ocean)
	add_child(water)

func set_hour(which: int) -> void:
	hour = which
	panorama.panorama = DAY if hour == 0 else SUNSET
	panorama.energy_multiplier = [.65,.28,.025][hour]
	env.sky.sky_material = moonlight if hour == 2 else panorama
	env.sky_rotation = Vector3(0,[2.04,2.39,0.][hour],0)
	env.ambient_light_energy = [.51,.64,.28][hour]
	env.fog_light_color = [Color("#a6c5df"),Color("#d29d90"),Color("#344c77")][hour]
	env.fog_density = [.000217,.000237,.000256][hour]
	sun.light_color = [Color("#fff2dd"),Color("#ffba84"),Color("#92b3ff")][hour]
	sun.light_energy = [1.86,1.66,.34][hour]
	sun.rotation_degrees = [Vector3(-38,54,0),Vector3(-10,66,0),Vector3(-16,-122,0)][hour]
	env.glow_intensity=[.25,.32,.62][hour]
	for mat in lighting: mat.set_shader_parameter("night",[0.0,.33,1.0][hour])

func set_quality(which: int) -> void:
	quality = which
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	var high := quality==2 and forward
	var viewport := get_viewport()
	viewport.scaling_3d_scale = [.68,1.,1.][quality]
	viewport.use_taa = high
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if high else (Viewport.SCREEN_SPACE_AA_SMAA if quality>0 and forward else Viewport.SCREEN_SPACE_AA_FXAA)
	RenderingServer.directional_shadow_atlas_set_size(4096 if high else 2048,true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = .041 if high else .167
	sun.directional_shadow_split_2 = .143
	sun.directional_shadow_split_3 = .38
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_max_distance = 720 if high else 310
	env.glow_enabled = quality > 0
	env.ssao_enabled = high
	env.ssr_enabled = quality >= 1 and forward
	env.ssr_max_steps = 80 if high else 32
	quality_changed.emit(which)
