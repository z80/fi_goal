extends SceneTree
## Loads every script and scene, so parse errors anywhere in the project are reported.


func _initialize() -> void:
	var bad := scan("res://")
	print("scripts and scenes that do not load: ", bad)
	quit(1 if bad > 0 else 0)


func scan(folder: String) -> int:
	var bad := 0
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd") or name.ends_with(".tscn"):
			var resource := ResourceLoader.load(folder.path_join(name))
			if resource == null or (resource is GDScript and not resource.can_instantiate()):
				bad += 1
				print("cannot load ", folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		if not name in [".godot", "android", "docs"]:
			bad += scan(folder.path_join(name))
	return bad
