extends Control
class_name CS16ScopeOverlay
## Reconstructed classic CS16 optic overlay; original sprite files are not present in this project.

var _enabled := false
var _weapon_name := ""
var _scope_level := 0
var _mask_material: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float aspect_ratio = 1.0;
uniform float radius = 0.48;
void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(aspect_ratio, 1.0);
	if (length(centered) < radius) {
		discard;
	}
	COLOR = vec4(0.0, 0.0, 0.0, 0.985);
}
"""
	_mask_material = ShaderMaterial.new()
	_mask_material.shader = shader


func set_scope(enabled: bool, weapon_name: String, level: int) -> void:
	_enabled = enabled
	_weapon_name = weapon_name
	_scope_level = level
	visible = enabled
	queue_redraw()


func _draw() -> void:
	if not _enabled:
		return
	var center := size * 0.5
	var is_sniper := _weapon_name in ["awp", "scout", "g3sg1", "sg550"]
	if is_sniper:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var mask_rect := Rect2(Vector2.ZERO, size)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(mask_rect, Color(0.0, 0.0, 0.0, 0.0), false)
		var aspect := size.x / maxf(size.y, 1.0)
		_mask_material.set_shader_parameter("aspect_ratio", aspect)
		var radius := minf(size.x, size.y) * 0.48
		draw_circle(center, radius, Color(0.0, 0.0, 0.0, 0.0))
		# The dark surround is supplied by the shader on a full-screen quad.
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE, true, -1.0, false, _mask_material)
		var ring_color := Color(0.035, 0.035, 0.035, 1.0)
		draw_arc(center, radius, 0.0, TAU, 128, ring_color, 2.0, true)
		var reticle := Color(0.04, 0.04, 0.04, 0.92)
		var gap := 5.0
		var reach := radius * 0.9
		draw_line(Vector2(center.x, center.y - reach), Vector2(center.x, center.y - gap), reticle, 1.0, true)
		draw_line(Vector2(center.x, center.y + gap), Vector2(center.x, center.y + reach), reticle, 1.0, true)
		draw_line(Vector2(center.x - reach, center.y), Vector2(center.x - gap, center.y), reticle, 1.0, true)
		draw_line(Vector2(center.x + gap, center.y), Vector2(center.x + reach, center.y), reticle, 1.0, true)
		draw_circle(center, 1.25, reticle)
	else:
		var reticle := Color(0.72, 0.9, 0.58, 0.95)
		var gap := 4.0
		var reach := 22.0 if _scope_level == 1 else 28.0
		draw_line(Vector2(center.x, center.y - reach), Vector2(center.x, center.y - gap), reticle, 1.0, true)
		draw_line(Vector2(center.x, center.y + gap), Vector2(center.x, center.y + reach), reticle, 1.0, true)
		draw_line(Vector2(center.x - reach, center.y), Vector2(center.x - gap, center.y), reticle, 1.0, true)
		draw_line(Vector2(center.x + gap, center.y), Vector2(center.x + reach, center.y), reticle, 1.0, true)
		draw_circle(center, 1.5, reticle)
