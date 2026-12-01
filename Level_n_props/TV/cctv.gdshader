shader_type canvas_item;
// Worn CCTV monitor look for the security camera feeds: nearly monochrome, crushed and lifted
// blacks, scanlines, grain, vignette, a slow rolling band and the odd torn line.

uniform float scanline : hint_range(0.0, 1.0) = 0.28;
uniform float grain : hint_range(0.0, 1.0) = 0.10;
uniform vec3 tint = vec3(0.80, 0.86, 0.78);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float t = floor(TIME * 25.0);

	// slow band rolling up the picture, wobbling the image a little as it passes
	float roll = fract(TIME * 0.11);
	float band = exp(-pow((uv.y - roll) * 14.0, 2.0));
	uv.x += band * 0.006 * sin(uv.y * 80.0 + TIME * 30.0);

	// rare torn line
	float row = floor(uv.y * 90.0);
	float tear = step(0.9965, hash(vec2(row, t)));
	uv.x += tear * 0.04 * (hash(vec2(t, row)) - 0.5);

	vec3 col;
	col.r = texture(TEXTURE, uv + vec2(0.0015, 0.0)).r;
	col.g = texture(TEXTURE, uv).g;
	col.b = texture(TEXTURE, uv - vec2(0.0015, 0.0)).b;

	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, 0.10) * tint;
	col = (col - 0.5) * 1.12 + 0.52;
	col += band * 0.05;

	col *= 1.0 - scanline * step(1.5, mod(FRAGCOORD.y, 3.0)) * 0.5;
	col += (hash(FRAGCOORD.xy + t) - 0.5) * grain;

	float vig = smoothstep(0.95, 0.30, distance(uv, vec2(0.5)) * 1.25);
	col *= mix(0.45, 1.0, vig);
	col *= 0.97 + 0.03 * sin(TIME * 50.0);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
