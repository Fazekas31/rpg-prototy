# res://tests/compile_shaders.gd
# Run with: godot --headless --path . --script res://tests/compile_shaders.gd
extends SceneTree


func _initialize() -> void:
	var paths: PackedStringArray = _find_files("res://", "gdshader")
	var broken: int = 0
	for path: String in paths:
		print("compiling ", path)
		var shader: Shader = load(path) as Shader
		if shader == null:
			printerr("BROKEN SHADER (null): ", path)
			broken += 1
			continue
		var uniforms: Array = shader.get_shader_uniform_list()
		if uniforms.is_empty():
			printerr("BROKEN SHADER (no uniforms / compile check empty): ", path)
			broken += 1
	print("Compiled %d shaders (broken=%d)" % [paths.size(), broken])
	quit(1 if (paths.is_empty() or broken > 0) else 0)


func _find_files(dir: String, ext: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return found
	for file_name: String in DirAccess.get_files_at(dir):
		if file_name.get_extension() == ext:
			found.append(dir.path_join(file_name))
	for sub: String in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			found.append_array(_find_files(dir.path_join(sub), ext))
	return found
