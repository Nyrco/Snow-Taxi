shader_type spatial;
// Flocon : rond quand il tombe droit, étiré dans le sens du vent pendant les rafales.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.92, 0.94, 1.0, 1.0);
uniform vec3 fall_dir = vec3(0.0, -1.0, 0.0);   // direction de chute commune (vent)
uniform float stretch = 1.0;

varying float cam_dist;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(fall_dir);
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - pos;
	cam_dist = length(to_cam);
	vec3 side = cross(axis, to_cam / max(cam_dist, 0.001));
	side = length(side) < 0.001 ? vec3(1.0, 0.0, 0.0) : normalize(side);
	vec3 world = pos + side * VERTEX.x * s + axis * VERTEX.y * s * stretch;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float a = 1.0 - smoothstep(0.2, 0.5, length(UV - vec2(0.5)));
	// les flocons collés à la caméra s'estompent au lieu de faire de grosses taches
	a *= smoothstep(0.8, 2.5, cam_dist);
	ALBEDO = color.rgb;
	ALPHA = a * color.a;
}
