// R4Car: a car's data for the game's renderers (tools/godot_export.py export_car_mesh / round_tyres / fit_hubs /
// conform_decal, tools/r4_car2obj.py textures ported): its texture page's pictures (one per CLUT), its mesh parts
// (car child 002 sections: body, shadow, wheels, hubs, simplified bodies) as r4mesh with normals, the tyres rounded
// on their rim image's circle, the rim faces as discs, the hubs cut to them; a street car's decal squares laid on
// its body; the texels each palette entry shows (the paint's menu swatch).
#pragma once
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

namespace godot {

class R4Car : public RefCounted {
	GDCLASS(R4Car, RefCounted)

protected:
	static void _bind_methods();

public:
	// the 256 x 256 picture of CLUT `clut` of a car page (32768 bytes: 256 rows of 64 u16), colour 0 transparent
	static Ref<Image> page_image(const PackedByteArray &page, int64_t clut);
	// the palette index of every texel (grey index x 17), RGBA8
	static Ref<Image> index_image(const PackedByteArray &page);
	// opts: {drop: [materials], keep: [materials] or absent, segments, wheels_only, original, lods}
	// -> {part: r4mesh bytes} (body, shadow, rear_wheels, rear_hubs, front_left, ..., or lod1 / lod2, or decal)
	static Dictionary mesh_parts(const PackedByteArray &d, const PackedByteArray &page, const Dictionary &opts);
	// conform_decal: the decal mesh laid on the body mesh (both r4mesh bytes)
	static PackedByteArray conform_decal(const PackedByteArray &decal, const PackedByteArray &body);
	// the texels of each (row 216 + r, index i) of the painted palette rows the textured polygons show: 20 x 16
	static Array paint_use(const PackedByteArray &d, const PackedByteArray &page);
};

} // namespace godot
