shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 blood_color : source_color = vec4(0.65, 0.02, 0.03, 1);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 1.5;
	float vignette = smoothstep(0.35, 1.15, dist);
	COLOR = vec4(blood_color.rgb, vignette * intensity);
	}