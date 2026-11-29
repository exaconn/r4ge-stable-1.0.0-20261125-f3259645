// R4Seq: a PS1 SEQ song rendered with its VAB as the SPU would play it (tools/seq_render.py ported, the same numbers:
// float32 samples and envelopes, float64 positions and pans, as numpy computes them): the game's menu music and the
// Grand Prix's last talk (R4.BIN 0730, SEQ 002 / VAB 004+006, SEQ 003 / VAB 005+007).
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

namespace godot {

class R4Seq : public RefCounted {
	GDCLASS(R4Seq, RefCounted)

protected:
	static void _bind_methods();

public:
	// {pcm: 16-bit stereo 44.1 kHz, loop: the loop start in seconds (rounded to 4 decimals), notes}
	static Dictionary render(const PackedByteArray &seq, const PackedByteArray &vh, const PackedByteArray &vb);
};

} // namespace godot
