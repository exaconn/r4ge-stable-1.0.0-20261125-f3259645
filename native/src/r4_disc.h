// R4Disc: the game's disc image read by the game itself (a game exported without the original assets): the
// MODE2/2352 image of Ridge Racer Type 4 (USA, SLUS-00797), its files found by the ISO 9660 root directory.
// - read_file(name): a file's data (Form 1: 2048 bytes a sector: SYSTEM.CNF, SLUS_007.97, R4.BIN);
// - xa_music(channel, first, count): R4.STR's XA music (its first MUSIC_SECTORS sectors: 7 interleaved channels, 37.8
//   kHz stereo 4-bit ADPCM), channel `channel` decoded to 16-bit stereo PCM frames first .. first + count - 1 (all
//   of it: count -1), as ffmpeg's adpcm_xa decoder does (tools/rebuild_assets.sh made the songs that way).
#pragma once
#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <map>
#include <string>

namespace godot {

class R4Disc : public RefCounted {
	GDCLASS(R4Disc, RefCounted)

	Ref<FileAccess> f;
	std::map<std::string, std::pair<int64_t, int64_t>> files;   // name -> (first sector, size in bytes)
	bool read_sector(int64_t lba, uint8_t *out);                  // 2352 bytes

protected:
	static void _bind_methods();

public:
	static constexpr int64_t SECTOR = 2352;
	static constexpr int64_t MUSIC_SECTORS = 167224;

	int64_t open(const String &path);                 // Error: OK, ERR_FILE_CANT_OPEN, ERR_FILE_UNRECOGNIZED
	bool is_open() const { return f.is_valid(); }
	PackedByteArray read_file(const String &name);
	int64_t file_size(const String &name);
	PackedByteArray xa_music(int64_t channel, int64_t first, int64_t count);
	// the songs [[first, count], ...] of channel `channel` as XA blobs, in one pass: "R4XA", u32 frames, u32 frames
	// skipped in the first sector, s32 filter state (left s1, s2, right s1, s2) at that sector, u32 sectors, then each
	// sector's 2304 bytes of sound groups: the game's own ADPCM, kept as it is (R4Rebuild's R4.pck: no disc needed)
	Array xa_extract(int64_t channel, const Array &tracks);
	// a blob of xa_extract decoded: 16-bit stereo PCM, the same samples as xa_music
	static PackedByteArray xa_decode(const PackedByteArray &blob);
	int64_t xa_rate() const { return 37800; }
};

} // namespace godot
