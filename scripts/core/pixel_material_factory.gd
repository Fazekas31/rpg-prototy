class_name PixelMaterialFactory
extends RefCounted

## Fábrica de materiais foscos procedurais em baixa resolução filtrados em Nearest,
## seguindo a paleta terrosa sombria extraída de docs/references/.


static func create_matte_material(
	base_color: Color,
	variance: float = 0.06,
	roughness: float = 0.92,
	seed_val: int = 1,
	tex_size: int = 64,
	uv_scale: Vector3 = Vector3.ONE
) -> StandardMaterial3D:
	var size: int = maxi(8, tex_size)
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	for y: int in range(size):
		for x: int in range(size):
			var fine: float = rng.randf_range(-variance, variance)
			var delta: float = fine * 0.85
			var c: Color = Color(
				clampf(base_color.r + delta, 0.0, 1.0),
				clampf(base_color.g + delta, 0.0, 1.0),
				clampf(base_color.b + delta, 0.0, 1.0),
				base_color.a
			)
			img.set_pixel(x, y, c)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = uv_scale
	mat.roughness = clampf(roughness, 0.0, 1.0)
	mat.metallic = 0.0
	return mat


static func create_wet_puddle_material(base_color: Color = Color(0.17, 0.20, 0.22, 0.94)) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.roughness = 0.08
	mat.metallic = 0.15
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func create_emissive_material(
	base_color: Color,
	emission_color: Color,
	energy: float = 2.6
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.emission_enabled = true
	mat.emission = emission_color
	mat.emission_energy_multiplier = maxf(0.0, energy)
	mat.roughness = 0.35
	return mat
