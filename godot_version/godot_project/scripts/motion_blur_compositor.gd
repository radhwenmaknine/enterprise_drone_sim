class_name MotionBlurCompositor
extends CompositorEffect
## Lightweight camera-velocity Motion Blur CompositorEffect for Godot 4.3 Forward+.
## Automatically disabled in headless mode, Low quality, thermal view, and photo capture.

@export var blur_strength: float = 0.45

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _prev_vp: Projection = Projection.IDENTITY
var _has_prev_vp: bool = false

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	_rd = RenderingServer.get_rendering_device()
	if _rd != null:
		RenderingServer.call_on_render_thread(_init_compute)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		if _shader.is_valid():
			_rd.free_rid(_shader)
		if _sampler.is_valid():
			_rd.free_rid(_sampler)

func _init_compute() -> void:
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_compute = """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform image2D color_image;
layout(set = 0, binding = 1) uniform sampler2D depth_tex;

layout(push_constant, std430) uniform Params {
	vec2 raster_size;
	float strength;
	float pad0;
	mat4 reproj_mat;
} params;

void main() {
	ivec2 uv_i = ivec2(gl_GlobalInvocationID.xy);
	ivec2 sz = ivec2(params.raster_size);
	if (uv_i.x >= sz.x || uv_i.y >= sz.y) {
		return;
	}
	vec2 uv = (vec2(uv_i) + 0.5) / params.raster_size;
	float depth = textureLod(depth_tex, uv, 0.0).r;
	if (depth <= 0.0001) {
		return;
	}
	vec4 ndc = vec4(uv * 2.0 - 1.0, depth, 1.0);
	vec4 prev_clip = params.reproj_mat * ndc;
	vec2 prev_uv = (prev_clip.xy / max(0.0001, prev_clip.w)) * 0.5 + 0.5;
	vec2 vel = clamp((uv - prev_uv) * params.strength, vec2(-0.025), vec2(0.025));
	if (dot(vel, vel) < 1e-7) {
		return;
	}
	vec4 acc = imageLoad(color_image, uv_i);
	for (int i = 1; i <= 4; i++) {
		float t = float(i) * 0.25;
		ivec2 s_uv = clamp(ivec2((uv - vel * t) * params.raster_size), ivec2(0), sz - ivec2(1));
		acc += imageLoad(color_image, s_uv);
	}
	imageStore(color_image, uv_i, acc * 0.2);
}
"""
	var spirv := _rd.shader_compile_spirv_from_source(src)
	if spirv.compile_error_compute != "":
		push_warning("MotionBlurCompositor compile error: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	var samp_state := RDSamplerState.new()
	samp_state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	samp_state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(samp_state)

func _pack_mat4(m: Projection, out: PackedFloat32Array, offset: int) -> void:
	var cols := [m.x, m.y, m.z, m.w]
	for c in range(4):
		var v: Vector4 = cols[c]
		out[offset + c * 4 + 0] = v.x
		out[offset + c * 4 + 1] = v.y
		out[offset + c * 4 + 2] = v.z
		out[offset + c * 4 + 3] = v.w

func _render_callback(p_effect_callback_type: int, p_render_data: RenderData) -> void:
	if _rd == null or not _pipeline.is_valid() or p_effect_callback_type != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT:
		return
	var rsb := p_render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	var rsd := p_render_data.get_render_scene_data()
	if rsb == null or rsd == null:
		return
	var sz: Vector2i = rsb.get_internal_size()
	if sz.x <= 0 or sz.y <= 0:
		return
	var cam_xf := rsd.get_cam_transform()
	var cam_proj := rsd.get_cam_projection()
	var view_mat := Projection(cam_xf.affine_inverse())
	var curr_vp := cam_proj * view_mat
	if not _has_prev_vp:
		_prev_vp = curr_vp
		_has_prev_vp = true
		return
	var curr_inv_vp := curr_vp.inverse()

	var color_img: RID = rsb.get_color_layer(0)
	var depth_img: RID = rsb.get_depth_layer(0)
	if not color_img.is_valid() or not depth_img.is_valid():
		_prev_vp = curr_vp
		return

	var u_color := RDUniform.new()
	u_color.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u_color.binding = 0
	u_color.add_id(color_img)

	var u_depth := RDUniform.new()
	u_depth.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u_depth.binding = 1
	u_depth.add_id(_sampler)
	u_depth.add_id(depth_img)

	var uset := UniformSetCacheRD.get_cache(_shader, 0, [u_color, u_depth])
	var reproj_mat := _prev_vp * curr_inv_vp
	var pc := PackedFloat32Array()
	pc.resize(20)
	pc[0] = float(sz.x)
	pc[1] = float(sz.y)
	pc[2] = blur_strength
	pc[3] = 0.0
	_pack_mat4(reproj_mat, pc, 4)

	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pipeline)
	_rd.compute_list_bind_uniform_set(cl, uset, 0)
	var pc_bytes := pc.to_byte_array()
	_rd.compute_list_set_push_constant(cl, pc_bytes, pc_bytes.size())
	_rd.compute_list_dispatch(cl, int(ceil(float(sz.x) / 8.0)), int(ceil(float(sz.y) / 8.0)), 1)
	_rd.compute_list_end()

	_prev_vp = curr_vp
