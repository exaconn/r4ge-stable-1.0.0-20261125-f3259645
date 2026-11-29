/* r4_flac: a FLAC file to a 16-bit PCM WAV, for the main menu's own music (HomeMusic: Godot reads MP3, Ogg and WAV
 * files at run time, not FLAC). Decoded by dr_flac (dr_flac.h, public domain / MIT-0, github.com/mackron/dr_libs).
 *   r4_flac <in.flac> <out.wav>     paths in UTF-8; exit 0 on success, 1 on a bad call, 2 unreadable, 3 unwritable
 * Linux:   gcc -O2 tools/r4_flac/r4_flac.c -o bin/r4_flac -lm
 * Windows: x86_64-w64-mingw32-gcc -O2 tools/r4_flac/r4_flac.c -o bin/r4_flac.exe -municode */
#define DR_FLAC_IMPLEMENTATION
#define DR_FLAC_NO_OGG
#include "dr_flac.h"

#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>

#ifdef _WIN32
#include <windows.h>
static FILE *open_out(const wchar_t *path) { return _wfopen(path, L"wb"); }
#else
static FILE *open_out(const char *path) { return fopen(path, "wb"); }
#endif

static void put16(FILE *f, uint16_t v) { fputc(v & 0xff, f); fputc(v >> 8, f); }
static void put32(FILE *f, uint32_t v) { put16(f, v & 0xffff); put16(f, v >> 16); }

static int convert(drflac *fl, FILE *out) {
    uint32_t ch = fl->channels, rate = fl->sampleRate;
    uint64_t frames = fl->totalPCMFrameCount;
    uint64_t bytes = frames * ch * 2;
    if (bytes > 0xffffffffull - 44) return 3;
    fwrite("RIFF", 1, 4, out); put32(out, (uint32_t)(36 + bytes)); fwrite("WAVEfmt ", 1, 8, out);
    put32(out, 16); put16(out, 1); put16(out, (uint16_t)ch); put32(out, rate); put32(out, rate * ch * 2);
    put16(out, (uint16_t)(ch * 2)); put16(out, 16); fwrite("data", 1, 4, out); put32(out, (uint32_t)bytes);
    drflac_int16 buf[4096 * 8];
    uint64_t per = sizeof(buf) / sizeof(buf[0]) / ch, n;
    while ((n = drflac_read_pcm_frames_s16(fl, per, buf)) > 0)
        if (fwrite(buf, 2 * ch, (size_t)n, out) != n) return 3;
    return 0;
}

#ifdef _WIN32
int wmain(int argc, wchar_t **argv) {
    if (argc != 3) return 1;
    drflac *fl = drflac_open_file_w(argv[1], NULL);
#else
int main(int argc, char **argv) {
    if (argc != 3) return 1;
    drflac *fl = drflac_open_file(argv[1], NULL);
#endif
    if (!fl) return 2;
    FILE *out = open_out(argv[2]);
    if (!out) { drflac_close(fl); return 3; }
    int r = convert(fl, out);
    fclose(out);
    drflac_close(fl);
    return r;
}
