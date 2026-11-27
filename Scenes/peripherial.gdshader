shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec2 player_screen_pos = vec2(0.5, 0.5);
uniform float radius_px = 260.0;
uniform float edge_softness = 60.0;
uniform float outside_dim : hint_range(0.0, 1.0) = 0.45;
uniform float outside_desaturate : hint_range(0.0, 1.0) = 0.85;
uniform float inside_desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float blur_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Uses textureLod so blur_amount > 0 smoothly blurs the screen
	vec4 screen_color = textureLod(screen_texture, SCREEN_UV, blur_amount * 1.6);
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	
	float dist_px = distance(SCREEN_UV * screen_size, player_screen_pos * screen_size);
	float outside_mask = smoothstep(radius_px - edge_softness, radius_px + edge_softness, dist_px);
	
	float gray = dot(screen_color.rgb, vec3(0.299, 0.587, 0.114));
	vec3 inside_color = mix(screen_color.rgb, vec3(gray) * vec3(0.85, 0.92, 1.05), inside_desaturate);
	vec3 outside_color = mix(screen_color.rgb, vec3(gray), outside_desaturate) * (1.0 - outside_dim);
	
	COLOR = vec4(mix(inside_color, outside_color, outside_mask), 1.0);
}