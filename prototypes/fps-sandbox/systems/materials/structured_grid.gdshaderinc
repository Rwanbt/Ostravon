// Only enabled by the adapter for an explicitly authored, compatible grid.
uniform float stone_variation_strength : hint_range(0.0, 0.2) = 0.0;
uniform vec2 stone_grid = vec2(10.0, 10.0);
uniform vec2 stone_phase_cells = vec2(0.25, 0.5);

float stone_variation_with_gradient(vec2 uv, vec2 uv_dx, vec2 uv_dy) {
	// Use unwrapped cell IDs: neighbouring copies of the same tile get new
	// shades, but a stone straddling a tile boundary keeps its single shade.
	vec2 grid_uv = uv * stone_grid;
	vec2 dx = uv_dx * stone_grid;
	vec2 dy = uv_dy * stone_grid;
	float row = floor(grid_uv.y + stone_phase_cells.y);
	vec2 cell_uv = grid_uv + stone_phase_cells + vec2(0.5 * mod(row, 2.0), 0.0);
	vec2 edge = 0.5 - abs(fract(cell_uv) - 0.5);
	// The baked joint is slightly warped: fade inside its conservative margin.
	float face = smoothstep(0.08, 0.18, min(edge.x, edge.y));
	float footprint = max(length(dx), length(dy));
	float distant_fade = 1.0 - smoothstep(0.20, 0.65, footprint);
	float shade = 2.0 * variation_hash(vec3(floor(cell_uv), 53.0)) - 1.0;
	return 1.0 + stone_variation_strength * shade * face * distant_fade;
}
