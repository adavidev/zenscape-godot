extends CompositorEffect
## The valley mist's march (shaders/valley_mist_march.glsl), on the camera's
## compositor after the opaque pass and before the see-through one: half the
## render's size each axis (`scale` 2; 1 the whole render), into `light` (the
## mist's scattered light, rgb, and what shows through, a) and `dist` (the
## distance each march pixel's depth stood at). The composite
## (shaders/valley_mist_composite.gdshader, drawn in the see-through pass)
## upsamples them against the full depth. The driver (valley_mist.gd) hands in
## `params`, the pool map's and the noise's textures every frame; `active`
## false skips the pass.

const TRAIL := 32
const FLOATS := (15+TRAIL)*4

var light := Texture2DRD.new()
var dist := Texture2DRD.new()
var params := PackedFloat32Array()
var pool := RID()
var noise := RID()
var active := false
var scale := 2
## Half-size march and the render's size, as last allocated.
var size := Vector2i.ZERO
var full_size := Vector2i.ZERO
var runs := 0

var _rd: RenderingDevice
var _shader := RID()
var _pipeline := RID()
var _buffer := RID()
var _linear := RID()
var _repeat := RID()
var _nearest := RID()
var _flat := RID()
var _flat3 := RID()
var _light := RID()
var _dist := RID()

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_depth = true
	needs_motion_vectors = false
	_rd = RenderingServer.get_rendering_device()
	params.resize(FLOATS)
	if _rd != null: RenderingServer.call_on_render_thread(_setup)

func _setup() -> void:
	var spirv: RDShaderSPIRV = preload("res://shaders/valley_mist_march.glsl").get_spirv()
	if not spirv.compile_error_compute.is_empty():
		push_error("valley mist: "+spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	_buffer = _rd.storage_buffer_create(FLOATS*4)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _rd.sampler_create(state)
	state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	state.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_repeat = _rd.sampler_create(state)
	_nearest = _rd.sampler_create(RDSamplerState.new())
	var flat := RDTextureFormat.new()
	flat.width = 1
	flat.height = 1
	flat.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	flat.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_flat = _rd.texture_create(flat,RDTextureView.new(),[PackedFloat32Array([0.0,0.0,0.0,0.0]).to_byte_array()])
	flat.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	flat.depth = 1
	_flat3 = _rd.texture_create(flat,RDTextureView.new(),[PackedFloat32Array([0.5,0.5,0.5,0.5]).to_byte_array()])

func ready() -> bool:
	return _pipeline.is_valid()

## The render's internal size, before the frame is drawn (as
## cloud_volume_effect.gd). Never from the callback: repointing a texture
## drops the composite's uniform set until the next frame, so the composite
## drew that frame without its uniforms on every step of the 3D scale.
func resize(render_size: Vector2i) -> void:
	var whole := render_size.max(Vector2i(4,4))
	if whole == full_size: return
	full_size = whole
	size = Vector2i(ceili(whole.x/float(scale)),ceili(whole.y/float(scale)))
	RenderingServer.call_on_render_thread(_allocate)

## The targets at `size` (on the render thread). New targets are made and
## the textures repointed before the old ones go (as cloud_volume_effect.gd:
## never blank a Texture2DRD a material holds).
func _allocate() -> void:
	var old := [_light,_dist]
	_light = _target(size,RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_dist = _target(size,RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	_rd.texture_clear(_light,Color(0.0,0.0,0.0,1.0),0,1,0,1)
	light.texture_rd_rid = _light
	dist.texture_rd_rid = _dist
	for rid: RID in old:
		if rid.is_valid() and _rd.texture_is_valid(rid): _rd.free_rid(rid)

func _target(want: Vector2i, data_format: int) -> RID:
	var format := RDTextureFormat.new()
	format.width = want.x
	format.height = want.y
	format.format = data_format
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	return _rd.texture_create(format,RDTextureView.new())

func _sampled(binding: int, sampler: RID, texture: RID, fallback: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u.binding = binding
	u.add_id(sampler)
	u.add_id(texture if texture.is_valid() and _rd.texture_is_valid(texture) else fallback)
	return u

func _image(binding: int, texture: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = binding
	u.add_id(texture)
	return u

func _render_callback(_type: int, data: RenderData) -> void:
	if not active or not ready(): return
	var buffers: RenderSceneBuffersRD = data.get_render_scene_buffers()
	if buffers == null: return
	var whole := buffers.get_internal_size()
	if whole.x < 4 or whole.y < 4 or not _light.is_valid(): return
	var depth := buffers.get_depth_layer(0,false)
	if not depth.is_valid(): return
	_rd.capture_timestamp("Valley mist")
	var p := params
	p[44] = size.x
	p[45] = size.y
	p[46] = full_size.x
	p[47] = full_size.y
	var bytes := p.to_byte_array()
	_rd.buffer_update(_buffer,0,bytes.size(),bytes)
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = 0
	u.add_id(_buffer)
	var set := UniformSetCacheRD.get_cache(_shader,0,[
		u,
		_sampled(1,_nearest,depth,_flat),
		_sampled(2,_linear,pool,_flat),
		_sampled(3,_repeat,noise,_flat3),
		_image(4,_light),
		_image(5,_dist)])
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list,_pipeline)
	_rd.compute_list_bind_uniform_set(list,set,0)
	_rd.compute_list_dispatch(list,ceili(size.x/8.0),ceili(size.y/8.0),1)
	_rd.compute_list_end()
	_rd.capture_timestamp("Valley mist done")
	runs += 1

func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or _rd == null: return
	light.texture_rd_rid = RID()
	dist.texture_rd_rid = RID()
	for rid in [_light,_dist,_buffer,_flat,_flat3,_linear,_repeat,_nearest,_pipeline,_shader]:
		if rid.is_valid(): _rd.free_rid(rid)
