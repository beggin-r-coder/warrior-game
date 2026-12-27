shader_type spatial;
render_mode cull_disabled;
void vertex(){ float k = 1.0 - UV.y; k = 1.0 - k; VERTEX.z += sin(TIME*1.7 + UV.y*5.0 + UV.x*2.0)*0.09*k + 0.05*k; VERTEX.x += sin(TIME*1.1+UV.y*3.0)*0.03*k; }
void fragment(){
	vec2 p = UV; float tail = 1.0 - 0.13*(1.0-abs(p.x-0.5)*2.0);
	if (p.y > tail) discard;
	vec3 c = vec3(0.36,0.035,0.04);
	float bd = step(min(min(p.x,1.0-p.x), min(p.y,(tail-p.y)*1.5)),0.07); c = mix(c, vec3(0.72,0.48,0.16), bd*step(0.035,min(p.x,1.0-p.x)));
	vec2 q = (p-vec2(0.5,0.42))*vec2(0.95,2.5); float a = atan(q.y,q.x); float s = length(q)*(1.0+0.22*cos(a*8.0));
	c = mix(c, vec3(0.75,0.5,0.18), smoothstep(0.02,0.0,abs(s-0.26)-0.02)+smoothstep(0.1,0.09,s));
	ALBEDO = c * (0.75+0.25*sin(p.x*22.0+p.y*4.0)*0.4+0.2); ROUGHNESS = 0.9; BACKLIGHT = vec3(0.25,0.03,0.02);
}
