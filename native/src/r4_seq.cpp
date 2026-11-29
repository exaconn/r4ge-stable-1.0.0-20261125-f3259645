#include "r4_seq.h"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <map>
#include <vector>

using namespace godot;

void R4Seq::_bind_methods() {
	ClassDB::bind_static_method("R4Seq", D_METHOD("render", "seq", "vh", "vb"), &R4Seq::render);
}

namespace {

const int RATE = 44100;
const int STEP = 32;
const int FILTERS[5][2] = { { 0, 0 }, { 60, 0 }, { 115, -52 }, { 98, -55 }, { 122, -60 } };

uint16_t u16(const uint8_t *p) { return uint16_t(p[0] | p[1] << 8); }
int16_t s16(const uint8_t *p) { return int16_t(u16(p)); }

struct Vag {
	std::vector<float> data;
	long loop = -1;
	bool none = true;
};

Vag vag(const uint8_t *b, size_t n) {
	Vag v;
	std::vector<int> out;
	int s1 = 0, s2 = 0;
	long loop = -1;
	for (size_t o = 0; o + 15 < n; o += 16) {
		int shift = b[o] & 15, flt = std::min(b[o] >> 4, 4), flags = b[o + 1];
		if ((flags & 4) && loop < 0) {
			loop = long(out.size());
		}
		for (int i = 0; i < 28; i++) {
			int nib = (b[o + 2 + i / 2] >> (4 * (i & 1))) & 15;
			int x = (nib << 12) - ((nib & 8) ? 0x10000 : 0);
			x = (x >> shift) + ((s1 * FILTERS[flt][0] + s2 * FILTERS[flt][1] + 32) >> 6);
			x = std::clamp(x, -32768, 32767);
			out.push_back(x);
			s2 = s1;
			s1 = x;
		}
		if ((flags & 1) && o > 0) {
			if (!(flags & 2)) {
				loop = -1;
			}
			break;
		}
	}
	v.data.resize(out.size());
	for (size_t i = 0; i < out.size(); i++) {
		v.data[i] = float(out[i]) / 32768.0f;
	}
	v.loop = loop;
	v.none = false;
	return v;
}

struct Tone {
	int vol, pan, center, fine, min, max, pbmax, adsr1, adsr2, vag;
};
struct Prog {
	int mvol, mpan;
	std::vector<Tone> tones;
};

double env_rate(int rate, bool up, bool exp, double level) {
	int shift = rate >> 2;
	double step = up ? (7 - (rate & 3)) : -(8 - (rate & 3));
	long cycles = 1L << std::max(0, shift - 11);
	step = double((long)step << std::max(0, 11 - shift));
	if (up && exp && level > 0x6000) {
		cycles *= 4;
	}
	if (!up && exp) {
		step = step * level / 32768.0;
	}
	return step / double(cycles);
}

std::vector<float> envelope(int adsr1, int adsr2, long on, long total) {
	int ar = (adsr1 >> 8) & 0x7f, am = adsr1 >> 15;
	int dr = ((adsr1 >> 4) & 15) * 4, sl = ((adsr1 & 15) + 1) * 0x800;
	int sr = (adsr2 >> 6) & 0x7f, sd = (adsr2 >> 14) & 1, sm = adsr2 >> 15;
	int rr = (adsr2 & 31) * 4, rm = (adsr2 >> 5) & 1;
	double level = 0.0;
	int phase = 0;
	std::vector<float> out(size_t((total + STEP - 1) / STEP), 0.0f);
	for (size_t k = 0; k < out.size(); k++) {
		long s = long(k) * STEP;
		if (s >= on && phase < 3) {
			phase = 3;
		}
		if (phase == 0) {
			level += env_rate(ar, true, am, level) * STEP;
			if (level >= 0x7fff) {
				level = 0x7fff;
				phase = 1;
			}
		} else if (phase == 1) {
			level += env_rate(dr, false, true, level) * STEP;
			if (level <= sl) {
				level = std::max(level, 0.0);
				phase = 2;
			}
		} else if (phase == 2) {
			level += env_rate(sr, !sd, sm, level) * STEP;
		} else {
			level += env_rate(rr, false, rm, level) * STEP;
		}
		level = std::min(std::max(level, 0.0), double(0x7fff));
		out[k] = float(level / 0x7fff);
		if (phase == 3 && level <= 0) {
			break;
		}
	}
	return out;
}

struct Ev {
	long t;
	int kind;        // 0x80.. status high nibble, or 1 = meta
	int ch;          // channel, or the meta type
	std::vector<uint8_t> data;
};

struct Chan {
	int prog = 0, vol = 127, expr = 127, pan = 64;
	double bend = 0.0;
};

} // namespace

Dictionary R4Seq::render(const PackedByteArray &seqb, const PackedByteArray &vhb, const PackedByteArray &vbb) {
	Dictionary result;
	const uint8_t *vh = vhb.ptr();
	const uint8_t *vb = vbb.ptr();
	// the VAB (vab of seq_render.py)
	int ps = u16(vh + 18), vs = u16(vh + 22);
	std::map<int, Prog> progs;
	for (int i = 0; i < 128; i++) {
		const uint8_t *p = vh + 32 + 16 * i;
		if (p[0] > 0) {
			progs[i] = Prog{ p[1], p[4], {} };
		}
	}
	size_t off = 32 + 128 * 16 + 16 * 32 * size_t(ps);
	std::vector<Vag> samples(1);
	size_t pos = 0;
	for (int i = 1; i <= vs; i++) {
		size_t size = size_t(u16(vh + off + 2 * i)) << 3;
		samples.push_back(vag(vb + pos, std::min(size, size_t(vbb.size()) - std::min(pos, size_t(vbb.size())))));
		pos += size;
	}
	for (int t = 0; t < 16 * ps; t++) {
		const uint8_t *o = vh + 32 + 128 * 16 + t * 32;
		int prog = s16(o + 20), vg = s16(o + 22);
		if (vg > 0 && progs.count(prog)) {
			progs[prog].tones.push_back(Tone{ o[2], o[3], o[4], o[5], o[6], o[7], o[13] ? o[13] : 2, u16(o + 16),
					u16(o + 18), vg });
		}
	}
	// the SEQ as the MIDI file psx_sound.py writes (ppqn at 8, tempo at 10, events from 15: running status; the
	// tempo as a meta event first)
	const uint8_t *d = seqb.ptr();
	size_t dn = size_t(seqb.size());
	int div = d[8] << 8 | d[9];
	std::vector<uint8_t> tr = { 0x00, 0xff, 0x51, 0x03, d[10], d[11], d[12] };
	std::vector<uint8_t> body(d + 15, d + dn);
	static const uint8_t END[3] = { 0xff, 0x2f, 0x00 };
	auto ef = std::search(body.begin(), body.end(), END, END + 3);
	if (ef != body.end()) {
		body.erase(ef + 3, body.end());
	} else {
		body.insert(body.end(), { 0x00, 0xff, 0x2f, 0x00 });
	}
	tr.insert(tr.end(), body.begin(), body.end());
	std::vector<Ev> ev;
	{
		size_t i = 0;
		long t = 0;
		int run = 0;
		while (i < tr.size()) {
			long v = 0;
			while (true) {
				int b = tr[i++];
				v = (v << 7) | (b & 0x7f);
				if (b < 0x80) {
					break;
				}
			}
			t += v;
			int st = tr[i];
			if (st >= 0x80) {
				i++;
				if (st < 0xf0) {
					run = st;
				}
			} else {
				st = run;
			}
			if (st == 0xff) {
				int typ = tr[i], ln = tr[i + 1];
				ev.push_back(Ev{ t, 1, typ, std::vector<uint8_t>(tr.begin() + long(i) + 2, tr.begin() + long(i) + 2 + ln) });
				i += 2 + size_t(ln);
				if (typ == 0x2f) {
					break;
				}
			} else if (st == 0xf0 || st == 0xf7) {
				i += 1 + tr[i];
			} else {
				int n = ((st & 0xf0) == 0xc0 || (st & 0xf0) == 0xd0) ? 1 : 2;
				ev.push_back(Ev{ t, st & 0xf0, st & 15, std::vector<uint8_t>(tr.begin() + long(i), tr.begin() + long(i) + n) });
				i += size_t(n);
			}
		}
	}
	// tick -> seconds
	double tempo = 500000, last_s = 0.0;
	long last_t = 0;
	std::vector<double> times;
	for (auto &e : ev) {
		last_s += double(e.t - last_t) * tempo / 1e6 / div;
		last_t = e.t;
		times.push_back(last_s);
		if (e.kind == 1 && e.ch == 0x51) {
			tempo = double(e.data[0] << 16 | e.data[1] << 8 | e.data[2]);
		}
	}
	std::vector<double> loop_at, loop_end;
	for (size_t k = 0; k < ev.size(); k++) {
		if (ev[k].kind == 0xb0 && ev[k].data[0] == 99 && ev[k].data[1] == 20) {
			loop_at.push_back(times[k]);
		}
		if (ev[k].kind == 0xb0 && ev[k].data[0] == 99 && ev[k].data[1] == 30) {
			loop_end.push_back(times[k]);
		}
	}
	long length = long((times.back() + 3.0) * RATE);
	std::vector<float> mix[2] = { std::vector<float>(size_t(length), 0.0f), std::vector<float>(size_t(length), 0.0f) };
	Chan chan[16];
	struct Held {
		double start;
		int ch, key, vel;
		Chan c;
	};
	struct Note {
		Held h;
		double end;
	};
	std::map<std::pair<int, int>, Held> held;
	std::vector<std::pair<std::pair<int, int>, long>> held_order;   // (dict insertion order of the held notes)
	long held_seq = 0;
	std::map<std::pair<int, int>, long> held_at;
	std::vector<Note> notes;
	for (size_t k = 0; k < ev.size(); k++) {
		auto &e = ev[k];
		double s = times[k];
		int ch = e.ch;
		if (e.kind == 0xc0) {
			chan[ch].prog = e.data[0];
		} else if (e.kind == 0xb0) {
			if (e.data[0] == 7) {
				chan[ch].vol = e.data[1];
			} else if (e.data[0] == 11) {
				chan[ch].expr = e.data[1];
			} else if (e.data[0] == 10) {
				chan[ch].pan = e.data[1];
			}
		} else if (e.kind == 0xe0) {
			chan[ch].bend = double(((e.data[1] << 7) | e.data[0]) - 8192) / 8192.0;
		} else if (e.kind == 0x90 && e.data[1] > 0) {
			auto key = std::make_pair(ch, int(e.data[0]));
			if (held.count(key)) {
				notes.push_back(Note{ held[key], s });
				held.erase(key);
				held_at.erase(key);
			}
			held[key] = Held{ s, ch, e.data[0], e.data[1], chan[ch] };
			held_at[key] = held_seq++;
		} else if (e.kind == 0x80 || e.kind == 0x90) {
			auto key = std::make_pair(ch, int(e.data[0]));
			if (held.count(key)) {
				notes.push_back(Note{ held[key], s });
				held.erase(key);
				held_at.erase(key);
			}
		}
	}
	{
		std::vector<std::pair<long, std::pair<int, int>>> rest;
		for (auto &kv : held_at) {
			rest.push_back({ kv.second, kv.first });
		}
		std::sort(rest.begin(), rest.end());
		for (auto &r : rest) {
			notes.push_back(Note{ held[r.second], times.back() });
		}
	}
	const double PI = 3.141592653589793;
	for (auto &nt : notes) {
		const Chan &c = nt.h.c;
		auto pit = progs.find(c.prog);
		if (pit == progs.end()) {
			continue;
		}
		const Prog &prog = pit->second;
		for (const Tone &tone : prog.tones) {
			if (!(tone.min <= nt.h.key && nt.h.key <= tone.max)) {
				continue;
			}
			if (tone.vag >= int(samples.size())) {
				continue;
			}
			const Vag &sv = samples[size_t(tone.vag)];
			const std::vector<float> &data = sv.data;
			if (sv.none || data.size() < 2) {
				continue;
			}
			double ratio = std::pow(2.0, (nt.h.key - tone.center + tone.fine / 128.0 + c.bend * tone.pbmax) / 12.0);
			long on = long((nt.end - nt.h.start) * RATE);
			long tail = long(1.5 * RATE);
			std::vector<float> env = envelope(tone.adsr1, tone.adsr2, on, on + tail);
			long n = std::min(long(env.size()) * STEP, length - long(nt.h.start * RATE));
			if (n <= 0) {
				continue;
			}
			long L = long(data.size());
			bool looping = sv.loop >= 0 && sv.loop < L - 1;
			if (!looping) {
				n = std::min(n, long(double(L - 1) / ratio));
			}
			if (n <= 0) {
				continue;
			}
			double gain = (nt.h.vel / 127.0) * (tone.vol / 127.0) * (prog.mvol / 127.0) * (c.vol / 127.0) * (c.expr / 127.0);
			double pan = std::min(std::max((tone.pan - 64) + (c.pan - 64) + 64, 0), 127) / 127.0;
			double cl = std::cos(pan * PI / 2), cr = std::sin(pan * PI / 2);
			long a = long(nt.h.start * RATE);
			long span = L - sv.loop;
			for (long j = 0; j < n; j++) {
				double p = double(j) * ratio;
				if (looping && p >= double(L - 1)) {
					p = double(sv.loop) + std::fmod(p - double(sv.loop), double(span - 1));
				}
				long i0 = long(p);
				float fr = float(p - double(i0));
				float w = data[size_t(i0)] * (1.0f - fr) + data[size_t(std::min(i0 + 1, L - 1))] * fr;
				float sig = w * env[size_t(j / STEP)] * float(gain);
				mix[0][size_t(a + j)] = float(double(mix[0][size_t(a + j)]) + double(sig) * cl);
				mix[1][size_t(a + j)] = float(double(mix[1][size_t(a + j)]) + double(sig) * cr);
			}
		}
	}
	double loop = 0.0;
	if (!loop_at.empty() && !loop_end.empty()) {
		long a = long(loop_at[0] * RATE), b = long(loop_end.back() * RATE);
		for (int k = 0; k < 2; k++) {
			std::vector<float> tail(mix[k].begin() + b, mix[k].end());
			mix[k].resize(size_t(b));
			long n = std::min(long(tail.size()), b - a);
			for (long j = 0; j < n; j++) {
				mix[k][size_t(a + j)] += tail[size_t(j)];
			}
		}
		loop = double(a) / RATE;
		length = b;
	}
	float peak = 0.0f;
	for (int k = 0; k < 2; k++) {
		for (float x : mix[k]) {
			peak = std::max(peak, std::fabs(x));
		}
	}
	double pk = peak > 0 ? double(peak) : 1.0;
	float k85 = float(0.85 / pk);
	PackedByteArray pcm;
	pcm.resize(length * 4);
	int16_t *o = reinterpret_cast<int16_t *>(pcm.ptrw());
	for (long j = 0; j < length; j++) {
		for (int k = 0; k < 2; k++) {
			float x = mix[k][size_t(j)] * k85;
			x = std::min(std::max(x, -1.0f), 1.0f) * 32767.0f;
			o[j * 2 + k] = int16_t(x);
		}
	}
	result["pcm"] = pcm;
	result["loop"] = std::round(loop * 10000.0) / 10000.0;
	result["notes"] = int64_t(notes.size());
	return result;
}
