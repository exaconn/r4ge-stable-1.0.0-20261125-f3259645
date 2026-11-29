#include "r4_archive.h"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cstdio>
#include <cstring>

using namespace godot;

static uint32_t rd32(const uint8_t *p) {
	return uint32_t(p[0]) | uint32_t(p[1]) << 8 | uint32_t(p[2]) << 16 | uint32_t(p[3]) << 24;
}
static uint16_t rd16(const uint8_t *p) {
	return uint16_t(p[0] | p[1] << 8);
}
static std::string key(const String &s) {
	return std::string(s.utf8().get_data());
}

void R4Archive::_bind_methods() {
	ClassDB::bind_method(D_METHOD("load", "r4bin"), &R4Archive::load);
	ClassDB::bind_method(D_METHOD("leaves"), &R4Archive::leaves);
	ClassDB::bind_method(D_METHOD("has", "path"), &R4Archive::has);
	ClassDB::bind_method(D_METHOD("is_archive", "path"), &R4Archive::is_archive);
	ClassDB::bind_method(D_METHOD("children", "path"), &R4Archive::children);
	ClassDB::bind_method(D_METHOD("leaf", "path"), &R4Archive::leaf);
	ClassDB::bind_method(D_METHOD("tims", "path"), &R4Archive::tims);
	ClassDB::bind_static_method("R4Archive", D_METHOD("tim_images", "tim"), &R4Archive::tim_images);
	ClassDB::bind_static_method("R4Archive", D_METHOD("parse_children", "data"), &R4Archive::parse_children);
	ClassDB::bind_static_method("R4Archive", D_METHOD("spu_decode", "data"), &R4Archive::spu_decode);
}

// parse_arc of r4_unpack.py: the children's [begin, end) or empty
static std::vector<std::pair<size_t, size_t>> parse_arc(const uint8_t *d, size_t n) {
	std::vector<std::pair<size_t, size_t>> out;
	if (n < 8) {
		return out;
	}
	uint32_t c = rd32(d);
	if (c < 1 || c > 4096 || 4 + 4 * size_t(c) > n) {
		return out;
	}
	std::vector<uint32_t> o(c);
	for (uint32_t i = 0; i < c; i++) {
		o[i] = rd32(d + 4 + 4 * i);
	}
	if (o[0] != 4 + 4 * c) {
		return out;
	}
	for (uint32_t i = 0; i + 1 < c; i++) {
		if (o[i] > o[i + 1]) {
			return out;
		}
	}
	if (o[c - 1] > n) {
		return out;
	}
	for (uint32_t i = 0; i < c; i++) {
		out.push_back({ o[i], i + 1 < c ? o[i + 1] : n });
	}
	return out;
}

void R4Archive::walk(const uint8_t *d, size_t n, const std::string &path) {
	auto kids = parse_arc(d, n);
	Node &nd = nodes[path];
	if (!kids.empty()) {
		nd.archive = true;
		nd.children = int(kids.size());
		for (size_t i = 0; i < kids.size(); i++) {
			char b[8];
			std::snprintf(b, sizeof b, "%03d", int(i));
			walk(d + kids[i].first, kids[i].second - kids[i].first, path + "/" + b);
		}
		return;
	}
	nd.data.assign(d, d + n);
}

int64_t R4Archive::load(const PackedByteArray &r4bin) {
	nodes.clear();
	const uint8_t *d = r4bin.ptr();
	size_t n = size_t(r4bin.size());
	if (n < 8) {
		return 0;
	}
	uint32_t c = rd32(d);
	if (4 + 4 * size_t(c) > n) {
		return 0;   // (not R4.BIN: its table would run past its end)
	}
	std::vector<size_t> off;
	for (uint32_t i = 0; i < c; i++) {
		off.push_back(size_t(rd32(d + 4 + 4 * i)) * 2048);
	}
	off.push_back(n / 2048 * 2048);
	for (uint32_t i = 0; i < c; i++) {
		char b[8];
		std::snprintf(b, sizeof b, "%04d", int(i));
		size_t a = std::min(off[i], n), e = std::min(std::max(off[i + 1], a), n);
		walk(d + a, e - a, b);
	}
	return c;
}

PackedStringArray R4Archive::leaves() const {
	PackedStringArray out;
	for (auto &kv : nodes) {
		if (!kv.second.archive) {
			out.push_back(String(kv.first.c_str()));
		}
	}
	return out;
}

bool R4Archive::has(const String &path) const {
	return nodes.count(key(path)) > 0;
}

bool R4Archive::is_archive(const String &path) const {
	auto it = nodes.find(key(path));
	return it != nodes.end() && it->second.archive;
}

int64_t R4Archive::children(const String &path) const {
	auto it = nodes.find(key(path));
	return it == nodes.end() ? 0 : it->second.children;
}

PackedByteArray R4Archive::leaf(const String &path) const {
	PackedByteArray out;
	auto it = nodes.find(key(path));
	if (it != nodes.end() && !it->second.archive) {
		out.resize(int64_t(it->second.data.size()));
		std::memcpy(out.ptrw(), it->second.data.data(), it->second.data.size());
	}
	return out;
}

// parse_tim of r4_unpack.py: the TIM's end, or 0 when there is none at o
static size_t parse_tim(const uint8_t *d, size_t n, size_t o, Dictionary *info) {
	if (o + 20 > n || rd32(d + o) != 0x10) {
		return 0;
	}
	uint32_t flag = rd32(d + o + 4);
	if ((flag & ~0xfu) || (flag & 7) > 3) {
		return 0;
	}
	size_t p = o + 8;
	int clut_n = 0;
	if (flag & 8) {
		uint32_t L = rd32(d + p);
		int cw = rd16(d + p + 8), ch = rd16(d + p + 10);
		if (L != uint32_t(12 + cw * ch * 2) || !cw || !ch || p + L > n) {
			return 0;
		}
		clut_n = cw * ch;
		p += L;
	}
	if (p + 12 > n) {
		return 0;
	}
	uint32_t L = rd32(d + p);
	int x = rd16(d + p + 4), y = rd16(d + p + 6), w = rd16(d + p + 8), h = rd16(d + p + 10);
	if (!w || !h || x + w > 1024 || y + h > 512 || p + 12 + size_t(w) * h * 2 > n) {
		return 0;
	}
	if (L != uint32_t(12 + w * h * 2) && o != 0) {
		return 0;
	}
	p += 12 + size_t(w) * h * 2;
	if (info) {
		static const int BPP[4] = { 4, 8, 16, 24 };
		(*info)["bpp"] = BPP[flag & 7];
		Array v, ws;
		v.push_back(x);
		v.push_back(y);
		ws.push_back(w);
		ws.push_back(h);
		(*info)["vram"] = v;
		(*info)["words"] = ws;
		(*info)["clut_entries"] = clut_n;
	}
	return p;
}

Array R4Archive::tims(const String &path) const {
	Array out;
	auto it = nodes.find(key(path));
	if (it == nodes.end() || it->second.archive) {
		return out;
	}
	const std::vector<uint8_t> &dv = it->second.data;
	const uint8_t *d = dv.data();
	size_t n = dv.size(), o = 0;
	static const uint8_t MAGIC[4] = { 0x10, 0, 0, 0 };
	while (o + 20 <= n) {
		const uint8_t *f = std::search(d + o, d + n, MAGIC, MAGIC + 4);
		if (f == d + n) {
			break;
		}
		size_t j = size_t(f - d);
		if (j % 4) {
			o = j + 1;
			continue;
		}
		Dictionary info;
		size_t end = parse_tim(d, n, j, &info);
		if (!end) {
			o = j + 4;
			continue;
		}
		info["offset"] = int64_t(j);
		PackedByteArray raw;
		raw.resize(int64_t(end - j));
		std::memcpy(raw.ptrw(), d + j, end - j);
		info["data"] = raw;
		out.push_back(info);
		o = end;
	}
	return out;
}

Array R4Archive::parse_children(const PackedByteArray &d) {
	Array out;
	for (auto &k : parse_arc(d.ptr(), size_t(d.size()))) {
		out.push_back(d.slice(int64_t(k.first), int64_t(k.second)));
	}
	return out;
}

Dictionary R4Archive::spu_decode(const PackedByteArray &bv) {
	static const int F[5][2] = { { 0, 0 }, { 60, 0 }, { 115, -52 }, { 98, -55 }, { 122, -60 } };
	const uint8_t *b = bv.ptr();
	int64_t n = bv.size();
	std::vector<int16_t> out;
	int s1 = 0, s2 = 0;
	int64_t loop_start = 0, loop_end = -1;
	for (int64_t o = 0; o + 15 < n; o += 16) {
		int shift = b[o] & 15, flt = std::min(b[o] >> 4, 4), flags = b[o + 1];
		if (flags & 4) {
			loop_start = int64_t(out.size());
		}
		for (int i = 0; i < 28; i++) {
			int nib = (b[o + 2 + i / 2] >> (4 * (i & 1))) & 15;
			int v = (nib << 12) - ((nib & 8) ? 0x10000 : 0);
			v = (v >> shift) + ((s1 * F[flt][0] + s2 * F[flt][1] + 32) >> 6);
			v = std::clamp(v, -32768, 32767);
			out.push_back(int16_t(v));
			s2 = s1;
			s1 = v;
		}
		if ((flags & 1) && o > 0) {
			if (flags & 2) {
				loop_end = int64_t(out.size());
			}
			break;
		}
	}
	PackedByteArray pcm;
	pcm.resize(int64_t(out.size() * 2));
	std::memcpy(pcm.ptrw(), out.data(), out.size() * 2);
	Dictionary d;
	d["pcm"] = pcm;
	d["loop_start"] = loop_start;
	d["loop_end"] = loop_end;
	return d;
}

static void c15(uint16_t v, bool black_transparent, uint8_t *o) {
	int r = (v & 31) << 3, g = (v >> 5 & 31) << 3, b = (v >> 10 & 31) << 3;
	o[0] = uint8_t(r | r >> 5);
	o[1] = uint8_t(g | g >> 5);
	o[2] = uint8_t(b | b >> 5);
	o[3] = (v == 0 && black_transparent) ? 0 : 255;
}

static Ref<Image> rgba_image(int w, int h, const std::vector<uint8_t> &px) {
	PackedByteArray b;
	b.resize(int64_t(px.size()));
	std::memcpy(b.ptrw(), px.data(), px.size());
	return Image::create_from_data(w, h, false, Image::FORMAT_RGBA8, b);
}

Array R4Archive::tim_images(const PackedByteArray &tim) {
	Array out;
	const uint8_t *d = tim.ptr();
	size_t n = size_t(tim.size());
	if (n < 20 || !parse_tim(d, n, 0, nullptr)) {
		return out;
	}
	uint32_t flag = rd32(d + 4);
	int bpp = flag & 7;
	size_t p = 8;
	std::vector<uint16_t> clut;
	if (flag & 8) {
		uint32_t L = rd32(d + p);
		int cnt = rd16(d + p + 8) * rd16(d + p + 10);
		for (int i = 0; i < cnt; i++) {
			clut.push_back(rd16(d + p + 12 + 2 * i));
		}
		p += L;
	}
	int w = rd16(d + p + 8), h = rd16(d + p + 10);
	const uint8_t *pix = d + p + 12;
	if (bpp == 0 && !clut.empty()) {
		int W = w * 4;
		for (int pal = 0; pal < std::max(1, int(clut.size()) / 16) && pal < 16; pal++) {
			std::vector<uint8_t> px(size_t(W) * h * 4);
			for (int i = 0; i < W * h; i++) {
				int b = pix[i / 2], idx = (i & 1) ? b >> 4 : b & 15;
				size_t ci = size_t(pal) * 16 + idx;
				c15(ci < clut.size() ? clut[ci] : 0, true, &px[size_t(i) * 4]);
			}
			out.push_back(rgba_image(W, h, px));
		}
	} else if (bpp == 1 && !clut.empty()) {
		int W = w * 2;
		for (int pal = 0; pal < std::max(1, int(clut.size()) / 256) && pal < 16; pal++) {
			std::vector<uint8_t> px(size_t(W) * h * 4);
			for (int i = 0; i < W * h; i++) {
				size_t ci = size_t(pal) * 256 + pix[i];
				uint8_t *o = &px[size_t(i) * 4];
				if (ci < clut.size()) {
					c15(clut[ci], true, o);
				} else {
					o[0] = o[1] = o[2] = 0;
					o[3] = 255;
				}
			}
			out.push_back(rgba_image(W, h, px));
		}
	} else if (bpp == 2) {
		std::vector<uint8_t> px(size_t(w) * h * 4);
		for (int i = 0; i < w * h; i++) {
			c15(rd16(pix + 2 * i), false, &px[size_t(i) * 4]);
		}
		out.push_back(rgba_image(w, h, px));
	} else if (bpp == 3) {
		int W = w * 2 / 3;
		std::vector<uint8_t> px(size_t(W) * h * 4);
		for (int i = 0; i < W * h; i++) {
			px[size_t(i) * 4] = pix[i * 3];
			px[size_t(i) * 4 + 1] = pix[i * 3 + 1];
			px[size_t(i) * 4 + 2] = pix[i * 3 + 2];
			px[size_t(i) * 4 + 3] = 255;
		}
		out.push_back(rgba_image(W, h, px));
	}
	return out;
}

void R4Vram::_bind_methods() {
	ClassDB::bind_method(D_METHOD("clear"), &R4Vram::clear);
	ClassDB::bind_method(D_METHOD("load_tim", "tim"), &R4Vram::load_tim);
	ClassDB::bind_method(D_METHOD("word", "x", "y"), &R4Vram::word);
	ClassDB::bind_method(D_METHOD("page_image", "tpage", "clut"), &R4Vram::page_image);
	ClassDB::bind_method(D_METHOD("page_image_keyed", "tpage", "clut", "key"), &R4Vram::page_image_keyed);
	ClassDB::bind_method(D_METHOD("rect", "x", "y", "w", "h"), &R4Vram::rect);
}

void R4Vram::clear() {
	std::fill(v.begin(), v.end(), 0);
}

void R4Vram::load_tim(const PackedByteArray &tim) {
	const uint8_t *d = tim.ptr();
	size_t n = size_t(tim.size());
	if (n < 20) {
		return;
	}
	uint32_t flag = rd32(d + 4);
	size_t p = 8;
	int blocks = (flag & 8) ? 2 : 1;
	for (int b = 0; b < blocks && p + 12 <= n; b++) {
		uint32_t L = rd32(d + p);
		int x = rd16(d + p + 4), y = rd16(d + p + 6), w = rd16(d + p + 8), h = rd16(d + p + 10);
		if (x + w <= 1024 && y + h <= 512 && p + 12 + size_t(w) * h * 2 <= n) {
			for (int r = 0; r < h; r++) {
				for (int c = 0; c < w; c++) {
					v[size_t(y + r) * 1024 + x + c] = rd16(d + p + 12 + (size_t(r) * w + c) * 2);
				}
			}
		}
		p += L;
	}
}

// to_rgba of r4_course2obj.py: the 5-bit components x 8 (no low bits, unlike c15)
static void c15_page(uint16_t v, bool black_transparent, uint8_t *o) {
	o[0] = uint8_t((v & 31) << 3);
	o[1] = uint8_t((v >> 5 & 31) << 3);
	o[2] = uint8_t((v >> 10 & 31) << 3);
	o[3] = (v == 0 && black_transparent) ? 0 : 255;
}

// page_image of r4_course2obj.py
Ref<Image> R4Vram::page_image(int64_t tpage, int64_t clut) const {
	int px = int(tpage & 15) * 64, py = int(tpage >> 4 & 1) * 256, depth = int(tpage >> 7 & 3);
	int cx = int(clut & 63) * 16, cy = int(clut >> 6 & 511);   // (the CLUT word's 9 bits of y: VRAM's 512 lines)
	std::vector<uint8_t> out(256 * 256 * 4, 0);
	auto at = [&](int x, int y) -> uint16_t { return v[size_t(y) * 1024 + x]; };
	if (depth == 0) {
		int rows = std::min(256, 512 - py);
		for (int y = 0; y < rows; y++) {
			for (int x = 0; x < 256 && px + x / 4 < 1024; x++) {
				int idx = at(px + x / 4, py + y) >> ((x & 3) * 4) & 15;
				c15_page(at(cx + idx, cy), true, &out[(size_t(y) * 256 + x) * 4]);
			}
		}
	} else if (depth == 1) {
		int rows = std::min(256, 512 - py);
		for (int y = 0; y < rows; y++) {
			for (int x = 0; x < 256 && px + x / 2 < 1024; x++) {
				int idx = at(px + x / 2, py + y) >> ((x & 1) * 8) & 255;
				idx = std::min(idx, 1023 - cx);
				c15_page(at(cx + idx, cy), true, &out[(size_t(y) * 256 + x) * 4]);
			}
		}
	} else {
		int rows = std::min(256, 512 - py);
		for (int y = 0; y < rows; y++) {
			for (int x = 0; x < 256 && px + x < 1024; x++) {
				c15_page(at(px + x, py + y), false, &out[(size_t(y) * 256 + x) * 4]);
			}
		}
	}
	return rgba_image(256, 256, out);
}

Ref<Image> R4Vram::page_image_keyed(int64_t tpage, int64_t clut, int64_t key) const {
	Ref<Image> img = page_image(tpage, clut);
	if ((tpage >> 7 & 3) != 0) {
		return img;
	}
	int px = int(tpage & 15) * 64, py = int(tpage >> 4 & 1) * 256;
	int cx = int(clut & 63) * 16, cy = int(clut >> 6);
	PackedByteArray d = img->get_data();
	uint8_t *o = d.ptrw();
	int rows = std::min(256, 512 - py);
	for (int y = 0; y < rows; y++) {
		for (int x = 0; x < 256 && px + x / 4 < 1024; x++) {
			int idx = word(px + x / 4, py + y) >> ((x & 3) * 4) & 15;
			if (word(cx + idx, cy) == key) {
				o[(size_t(y) * 256 + x) * 4 + 3] = 0;
			}
		}
	}
	return Image::create_from_data(256, 256, false, Image::FORMAT_RGBA8, d);
}

PackedByteArray R4Vram::rect(int64_t x, int64_t y, int64_t w, int64_t h) const {
	PackedByteArray out;
	out.resize(w * h * 2);
	uint8_t *o = out.ptrw();
	for (int64_t r = 0; r < h; r++) {
		for (int64_t c = 0; c < w; c++) {
			uint16_t val = word(x + c, y + r);
			o[(r * w + c) * 2] = uint8_t(val);
			o[(r * w + c) * 2 + 1] = uint8_t(val >> 8);
		}
	}
	return out;
}
