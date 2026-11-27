shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 screen_color = texture(screen_texture, SCREEN_UV);
	
	float gray = dot(screen_color.rgb, vec3(0.299, 0.587, 0.114));
	vec3 muted_color = mix(screen_color.rgb, vec3(gray) * vec3(0.85, 0.92, 1.05), intensity * 0.85);
	
	float dist = distance(UV, vec2(0.5)) * 1.4;
	float vignette = smoothstep(0.35, 1.1, dist);
	muted_color = mix(muted_color, muted_color * 0.35, vignette * intensity);
	
	COLOR = vec4(muted_color, 1.0);
}