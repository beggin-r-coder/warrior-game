shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float flash = 0.0;
uniform float dissolve = 0.0;
uniform float sands = 0.0;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	// a negative mip bias keeps stitches and strands crisp at the distance of the game camera
	vec3 a = texture(albedo_tex, UV, -0.7).rgb;
	vec3 o = texture(orm_tex, UV, -0.5).rgb;
	ALBEDO = a * 1.25; ROUGHNESS = clamp(o.g * 1.1, 0.2, 1.0); SPECULAR = 0.5 * o.r; METALLIC = o.b * 0.75;
	NORMAL_MAP = texture(normal_tex, UV, -0.5).rgb; NORMAL_MAP_DEPTH = 1.0;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	vec3 e = vec3(1.0, 0.62, 0.34) * f * 0.10;
	e += vec3(1.0, 0.72, 0.5) * flash * (0.05 + f * 0.55);
	e += vec3(0.25, 0.75, 1.0) * f * sands * 1.4;
	if (dissolve > 0.001) {
		float n = texture(noise_tex, UV * 5.0).r * 0.75 + texture(noise_tex, wp.xy * 0.9 + wp.z).b * 0.25;
		float c = dissolve * 1.15 - 0.1;
		if (n < c) discard;
		float edge = 1.0 - smoothstep(0.0, 0.09, n - c);
		e += vec3(1.0, 0.52, 0.12) * edge * 5.0;
		ALBEDO = mix(ALBEDO, vec3(0.76, 0.58, 0.36), smoothstep(0.0, 0.4, dissolve));
	}
	EMISSION = e;
}
