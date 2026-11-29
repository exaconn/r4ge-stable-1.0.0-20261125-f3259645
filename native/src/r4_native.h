// R4Native: what the GDScript asks the native module (its version: the module loaded and up to date).
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

namespace godot {

class R4Native : public RefCounted {
	GDCLASS(R4Native, RefCounted)

protected:
	static void _bind_methods();

public:
	static int version();
	// the EXE's tables (R4.load_tables): sin quadrant, atan, the AI's atan
	static void set_tables(const PackedInt32Array &sin_q, const PackedInt32Array &atan, const PackedInt32Array &atan_ai);
};

} // namespace godot
