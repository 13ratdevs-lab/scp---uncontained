shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float dazed : hint_range(0.0, 1.0) = 0.0;
uniform float blur : hint_range(0.0, 1.0) = 0.0;

vec2 _rotate(vec2 v, float a) {
    float s = sin(a);
    float c = cos(a);
    return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

vec2 rotate_uv(vec2 uv, float angle) {
    vec2 center = vec2(0.5);
    return _rotate(uv - center, angle) + center;
}

void fragment() {
    vec2 uv = SCREEN_UV;
    float blur_lod = blur * 1.6;
    
    float time_factor = TIME * 2.0;
    float spin_angle_1 = sin(time_factor) * 0.12 * dazed;
    float spin_angle_2 = cos(time_factor * 1.5) * -0.08 * dazed;
    
    vec4 base_screen = textureLod(SCREEN_TEXTURE, rotate_uv(uv, spin_angle_1 * 0.3), blur_lod);
    
    vec4 layer_clockwise = textureLod(SCREEN_TEXTURE, rotate_uv(uv, spin_angle_1), blur_lod);
    
    vec4 layer_counter = textureLod(SCREEN_TEXTURE, rotate_uv(uv, spin_angle_2), blur_lod);
    
    vec4 composite = base_screen;
    composite = mix(composite, layer_clockwise, 0.35 * dazed);
    composite = mix(composite, layer_counter, 0.35 * dazed);
    
    COLOR = composite;
}