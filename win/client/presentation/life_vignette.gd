extends ColorRect

const VignetteShader = preload("res://presentation/life_vignette.gdshader")
const DOWNED_TINT := Color("#302031")
const RETURN_TINT := Color("#65b5ad")

var _effect := ShaderMaterial.new()
var _downed := false
var _elapsed := 0.0

func _ready() -> void:
	name = "LifeTransition"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_effect.shader = VignetteShader
	material = _effect
	hide()

func play(downed: bool) -> void:
	if visible and _downed == downed:
		return
	_downed = downed
	_elapsed = 0.0
	_effect.set_shader_parameter("tint", DOWNED_TINT if downed else RETURN_TINT)
	_effect.set_shader_parameter("inner_radius", 0.52 if downed else 0.73)
	_effect.set_shader_parameter("opacity", 0.0)
	show()

func advance(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	var duration := 0.60 if _downed else 0.36
	if _elapsed >= duration:
		hide()
		return
	var peak := 0.44 if _downed else 0.14
	var enter := 0.075 if _downed else 0.095
	var release := 0.13 if _downed else 0.10
	var envelope := smoothstep(0.0, enter, _elapsed) * (1.0 - smoothstep(release, duration, _elapsed))
	_effect.set_shader_parameter("opacity", peak * envelope)
