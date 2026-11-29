// R4Path: the course path of a CoursePath (scripts/course_path.gd) for the native physics: the same arrays, the same
// segment search. Built once per course (CoursePath.load_course), shared by the cars.
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <unordered_map>
#include <vector>

#include "r4_math.h"

namespace godot {

class R4Path : public RefCounted {
	GDCLASS(R4Path, RefCounted)

protected:
	static void _bind_methods();

public:
	typedef r4::I I;
	I n = 0;
	I lap_length = 0;
	I start_segment = 0;
	std::vector<int32_t> x, z;
	std::vector<int32_t> h[30];
	std::vector<std::pair<I, I>> grid;
	std::unordered_map<I, I> jumps_forward, jumps_reverse;

	void build(int64_t p_n, int64_t p_lap, const PackedInt32Array &p_x, const PackedInt32Array &p_z, const Array &p_h,
			int64_t p_start, const Array &p_grid, const Dictionary &p_jf, const Dictionary &p_jr);

	I f(I i, I off) const { return h[off >> 1][i]; }
	I heading(I i) const { return h[9][i]; }
	I length(I i) const { return h[14][i]; }
	I idx(I i) const { return ((i % n) + n) % n; }
	bool inside(I i, I px, I pz) const;
	I find_segment(I px, I pz, I start) const;
	r4::V3 lerp_pos(I i, I t) const;
	I lerp_heading(I i, I t) const;
	I smooth_heading(I i, I t) const;
};

} // namespace godot
