#include "r4_disc.h"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cstring>
#include <vector>

using namespace godot;

void R4Disc::_bind_methods() {
	ClassDB::bind_method(D_METHOD("open", "path"), &R4Disc::open);
	ClassDB::bind_method(D_METHOD("is_open"), &R4Disc::is_open);
	ClassDB::bind_method(D_METHOD("read_file", "name"), &R4Disc::read_file);
	ClassDB::bind_method(D_METHOD("file_size", "name"), &R4Disc::file_size);
	ClassDB::bind_method(D_METHOD("xa_music", "channel", "first", "count"), &R4Disc::xa_music);
	ClassDB::bind_method(D_METHOD("xa_rate"), &R4Disc::xa_rate);
	ClassDB::bind_method(D_METHOD("xa_extract", "channel", "tracks"), &R4Disc::xa_extract);
	ClassDB::bind_static_method("R4Disc", D_METHOD("xa_decode", "blob"), &R4Disc::xa_decode);
}

bool R4Disc::read_sector(int64_t lba, uint8_t *out) {
	f->seek(uint64_t(lba * SECTOR));
	return f->get_buffer(out, SECTOR) == uint64_t(SECTOR);
}

static uint32_t le32(const uint8_t *p) {
	return uint32_t(p[0]) | uint32_t(p[1]) << 8 | uint32_t(p[2]) << 16 | uint32_t(p[3]) << 24;
}

int64_t R4Disc::open(const String &path) {
	f = FileAccess::open(path, FileAccess::READ);
	files.clear();
	if (f.is_null()) {
		return ERR_FILE_CANT_OPEN;
	}
	uint8_t s[SECTOR];
	// the primary volume descriptor (sector 16, Form 1 data at +24), its root directory record at +156
	if (!read_sector(16, s) || std::memcmp(s + 24 + 1, "CD001", 5) != 0) {
		f.unref();
		return ERR_FILE_UNRECOGNIZED;
	}
	const uint8_t *root = s + 24 + 156;
	int64_t lba = le32(root + 2), size = le32(root + 10);
	for (int64_t k = 0; k * 2048 < size; k++) {
		if (!read_sector(lba + k, s)) {
			break;
		}
		const uint8_t *d = s + 24;
		for (int i = 0; i < 2048;) {
			int l = d[i];
			// (a record past the sector, or its name past the record: not an ISO 9660 directory, stopped there)
			if (l == 0 || l < 34 || i + l > 2048 || 33 + d[i + 32] > l) {
				break;
			}
			std::string name(reinterpret_cast<const char *>(d + i + 33), d[i + 32]);
			size_t semi = name.find(';');
			if (semi != std::string::npos) {
				name = name.substr(0, semi);
			}
			files[name] = { int64_t(le32(d + i + 2)), int64_t(le32(d + i + 10)) };
			i += l;
		}
	}
	if (!files.count("SYSTEM.CNF") || !files.count("R4.STR") || !files.count("R4.BIN")) {
		f.unref();
		files.clear();
		return ERR_FILE_UNRECOGNIZED;
	}
	return OK;
}

int64_t R4Disc::file_size(const String &name) {
	auto it = files.find(std::string(name.utf8().get_data()));
	return it == files.end() ? -1 : it->second.second;
}

PackedByteArray R4Disc::read_file(const String &name) {
	PackedByteArray out;
	auto it = files.find(std::string(name.utf8().get_data()));
	if (f.is_null() || it == files.end()) {
		return out;
	}
	int64_t lba = it->second.first, size = it->second.second;
	out.resize(size);
	uint8_t s[SECTOR];
	for (int64_t o = 0, k = 0; o < size; o += 2048, k++) {
		if (!read_sector(lba + k, s)) {
			out.resize(o);
			break;
		}
		std::memcpy(out.ptrw() + o, s + 24, size_t(std::min<int64_t>(2048, size - o)));
	}
	return out;
}

// ffmpeg's adpcm_xa (libavcodec/adpcm.c xa_decode): 4-bit stereo, 18 sound groups of 128 bytes a sector, each four
// pairs of 28 samples (left: the low nibbles, parameter byte 4 + 2i; right: the high ones, 5 + 2i)
static const int XA_TABLE[5][2] = { { 0, 0 }, { 60, 0 }, { 115, -52 }, { 98, -55 }, { 122, -60 } };

namespace {
struct XaChannel {
	int s1 = 0, s2 = 0;
	int16_t next(int t, int shift, int f0, int f1) {
		int s = t * (1 << shift) + ((s1 * f0 + s2 * f1 + 32) >> 6);
		s2 = s1;
		s1 = std::clamp(s, -32768, 32767);
		return int16_t(s1);
	}
};
}

PackedByteArray R4Disc::xa_music(int64_t channel, int64_t first, int64_t count) {
	PackedByteArray out;
	auto it = files.find("R4.STR");
	if (f.is_null() || it == files.end()) {
		return out;
	}
	int64_t lba = it->second.first;
	std::vector<int16_t> pcm;
	pcm.reserve(size_t(count > 0 ? count * 2 : 1 << 24));
	XaChannel l, r;
	int64_t frame = 0;
	uint8_t s[SECTOR];
	for (int64_t k = 0; k < MUSIC_SECTORS; k++) {
		if (count >= 0 && frame >= first + count) {
			break;
		}
		if (!read_sector(lba + k, s)) {
			break;
		}
		// subheader: file, channel, submode (bit 2 audio), coding info
		if (!(s[18] & 0x04) || s[17] != channel) {
			continue;
		}
		const uint8_t *g = s + 24;
		for (int gi = 0; gi < 18; gi++, g += 128) {
			// (the frames before the range decoded all the same: the filters' state runs on)
			int16_t lo[4][28], hi[4][28];
			for (int i = 0; i < 4; i++) {
				// (13 to 15 give a negative shift, only in damaged sectors: undefined in C++, taken as 0 as FFmpeg's)
				int shift = std::max(0, 12 - (g[4 + i * 2] & 15)), filter = std::min(g[4 + i * 2] >> 4, 4);
				for (int j = 0; j < 28; j++) {
					int t = int(int8_t(uint8_t(g[16 + i + j * 4] << 4))) >> 4;
					lo[i][j] = l.next(t, shift, XA_TABLE[filter][0], XA_TABLE[filter][1]);
				}
				shift = std::max(0, 12 - (g[5 + i * 2] & 15));
				filter = std::min(g[5 + i * 2] >> 4, 4);
				for (int j = 0; j < 28; j++) {
					int t = int(int8_t(uint8_t(g[16 + i + j * 4] & 0xf0))) >> 4;
					hi[i][j] = r.next(t, shift, XA_TABLE[filter][0], XA_TABLE[filter][1]);
				}
			}
			for (int i = 0; i < 4; i++) {
				for (int j = 0; j < 28; j++, frame++) {
					if (frame >= first && (count < 0 || frame < first + count)) {
						pcm.push_back(lo[i][j]);
						pcm.push_back(hi[i][j]);
					}
				}
			}
		}
	}
	out.resize(int64_t(pcm.size() * 2));
	std::memcpy(out.ptrw(), pcm.data(), pcm.size() * 2);
	return out;
}

namespace {
// one sector's 18 sound groups decoded into `pcm` (stereo frames), the filters' state carried in l / r
void decode_groups(const uint8_t *g, XaChannel &l, XaChannel &r, std::vector<int16_t> &pcm) {
	for (int gi = 0; gi < 18; gi++, g += 128) {
		int16_t lo[4][28], hi[4][28];
		for (int i = 0; i < 4; i++) {
			// (13 to 15 give a negative shift, only in damaged sectors: undefined in C++, taken as 0 as FFmpeg's)
			int shift = std::max(0, 12 - (g[4 + i * 2] & 15)), filter = std::min(g[4 + i * 2] >> 4, 4);
			for (int j = 0; j < 28; j++) {
				int t = int(int8_t(uint8_t(g[16 + i + j * 4] << 4))) >> 4;
				lo[i][j] = l.next(t, shift, XA_TABLE[filter][0], XA_TABLE[filter][1]);
			}
			shift = std::max(0, 12 - (g[5 + i * 2] & 15));
			filter = std::min(g[5 + i * 2] >> 4, 4);
			for (int j = 0; j < 28; j++) {
				int t = int(int8_t(uint8_t(g[16 + i + j * 4] & 0xf0))) >> 4;
				hi[i][j] = r.next(t, shift, XA_TABLE[filter][0], XA_TABLE[filter][1]);
			}
		}
		for (int i = 0; i < 4; i++)
			for (int j = 0; j < 28; j++) {
				pcm.push_back(lo[i][j]);
				pcm.push_back(hi[i][j]);
			}
	}
}
void put32(std::vector<uint8_t> &o, uint32_t v) {
	for (int i = 0; i < 4; i++) o.push_back(uint8_t(v >> (8 * i)));
}
} // namespace

Array R4Disc::xa_extract(int64_t channel, const Array &tracks) {
	Array out;
	auto it = files.find("R4.STR");
	if (f.is_null() || it == files.end()) {
		return out;
	}
	const int64_t PER = 18 * 112;            // stereo frames a sector
	struct T {
		int64_t first, count, s0, s1;
		std::vector<uint8_t> blob;
	};
	std::vector<T> ts;
	for (int64_t i = 0; i < tracks.size(); i++) {
		Array a = tracks[i];
		int64_t first = a[0], count = a[1];
		ts.push_back(T{ first, count, first / PER, (first + count - 1) / PER, {} });
	}
	XaChannel l, r;
	std::vector<int16_t> scratch;
	uint8_t s[SECTOR];
	int64_t lba = it->second.first, k = -1;
	for (int64_t sec = 0; sec < MUSIC_SECTORS; sec++) {
		if (!read_sector(lba + sec, s)) {
			break;
		}
		if (!(s[18] & 0x04) || s[17] != channel) {
			continue;
		}
		k++;
		for (T &t : ts) {
			if (k == t.s0) {
				t.blob = { 'R', '4', 'X', 'A' };
				put32(t.blob, uint32_t(t.count));
				put32(t.blob, uint32_t(t.first - t.s0 * PER));
				put32(t.blob, uint32_t(l.s1));
				put32(t.blob, uint32_t(l.s2));
				put32(t.blob, uint32_t(r.s1));
				put32(t.blob, uint32_t(r.s2));
				put32(t.blob, uint32_t(t.s1 - t.s0 + 1));
			}
			if (k >= t.s0 && k <= t.s1) {
				t.blob.insert(t.blob.end(), s + 24, s + 24 + 2304);
			}
		}
		scratch.clear();
		decode_groups(s + 24, l, r, scratch);
	}
	for (T &t : ts) {
		PackedByteArray b;
		b.resize(int64_t(t.blob.size()));
		std::memcpy(b.ptrw(), t.blob.data(), t.blob.size());
		out.push_back(b);
	}
	return out;
}

PackedByteArray R4Disc::xa_decode(const PackedByteArray &blob) {
	PackedByteArray out;
	const uint8_t *d = blob.ptr();
	if (blob.size() < 32 || std::memcmp(d, "R4XA", 4) != 0) {
		return out;
	}
	uint32_t count = le32(d + 4), skip = le32(d + 8), n = le32(d + 28);
	n = uint32_t(std::min<size_t>(n, (size_t(blob.size()) - 32) / 2304));   // (no more sectors than the blob holds)
	XaChannel l, r;
	l.s1 = int32_t(le32(d + 12));
	l.s2 = int32_t(le32(d + 16));
	r.s1 = int32_t(le32(d + 20));
	r.s2 = int32_t(le32(d + 24));
	std::vector<int16_t> pcm;
	pcm.reserve(size_t(n) * 18 * 112 * 2);
	for (uint32_t i = 0; i < n && 32 + size_t(i + 1) * 2304 <= size_t(blob.size()); i++) {
		decode_groups(d + 32 + size_t(i) * 2304, l, r, pcm);
	}
	size_t from = size_t(skip) * 2, len = std::min(size_t(count) * 2, pcm.size() > from ? pcm.size() - from : 0);
	out.resize(int64_t(len * 2));
	if (len > 0) {
		std::memcpy(out.ptrw(), pcm.data() + from, len * 2);
	}
	return out;
}
