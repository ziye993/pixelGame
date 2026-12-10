extends SceneTree
## Headless check launcher.
##
## A script started with --script is compiled before autoloads such as
## Locale are registered, so checks that name an autoload fail to parse
## (godotengine/godot#111488). This launcher names nothing; by the time
## _initialize runs the autoloads exist, so it loads the requested check
## then and hands this SceneTree over to it.
##
## Usage: set PIXELGAME_CHECK=res://tests/check_x.gd, then
##   godot --headless --path client --script res://tests/run_check.gd
## (an environment variable, because some checks read their own user args).

const Swap := preload("res://tests/run_check_swap.gd")

func _initialize() -> void:
	var path := OS.get_environment("PIXELGAME_CHECK")
	if path.is_empty():
		printerr("run_check: set PIXELGAME_CHECK to the check script path")
		quit(2)
		return
	var check: Script = load(path)
	if check == null or not check.can_instantiate():
		printerr("run_check: could not compile %s" % path)
		quit(3)
		return
	Callable(Swap, "swap").call_deferred(self, check)
