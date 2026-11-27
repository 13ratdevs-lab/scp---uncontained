shader_type canvas_item;

uniform vec4 cloud_color : source_color = vec4(0.65, 0.85, 0.75, 0.75);

void fragment() {
	float dist = distance(UV, vec2(0.5)) * 2.0;
	
	float alpha = smoothstep(1.0, 0.2, dist);
	
	COLOR = vec4(cloud_color.rgb, cloud_color.a * alpha);
}