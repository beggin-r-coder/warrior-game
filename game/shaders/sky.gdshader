shader_type sky;
float h(vec2 p){ return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float n(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
void sky(){
	float y = max(EYEDIR.y,0.0); vec3 sun = LIGHT0_DIRECTION; float d = max(dot(EYEDIR,sun),0.0);
	vec3 c = mix(vec3(0.78,0.4,0.25), vec3(0.42,0.27,0.42), smoothstep(0.0,0.33,y)); c = mix(c, vec3(0.09,0.11,0.27), smoothstep(0.25,0.95,y));
	c += vec3(1.0,0.5,0.2)*(pow(d,6.0)*0.35 + pow(d,40.0)*0.5) + vec3(1.0,0.85,0.6)*smoothstep(0.9988,0.9993,d)*6.0;
	vec2 p = EYEDIR.xz/(y+0.18); float k = n(p*vec2(1.2,3.0))*0.5+n(p*vec2(2.6,7.0))*0.3+n(p*vec2(6.0,15.0))*0.2;
	c = mix(c, vec3(1.0,0.56,0.38)*(0.7+pow(d,3.0)*0.6), smoothstep(0.52,0.8,k)*smoothstep(0.02,0.2,y)*0.55);
	COLOR = c;
}
