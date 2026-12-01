shader_type canvas_item;
// Generator fuel gauge, matched to the HUD palette (aged bone / ash / rust, no saturated color).
// Full tank reads as dim bone; as the diesel runs out it cools to ash and then rust, and
// flickers faintly when nearly empty. The ProgressBar's own fill supplies the shape/alpha.

uniform float value : hint_range(0.0, 1.0) = 1.0;

const vec3 BONE = vec3(0.62, 0.59, 0.51);
const vec3 ASH = vec3(0.36, 0.34, 0.30);
const vec3 RUST = vec3(0.45, 0.20, 0.13);

float hash(float n) {
	return fract(sin(n * 91.345) * 43758.5453);
}

void fragment() {
	vec3 col = mix(ASH, BONE, smoothstep(0.35, 1.0, value));
	col = mix(RUST, col, smoothstep(0.0, 0.3, value));

	// subtle grime: darker toward the far edge of the bar, plus a faint horizontal-band wear
	col *= 1.0 - 0.18 * UV.x;
	col *= 0.94 + 0.06 * sin(UV.y * 40.0);

	// low-fuel stutter
	float low = 1.0 - smoothstep(0.0, 0.15, value);
	float flick = step(0.82, hash(floor(TIME * 9.0)));
	col *= 1.0 - low * flick * 0.45;

	// the shader also runs over the empty trough: keep that part dark and quiet
	vec3 trough = vec3(0.035, 0.032, 0.028);
	// the fill is drawn fully opaque, the trough translucent
	float in_fill = step(0.9, COLOR.a);
	COLOR = vec4(mix(trough, col, in_fill), COLOR.a);
}
