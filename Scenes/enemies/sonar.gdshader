shader_type canvas_item;

uniform vec4 ring_color : source_color = vec4(1.0, 0.85, 0.1, 1.0);
uniform float pulse_duration = 0.8;  // How fast a single ring expands outward (in seconds)
uniform float pause_duration = .75;  // How long it waits before the next ring fires (in seconds)

void fragment() {
	float dist = distance(UV, vec2(0.5)) * 2.0;
	
	float total_cycle = pulse_duration + pause_duration;
	float cycle_time = mod(TIME, total_cycle);
	
	// Hide the ring during the pause gap
	if (cycle_time > pulse_duration) {
		COLOR = vec4(0.0);
	} else {
		float wave = cycle_time / pulse_duration;
		float ring = smoothstep(wave - 0.08, wave, dist) - smoothstep(wave, wave + 0.04, dist);
		float fade = 1.0 - wave;
		COLOR = vec4(ring_color.rgb, ring_color.a * ring * fade);
	}
}