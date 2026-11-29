#include "r4_path.h"
#include <godot_cpp/core/class_db.hpp>

using namespace godot;
using namespace r4;

void R4Path::_bind_methods() {
	ClassDB::bind_method(D_METHOD("build", "n", "lap_length", "x", "z", "h", "start_segment", "grid", "jumps_forward",
								 "jumps_reverse"),
			&R4Path::build);
}

void R4Path::build(int64_t p_n, int64_t p_lap, const PackedInt32Array &p_x, const PackedInt32Array &p_z,
		const Array &p_h, int64_t p_start, const Array &p_grid, const Dictionary &p_jf, const Dictionary &p_jr) {
	n = p_n;
	lap_length = p_lap;
	start_segment = p_start;
	x.assign(p_x.ptr(), p_x.ptr() + p_x.size());
	z.assign(p_z.ptr(), p_z.ptr() + p_z.size());
	for (int k = 0; k < 30; k++) {
		PackedInt32Array a = p_h[k];
		h[k].assign(a.ptr(), a.ptr() + a.size());
	}
	grid.clear();
	for (int64_t i = 0; i < p_grid.size(); i++) {
		Dictionary s = p_grid[i];
		grid.push_back({ (int64_t)s["x"], (int64_t)s["z"] });
	}
	jumps_forward.clear();
	jumps_reverse.clear();
	Array k = p_jf.keys();
	for (int64_t i = 0; i < k.size(); i++) {
		jumps_forward[(int64_t)k[i]] = (int64_t)p_jf[k[i]];
	}
	k = p_jr.keys();
	for (int64_t i = 0; i < k.size(); i++) {
		jumps_reverse[(int64_t)k[i]] = (int64_t)p_jr[k[i]];
	}
}

bool R4Path::inside(I i, I px, I pz) const {
	I nx = (i + 1) % n;
	I sx = ((x[i] + 0x8000) & 0xffff) - 0x8000;
	I sz = ((z[i] + 0x8000) & 0xffff) - 0x8000;
	I ptx = ((px - sx + 0x8000) & 0xffff) - 0x8000;
	I ptz = ((pz - sz + 0x8000) & 0xffff) - 0x8000;
	I dx = ((((x[nx] + 0x8000) & 0xffff) - 0x8000 - sx + 0x8000) & 0xffff) - 0x8000;
	I dz = ((((z[nx] + 0x8000) & 0xffff) - 0x8000 - sz + 0x8000) & 0xffff) - 0x8000;
	const std::vector<int32_t> &h0 = h[0], &h1 = h[1], &h2 = h[2], &h3 = h[3];
	I ax = h0[i], ay = h1[i], bx = h2[i], by = h3[i];
	if (ax * by + bx * ptz + ptx * ay - ax * ptz - bx * ay - ptx * by < 0) {
		return false;
	}
	ax = ((dx + h2[nx] + 0x8000) & 0xffff) - 0x8000;
	ay = ((dz + h3[nx] + 0x8000) & 0xffff) - 0x8000;
	bx = ((dx + h0[nx] + 0x8000) & 0xffff) - 0x8000;
	by = ((dz + h1[nx] + 0x8000) & 0xffff) - 0x8000;
	return ax * by + bx * ptz + ptx * ay - ax * ptz - bx * ay - ptx * by >= 0;
}

I R4Path::find_segment(I px, I pz, I start) const {
	I s = start;
	I k = 0;
	while (k <= n + 1) {
		if (inside(s, px, pz)) {
			return s;
		}
		k += 1;
		I step = (k & 1) ? k : -k;
		s = idx(s + step);
	}
	return start;
}

V3 R4Path::lerp_pos(I i, I t) const {
	I nx = (i + 1) % n;
	I a = 0x400 - t;
	return V3(tsr(a * x[i] + t * x[nx], 10), tsr(a * h[8][i] + t * h[8][nx], 10), tsr(a * z[i] + t * z[nx], 10));
}

I R4Path::lerp_heading(I i, I t) const {
	return anglerp(h[9][i], h[9][(i + 1) % n], t);
}

I R4Path::smooth_heading(I i, I t) const {
	I h0 = lerp_heading(i, t);
	I im2 = i - 2;
	if (im2 < 0) {
		im2 = n - 2 + i;
	}
	I a = anglerp(h0, lerp_heading(im2, t), 0x200);
	I b = anglerp(h0, lerp_heading((i + 2) % n, t), 0x200);
	return anglerp(a, b, 0x200);
}
