#include "r4_native.h"
#include <godot_cpp/core/class_db.hpp>
#include "r4_math.h"

namespace r4 {
std::vector<int32_t> sin_q;
std::vector<int32_t> atan_t;
std::vector<int32_t> atan_ai_t;
}

using namespace godot;

void R4Native::_bind_methods() {
	ClassDB::bind_static_method("R4Native", D_METHOD("version"), &R4Native::version);
	ClassDB::bind_static_method("R4Native", D_METHOD("set_tables", "sin_q", "atan", "atan_ai"), &R4Native::set_tables);
}

int R4Native::version() {
	return 2;
}

void R4Native::set_tables(const PackedInt32Array &sin_q, const PackedInt32Array &atan, const PackedInt32Array &atan_ai) {
	r4::sin_q.assign(sin_q.ptr(), sin_q.ptr() + sin_q.size());
	r4::atan_t.assign(atan.ptr(), atan.ptr() + atan.size());
	r4::atan_ai_t.assign(atan_ai.ptr(), atan_ai.ptr() + atan_ai.size());
}
