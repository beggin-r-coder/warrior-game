shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
void fragment(){
	float a = pow(1.0 - UV.x, 1.6) * smoothstep(0.0, 0.9, UV.y);
	ALBEDO = mix(tint.rgb, vec3(1.0), pow(UV.y, 6.0) * (1.0 - UV.x) * 0.8) * 1.6;
	ALPHA = a * 0.3;
}
