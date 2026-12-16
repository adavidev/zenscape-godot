extends MeshInstance3D
## A soft glow round the player's plane while it is on the ghost's line
## (ghost_lines.gd `on_line`; opt-in, `--ghost-glow`). One camera-facing quad
## a little behind the plane (so the plane covers its middle and it reads as a
## halo), added onto what is behind it, its strength a shader uniform. Hidden
## while the signal is off; no mesh work per frame.

const LaunchArgs = preload("res://scripts/launch_args.gd")

## The quad's size (m), how far behind the plane (from the eye) it sits, its colour
## (the trail's lit colour) and its strength at full.
const SIZE := 9.0
const BEHIND := 2.5
const COLOR := Color(0.45,1.0,0.82)
const STRENGTH := 0.55

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.45, 1.0, 0.82, 1.0);
uniform float strength = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = pow(max(1.0 - r, 0.0), 2.2);
	ALBEDO = tint.rgb * a * strength;
}
"""

var _mat: ShaderMaterial

static func wanted() -> bool:
	for a: String in LaunchArgs.user_args():
		if a == "--ghost-glow" or a == "--ghost-glow=1": return true
	return false

func _ready() -> void:
	name = "GhostGlow"
	top_level = true
	var q := QuadMesh.new()
	q.size = Vector2(SIZE,SIZE)
	mesh = q
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter(&"tint",COLOR)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

## One frame: `on` the eased on-the-line signal (0..1).
func step(on: float, game: Node) -> void:
	visible = on > 0.01 and game != null and game.get("plane") != null
	if not visible: return
	var at: Vector3 = game.plane.position
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var away := at-cam.global_position
		if away.length() > 0.1: at += away.normalized()*BEHIND
	global_position = at
	_mat.set_shader_parameter(&"strength",STRENGTH*smoothstep(0.0,1.0,on))
