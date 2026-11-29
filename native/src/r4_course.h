// R4Course: a course's geometry for the game's renderers (tools/godot_course.py export_geometry ported, the same
// files): the polygons of course child 000 (16 record types, renderers 0x80061074..0x8006d8c8: points, UVs,
// Gouraud / lit colours, texture page, CLUT, texture window, command code, ordering-table bias), named by material
// (tpXXXX_clYYYY[_wWWWWW][_stN]); the sprites (types 12 / 19) apart (billboards.json; lamp halos: _glow); the road's
// barriers (_bar) and the hillsides crossing walls (_hid / _occ); the rest cut into chunks of 6 sections, each an
// r4mesh file (tools/r4mesh.py) with its surfaces' runs of sections.
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

#include "r4_archive.h"

namespace godot {

class R4Course : public RefCounted {
	GDCLASS(R4Course, RefCounted)

protected:
	static void _bind_methods();

public:
	// d: course child 000; segments: course.json's (x, z, h); vram: the course's (entry course - 1's TIMs).
	// {chunks: [{sections, runs, mesh}], billboards, mats: {material: page}, codes: {code: count}, barriers, hills, walls}
	static Dictionary geometry(const PackedByteArray &d, const Array &segments, const Ref<R4Vram> &vram);
	// r4mesh bytes of surfaces [[name, [[x, y, z], ...], [[u, v], ...], [[r, g, b], ...], [bias, ...] (, [normals])], ...]
	static PackedByteArray mesh(const Array &surfaces);
};

} // namespace godot
