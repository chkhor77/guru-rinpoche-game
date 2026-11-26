extends SceneTree

## Headless check that every GDScript file in the project parses and compiles.
##
## Vendored from .agents/skills/godot-gdscript/assets/check_scripts_compile.gd so
## that CI works on a fresh checkout (.agents/ is not committed to this repo).
## Keep this copy in sync if the skill's version changes.
##
## Unlike `godot --check-only`, this runs with the project's autoloads and global
## class_name types registered, so scripts that reference an autoload by name are
## not falsely reported as broken.
##
## Run from the project folder (import first on a fresh checkout):
##   godot --headless --path . --import
##   godot --headless --path . --script res://testing/suites/compile_check.gd
##
## Exit 0 = every script compiled, exit 1 = at least one did not. The engine prints
## the parse error and line number above each "BROKEN" line on stderr.
## Loading a script runs no _ready()/_init(), but static variable initialisers do run.


func _initialize() -> void:
	var own_path: String = get_script().resource_path
	var broken: int = 0
	var total: int = 0
	for path: String in gd_files("res://"):
		if path == own_path:
			continue  # never check this runner itself
		total += 1
		var script: Script = load(path) as Script
		if script == null or not script.can_instantiate():
			broken += 1
			printerr("BROKEN ", path)
	print("scripts checked: %d, broken: %d" % [total, broken])
	quit(1 if broken > 0 else 0)


## Recursively collects every .gd path under `dir`, skipping hidden folders
## (.godot/, .git/, .agents/) and anything beneath a .gdignore marker.
func gd_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return out
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "gd":
			out.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			out.append_array(gd_files(dir.path_join(sub)))
	return out
