extends SceneTree

## Thin launcher for the behavioural test suite.
##
## Run via:
##   godot --headless --path . --import
##   godot --headless --path . --script res://testing/suites/run_tests.gd
##
## Why a launcher? A --script entry point is PARSED before the autoload
## singletons (GameClock, EventBus, ...) are registered as globals. If the test
## suite were the entry point, its references to autoload-dependent game classes
## (CorruptedSpirit, BuildingPlot, ...) would fail to compile with
## "Identifier not found: GameClock".
##
## This launcher has NO game-class or autoload references, so it compiles
## cleanly at startup. In _initialize() -- which runs AFTER the autoloads are
## registered -- it loads the real suite and drives it, so every game class
## resolves. The suite reports the failure count and this launcher forwards it
## as the process exit code (Godot's exit code only reflects what we pass to quit()).

const SUITE_SCRIPT := "res://testing/suites/godot_test_suite.gd"


func _initialize() -> void:
	var suite_script: GDScript = load(SUITE_SCRIPT) as GDScript
	if suite_script == null or not suite_script.can_instantiate():
		printerr("Could not load test suite at ", SUITE_SCRIPT)
		quit(1)
		return

	var suite: RefCounted = suite_script.new() as RefCounted
	var failed: int = suite.run_all()
	quit(1 if failed > 0 else 0)
