@tool
class_name AirportStyle
extends RefCounted
## Shared materials for the rebuilt airport: a "miniature world" look, so stylized shapes with believable
## surfaces (polished floors, real glass, brushed metal, warm wood, worn concrete and asphalt).
## Every material is made once and cached, so all airport pieces share them (fewer draw-state changes).

# Declaring tracking variables
static var _cache: Dictionary = {} # material name -> the material


static func get_material(key: String) -> Material:
	## This function gives a shared material by name (made the first time it is asked for)
	# key: one of the names in _make below, e.g. "glass" or "concrete"
	if not _cache.has(key):
		_cache[key] = _make(key)
	return _cache[key]


static func noise_texture(seed_value: int, frequency: float, as_normal: bool = false, size: int = 512) -> NoiseTexture2D:
	## This function makes a seamless noise texture, used for stains, grain and bumps
	# seed_value: which noise pattern
	# frequency: how fine the pattern is
	# as_normal: true to make a normal map out of it (for bumps)
	# size: texture width and height in pixels
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	if as_normal:
		tex.as_normal_map = true
		tex.bump_strength = 6.0
	return tex


static func _surface(color: Color, roughness: float, grain: float = 0.0, scale: float = 0.1, bump: bool = false) -> StandardMaterial3D:
	## This function makes an opaque material, optionally with stains in the colour and bumps
	# color: base colour
	# roughness: 0 mirror .. 1 chalk
	# grain: how strong the stains are (0 = flat colour)
	# scale: world metres -> texture repeats (smaller = bigger stains)
	# bump: true to add a soft normal map
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	# servers and bots draw nothing: skip making noise textures there (it takes a moment of CPU on load)
	if DisplayServer.get_name() == "headless":
		return mat
	if grain > 0.0:
		# the noise darkens the colour in soft patches; triplanar so any box gets it without UVs
		var tex := noise_texture(int(color.r * 1000.0 + color.g * 100.0), 0.02)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0 - grain, 1.0 - grain, 1.0 - grain))
		ramp.set_color(1, Color(1, 1, 1))
		tex.color_ramp = ramp
		mat.albedo_texture = tex
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * scale
	if bump:
		mat.normal_enabled = true
		mat.normal_texture = noise_texture(7, 0.06, true, 256)
		mat.normal_scale = 0.35
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * scale
	return mat


static func _make(key: String) -> Material:
	## This function builds one named material
	# key: the material name
	match key:
		"floor": # polished terrazzo: light, warm and a little shiny
			var mat := _surface(Color(0.86, 0.83, 0.78), 0.18, 0.12, 0.08)
			mat.metallic_specular = 0.7
			return mat
		"floor_inlay": # darker stone bands in the terminal floor
			return _surface(Color(0.24, 0.27, 0.32), 0.22, 0.1, 0.1)
		"concrete":
			return _surface(Color(0.74, 0.72, 0.68), 0.85, 0.18, 0.06, true)
		"concrete_dark":
			return _surface(Color(0.46, 0.46, 0.45), 0.9, 0.2, 0.06, true)
		"white_metal": # painted aluminium cladding
			var mat := _surface(Color(0.93, 0.94, 0.95), 0.35, 0.04, 0.05)
			mat.metallic = 0.3
			return mat
		"steel": # brushed mullions and frames
			var mat := _surface(Color(0.55, 0.58, 0.62), 0.32)
			mat.metallic = 0.85
			return mat
		"dark_steel":
			var mat := _surface(Color(0.16, 0.18, 0.21), 0.4)
			mat.metallic = 0.7
			return mat
		"wood": # warm timber soffits and slats
			return _surface(Color(0.72, 0.5, 0.3), 0.55, 0.22, 0.25)
		"glass": # clear blue-green glazing that still shows the sky
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.55, 0.75, 0.82, 0.28)
			mat.metallic = 0.6
			mat.roughness = 0.04
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			return mat
		"glass_tinted": # darker glass for the tower cab and bridge
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.18, 0.3, 0.36, 0.55)
			mat.metallic = 0.8
			mat.roughness = 0.03
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			return mat
		"brand_blue": # Antsy Air blue, matches the plane livery
			return _surface(Color(0.1, 0.2, 0.62), 0.45)
		"brand_yellow":
			return _surface(Color(0.98, 0.78, 0.12), 0.45)
		"rubber": # bellows, tyres, door seals
			return _surface(Color(0.08, 0.08, 0.09), 0.9)
		"asphalt":
			return _surface(Color(0.2, 0.2, 0.21), 0.92, 0.25, 0.03, true)
		"paint_white": # runway paint: a little worn
			return _surface(Color(0.93, 0.93, 0.9), 0.7, 0.15, 0.15)
		"paint_yellow": # taxi and apron lines
			return _surface(Color(0.96, 0.75, 0.1), 0.7, 0.15, 0.15)
		"paint_red":
			return _surface(Color(0.78, 0.1, 0.08), 0.7, 0.1, 0.15)
		"light_warm": # glowing fixtures (pendants, signs)
			return _glow(Color(1.0, 0.86, 0.62), 3.0)
		"light_white":
			return _glow(Color(0.95, 0.97, 1.0), 4.0)
		"light_red":
			return _glow(Color(1.0, 0.12, 0.08), 5.0)
		"light_green":
			return _glow(Color(0.2, 1.0, 0.35), 5.0)
		"light_blue":
			return _glow(Color(0.25, 0.45, 1.0), 4.0)
		"light_amber":
			return _glow(Color(1.0, 0.6, 0.1), 4.0)
		"screen": # departure boards
			return _glow(Color(0.05, 0.07, 0.12), 0.6)
		"grass_tall": # giant grass blades around the field
			var mat := _surface(Color(0.33, 0.55, 0.2), 0.6, 0.25, 0.05)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			return mat
		"can_red": # glossy painted aluminium
			var mat := _surface(Color(0.78, 0.06, 0.07), 0.22)
			mat.metallic = 0.5
			return mat
		"can_metal": # bare aluminium / tin
			var mat := _surface(Color(0.78, 0.8, 0.82), 0.25, 0.05, 0.05)
			mat.metallic = 0.95
			return mat
		"paper_white":
			var mat := _surface(Color(0.95, 0.94, 0.9), 0.85, 0.06, 0.08)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			return mat
		"cardboard":
			return _surface(Color(0.62, 0.45, 0.28), 0.9, 0.15, 0.1)
		"lid_brown":
			return _surface(Color(0.24, 0.16, 0.11), 0.45)
		"sugar": # sparkly white grains
			var mat := _surface(Color(0.97, 0.97, 0.95), 0.55, 0.08, 0.4, true)
			mat.normal_scale = 1.0
			return mat
		"pencil_yellow":
			return _surface(Color(0.98, 0.72, 0.08), 0.4)
		"eraser_pink":
			return _surface(Color(0.95, 0.5, 0.55), 0.9)
		"graphite":
			var mat := _surface(Color(0.15, 0.15, 0.17), 0.35)
			mat.metallic = 0.6
			return mat
		"coin_silver":
			var mat := _surface(Color(0.8, 0.8, 0.78), 0.3, 0.1, 0.1)
			mat.metallic = 1.0
			return mat
		"coin_copper":
			var mat := _surface(Color(0.72, 0.42, 0.25), 0.35, 0.15, 0.1)
			mat.metallic = 1.0
			return mat
		"label_peach": # the paper label on the tin can hangar
			return _surface(Color(0.98, 0.62, 0.38), 0.8)
		"water_still":
			var mat := _surface(Color(0.2, 0.4, 0.5), 0.05)
			mat.metallic = 0.3
			return mat
		"crumb": # baked crust
			return _surface(Color(0.72, 0.5, 0.26), 0.9, 0.3, 0.5, true)
	push_warning("AirportStyle: unknown material '%s'" % key)
	return _surface(Color.MAGENTA, 0.5)


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	## This function makes a material that lights itself (no real light is added)
	# color: glow colour
	# energy: how bright
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
