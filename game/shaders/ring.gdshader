shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0,0.7,0.3,1.0);
uniform float t = 0.0;
uniform sampler2D noise_tex : repeat_enable;
void fragment(){
	vec2 p = UV*2.0-1.0; float r = length(p); float w = 0.22*(1.0-t)+0.03;
	float n = texture(noise_tex, vec2(atan(p.y,p.x)/6.2832*3.0, r*0.6)).g;
	float b = smoothstep(w,0.0,abs(r - (0.15+0.8*t))) * (0.4+n);
	ALBEDO = tint.rgb*1.7; ALPHA = b*(1.0-t)*(1.0-smoothstep(0.92,1.0,r));
}
