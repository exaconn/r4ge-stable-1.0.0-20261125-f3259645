// R4Archive / R4Vram: the game's data read by the game itself (a game exported without the original assets), as
// tools/r4_unpack.py and tools/r4_course2obj.py read it.
// R4Archive: R4.BIN's entries (u32 count, count u32 sector offsets, 2048-byte sectors) and their nested archives
// (u32 n, n u32 byte offsets, the first 4 + 4n, ascending; child i to offset i + 1 or the parent's end), unpacked
// recursively: a leaf's path is its entry and child numbers, "0001/000/002" (entries %04d, children %03d). In each
// leaf the TIM images (magic 0x10 at a 4-byte boundary, sane header) as r4_unpack.py finds them.
// R4Vram: a 1024 x 512 16-bit VRAM the TIMs are uploaded into (their CLUT and pixel blocks at their rectangles), and
// the 256 x 256 page a polygon samples for a (tpage, clut) (4-bit, 8-bit or 16-bit; colour 0 transparent).
#pragma once
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <map>
#include <string>
#include <vector>

namespace godot {

class R4Archive : public RefCounted {
	GDCLASS(R4Archive, RefCounted)

	struct Node {
		bool archive = false;
		int children = 0;
		std::vector<uint8_t> data;            // a leaf's bytes
	};
	std::map<std::string, Node> nodes;      // every node, archives included
	void walk(const uint8_t *d, size_t n, const std::string &path);

protected:
	static void _bind_methods();

public:
	int64_t load(const PackedByteArray &r4bin);          // R4.BIN's bytes; the entry count
	PackedStringArray leaves() const;
	bool has(const String &path) const;
	bool is_archive(const String &path) const;
	int64_t children(const String &path) const;
	PackedByteArray leaf(const String &path) const;
	// TIMs of a leaf: [{offset, bpp, vram: [x, y], words: [w, h], clut_entries, data (the TIM's bytes)}]
	Array tims(const String &path) const;
	// a TIM's pictures (one per palette, up to 16 for 4-bit / 8-bit; one for 16 / 24-bit), RGBA8 as r4_unpack.py
	static Array tim_images(const PackedByteArray &tim);
	static Array parse_children(const PackedByteArray &d);   // an archive's children, or [] when it is none
	// SPU ADPCM (a VAB's VAG, decode of tools/godot_sound.py): {pcm: 16-bit mono, loop_start, loop_end (-1: none)}
	static Dictionary spu_decode(const PackedByteArray &b);
};

class R4Vram : public RefCounted {
	GDCLASS(R4Vram, RefCounted)

	std::vector<uint16_t> v = std::vector<uint16_t>(1024 * 512, 0);

protected:
	static void _bind_methods();

public:
	void clear();
	void load_tim(const PackedByteArray &tim);          // its CLUT and pixel blocks, as load_vram
	int64_t word(int64_t x, int64_t y) const { return v[size_t((y & 511) * 1024 + (x & 1023))]; }
	Ref<Image> page_image(int64_t tpage, int64_t clut) const;
	// page_image with a 4-bit page's texels whose palette entry is `key` transparent (tools/godot_truck.py page:
	// 0xfc1f, the palettes' unused magenta slots)
	Ref<Image> page_image_keyed(int64_t tpage, int64_t clut, int64_t key) const;
	PackedByteArray rect(int64_t x, int64_t y, int64_t w, int64_t h) const;   // u16 words, row by row
};

} // namespace godot
