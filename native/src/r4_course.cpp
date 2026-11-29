#include "r4_course.h"
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <map>
#include <set>
#include <string>
#include <vector>

using namespace godot;

void R4Course::_bind_methods() {
	ClassDB::bind_static_method("R4Course", D_METHOD("geometry", "d", "segments", "vram"), &R4Course::geometry);
	ClassDB::bind_static_method("R4Course", D_METHOD("mesh", "surfaces"), &R4Course::mesh);
}

namespace {

uint32_t u32(const uint8_t *p) { return uint32_t(p[0]) | uint32_t(p[1]) << 8 | uint32_t(p[2]) << 16 | uint32_t(p[3]) << 24; }
uint16_t u16(const uint8_t *p) { return uint16_t(p[0] | p[1] << 8); }
int s16v(uint32_t v) { return int(int16_t(uint16_t(v & 0xffff))); }

int rec_size(int k) {
	static const int R[20] = { 0, 0, 0, 0, 64, 68, 48, 52, 64, 68, 48, 52, 48, 52, 56, 68, 72, 52, 56, 48 };
	return R[k];
}
int uv_off(int k) {
	if (k == 15 || k == 16) return 48;
	if (k == 17 || k == 18) return 32;
	return 24;
}
// colour kind (0 g4, 1 f, 2 g3) and offset
void colours(int k, int &kind, int &off) {
	switch (k) {
		case 4: case 5: case 8: case 9: kind = 0; off = 48; break;
		case 13: case 14: kind = 2; off = 40; break;
		case 15: case 16: kind = 1; off = 64; break;
		case 17: case 18: kind = 1; off = 48; break;
		default: kind = 1; off = 44; break;
	}
}
int window_off(int k) {
	switch (k) {
		case 5: case 9: return 64;
		case 7: case 11: return 48;
		case 14: return 52;
		case 16: return 68;
		case 18: return 52;
	}
	return -1;
}
int flags_off(int k) {
	if (k == 13 || k == 14) return 18;
	if (k == 15 || k == 16) return 60;
	if (k == 17 || k == 18) return 44;
	return 36;
}

struct RGB {
	int r, g, b;
};
RGB rgb(uint32_t w) { return RGB{ int(w & 0xff), int(w >> 8 & 0xff), int(w >> 16 & 0xff) }; }

// ncs of godot_course.py: the course light rig on a normal
RGB ncs(int nx, int ny, int nz) {
	static const int DIRS[3][3] = { { 0, 3547, -2048 }, { -1773, 3547, 1024 }, { 3899, -1212, -301 } };
	static const int LCM[3][3] = { { 1064, 1064, 1064 }, { 1515, 1515, 1515 }, { 1556, 1556, 1556 } };
	static const int BK[3] = { 0x13, 0x1d, 0x1c };
	int n[3] = { nx, ny, nz };
	int ir[3];
	for (int i = 0; i < 3; i++) {
		long v = (long(DIRS[i][0]) * n[0] + long(DIRS[i][1]) * n[1] + long(DIRS[i][2]) * n[2]) >> 12;
		ir[i] = int(std::min(std::max(v, 0L), 0x7fffL));
	}
	int c[3];
	for (int k = 0; k < 3; k++) {
		long v = ((long(BK[k]) << 4) + ((long(LCM[k][0]) * ir[0] + long(LCM[k][1]) * ir[1] + long(LCM[k][2]) * ir[2]) >> 12)) >> 4;
		c[k] = int(std::min(std::max(v, 0L), 255L));
	}
	return RGB{ c[0], c[1], c[2] };
}

struct P3 {
	double x, y, z;
};

struct Poly {
	std::string m;
	int section;
	std::vector<std::array<int, 3>> pts;
	std::vector<std::array<int, 2>> uv;
	std::vector<RGB> cols;
	int bias;
};

std::string hex(const char *fmt, unsigned v) {
	char b[16];
	std::snprintf(b, sizeof b, fmt, v);
	return b;
}

// python's slice [start:stop] of a length n
void pyslice(long start, long stop, long n, long &a, long &b) {
	if (start < 0) start = std::max(0L, start + n);
	if (stop < 0) stop = std::max(0L, stop + n);
	a = std::min(start, n);
	b = std::min(stop, n);
}

bool is_glow(const PackedByteArray &img, const std::vector<std::array<int, 2>> &uv) {
	int u0 = 255, u1 = 0, v0 = 255, v1 = 0;
	for (auto &t : uv) {
		u0 = std::min(u0, t[0]);
		u1 = std::max(u1, t[0]);
		v0 = std::min(v0, t[1]);
		v1 = std::max(v1, t[1]);
	}
	int w = u1 - u0 + 1, h = v1 - v0 + 1;
	const uint8_t *px = img.ptr();
	auto A = [&](int y, int x) -> bool { return px[((v0 + y) * 256 + u0 + x) * 4 + 3] > 0; };
	auto L = [&](int y, int x) -> int {
		const uint8_t *p = px + ((v0 + y) * 256 + u0 + x) * 4;
		return std::max(p[0], std::max(p[1], p[2]));
	};
	bool any = false;
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++)
			any = any || A(y, x);
	if (!any) {
		return false;
	}
	long ya, yb, xa, xb;
	pyslice(h / 2 - 2, h / 2 + 2, h, ya, yb);
	pyslice(w / 2 - 2, w / 2 + 2, w, xa, xb);
	double sum = 0;
	long cnt = 0;
	for (long y = ya; y < yb; y++)
		for (long x = xa; x < xb; x++) {
			sum += L(int(y), int(x));
			cnt++;
		}
	if (cnt == 0 || sum / double(cnt) < 200) {
		return false;
	}
	int mx = -1;
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++) {
			if (!A(y, x)) continue;
			bool inner = (y > 0 && A(y - 1, x)) && (y < h - 1 && A(y + 1, x)) && (x > 0 && A(y, x - 1)) && (x < w - 1 && A(y, x + 1));
			if (!inner) mx = std::max(mx, L(y, x));
		}
	return mx <= 64;
}

void put_f32(std::vector<uint8_t> &o, float f) {
	uint8_t b[4];
	std::memcpy(b, &f, 4);
	o.insert(o.end(), b, b + 4);
}
void put_u32(std::vector<uint8_t> &o, uint32_t v) {
	for (int i = 0; i < 4; i++) o.push_back(uint8_t(v >> (8 * i)));
}

struct MVert {
	float p[3];
	float uv[2];
	uint8_t c[4];
	float n[3] = { 0, 0, 0 };
};

std::vector<uint8_t> write_mesh(const std::vector<std::pair<std::string, std::vector<MVert>>> &surfaces, bool normals = false) {
	std::vector<uint8_t> o = { 'R', '4', 'M', '1' };
	put_u32(o, normals ? 1 : 0);
	put_u32(o, uint32_t(surfaces.size()));
	for (auto &s : surfaces) {
		o.push_back(uint8_t(s.first.size()));
		o.push_back(uint8_t(s.first.size() >> 8));
		o.insert(o.end(), s.first.begin(), s.first.end());
		put_u32(o, uint32_t(s.second.size()));
		for (auto &v : s.second)
			for (int i = 0; i < 3; i++) put_f32(o, v.p[i]);
		if (normals)
			for (auto &v : s.second)
				for (int i = 0; i < 3; i++) put_f32(o, v.n[i]);
		for (auto &v : s.second)
			for (int i = 0; i < 2; i++) put_f32(o, v.uv[i]);
		for (auto &v : s.second) o.insert(o.end(), v.c, v.c + 4);
	}
	return o;
}

PackedByteArray to_pba(const std::vector<uint8_t> &v) {
	PackedByteArray b;
	b.resize(int64_t(v.size()));
	std::memcpy(b.ptrw(), v.data(), v.size());
	return b;
}

} // namespace

PackedByteArray R4Course::mesh(const Array &surfaces) {
	std::vector<std::pair<std::string, std::vector<MVert>>> s;
	bool normals = false;
	for (int64_t i = 0; i < surfaces.size(); i++) {
		Array e = surfaces[i];
		std::string name = String(e[0]).utf8().get_data();
		Array P = e[1], U = e[2], C = e[3], B = e[4];
		Array N = e.size() > 5 ? Array(e[5]) : Array();
		normals = normals || N.size() > 0;
		std::vector<MVert> vs;
		for (int64_t j = 0; j < P.size(); j++) {
			Array p = P[j], u = U[j], c = C[j];
			MVert v;
			for (int k = 0; k < 3; k++) v.p[k] = float(double(p[k]));
			for (int k = 0; k < 2; k++) v.uv[k] = float(double(u[k]));
			for (int k = 0; k < 3; k++) v.c[k] = uint8_t(int(c[k]));
			v.c[3] = uint8_t(int(B[j]) & 0xff);
			if (j < N.size()) {
				Array n = N[j];
				for (int k = 0; k < 3; k++) v.n[k] = float(double(n[k]));
			}
			vs.push_back(v);
		}
		s.push_back({ name, vs });
	}
	return to_pba(write_mesh(s, normals));
}

Dictionary R4Course::geometry(const PackedByteArray &db, const Array &segments, const Ref<R4Vram> &vram) {
	const uint8_t *d = db.ptr();
	size_t dn = size_t(db.size());
	uint32_t w[20];
	for (int i = 0; i < 20; i++) w[i] = u32(d + 4 * i);
	uint32_t desc = w[3], desc_end = uint32_t(dn);
	for (int i = 4; i < 20; i++)
		if (w[i] > desc) desc_end = std::min(desc_end, w[i]);
	size_t nsec = (desc_end - desc) / 0x50;
	std::vector<Poly> polys;                      // the non-sprite polygons, in order
	std::map<std::string, std::string> mats;      // material -> page
	std::vector<std::string> board_order;
	std::map<std::string, Array> boards;
	std::map<int, int> codes;
	std::map<std::pair<int, int>, PackedByteArray> pages;
	for (size_t si = 0; si < nsec; si++) {
		const uint8_t *sec = d + desc + si * 0x50;
		for (int k = 4; k < 20; k++) {
			uint32_t sw = u32(sec + 4 * k);
			uint32_t start = sw >> 16, cnt = sw & 0xffff;
			for (uint32_t r = start; r < start + cnt; r++) {
				size_t o = w[k] + size_t(r) * rec_size(k);
				std::vector<std::array<int, 3>> pts;
				std::vector<std::array<double, 3>> loc;
				std::vector<std::array<int, 2>> uv;
				int tpage, clut;
				if (k == 13 || k == 14) {
					uint32_t xy0 = u32(d + o), z01 = u32(d + o + 4), xy1 = u32(d + o + 8), xy2 = u32(d + o + 12), z2 = u32(d + o + 16);
					pts = { { s16v(xy0), s16v(xy0 >> 16), s16v(z01) }, { s16v(xy1), s16v(xy1 >> 16), s16v(z01 >> 16) },
						{ s16v(xy2), s16v(xy2 >> 16), s16v(z2) } };
					const uint8_t *t = d + o + 20;
					clut = u16(t + 2);
					tpage = u16(t + 6);
					uv = { { t[0], t[1] }, { t[4], t[5] }, { t[8], t[9] } };
				} else {
					uint32_t xy0 = u32(d + o), z01 = u32(d + o + 4), xy1 = u32(d + o + 8), xy2 = u32(d + o + 12), z23 = u32(d + o + 16), xy3 = u32(d + o + 20);
					pts = { { s16v(xy0), s16v(xy0 >> 16), s16v(z01) }, { s16v(xy1), s16v(xy1 >> 16), s16v(z01 >> 16) },
						{ s16v(xy2), s16v(xy2 >> 16), s16v(z23) }, { s16v(xy3), s16v(xy3 >> 16), s16v(z23 >> 16) } };
					const uint8_t *t = d + o + uv_off(k);
					clut = u16(t + 2);
					tpage = u16(t + 6);
					uv = { { t[0], t[1] }, { t[4], t[5] }, { t[8], t[9] }, { t[10], t[11] } };
				}
				int kind, co;
				colours(k, kind, co);
				std::vector<uint32_t> ws;
				int nw = kind == 0 ? 4 : kind == 2 ? 3 : 1;
				for (int i = 0; i < nw; i++) ws.push_back(u32(d + o + co + 4 * i));
				std::vector<RGB> cols;
				if (kind == 1)
					for (size_t i = 0; i < pts.size(); i++) cols.push_back(rgb(ws[0]));
				else
					for (auto x : ws) cols.push_back(rgb(x));
				if (k == 15 || k == 16) {
					auto h = [&](int off) { return int(int16_t(u16(d + o + off))); };
					static const int XO[4][2] = { { 24, 28 }, { 32, 30 }, { 36, 40 }, { 44, 42 } };
					cols.clear();
					for (auto &e : XO) cols.push_back(ncs(h(e[0]), h(e[0] + 2), h(e[1])));
				} else if (k == 17 || k == 18) {
					RGB c = ncs(int16_t(u16(d + o + 24)), int16_t(u16(d + o + 26)), int16_t(u16(d + o + 28)));
					cols.assign(pts.size(), c);
				}
				int code = int(ws[0] >> 24);
				uint32_t win = 0;
				if (window_off(k) >= 0) {
					win = u32(d + o + window_off(k));
					win = (win >> 24) == 0xe2 ? (win & 0xfffff) : 0;
				}
				int bias = int(int8_t(d[o + flags_off(k) + 1]));
				std::string m = hex("tp%04x", tpage) + hex("_cl%04x", clut);
				std::string page = m;
				if (win) m += hex("_w%05x", win);
				if (code & 2) m += "_st" + std::to_string(tpage >> 5 & 3);
				mats[m] = page;
				codes[code]++;
				if (k == 12 || k == 19) {
					int oz = s16v(u16(d + o + 38)), ox = int16_t(u16(d + o + 40)), oy = int16_t(u16(d + o + 42));
					auto key = std::make_pair(tpage, clut);
					if (!pages.count(key)) pages[key] = vram->page_image(tpage, clut)->get_data();
					if (is_glow(pages[key], uv)) m += "_glow";
					if (!boards.count(m)) {
						boards[m] = Array();
						board_order.push_back(m);
					}
					Array &bl = boards[m];
					static const int Q[6] = { 0, 1, 3, 0, 3, 2 };
					for (int j : Q) {
						Dictionary e;
						Array oa, la, ua, ca;
						oa.push_back(ox);
						oa.push_back(oy);
						oa.push_back(oz);
						for (int c = 0; c < 3; c++) la.push_back(std::round(pts[j][c] / 4.0 * 100.0) / 100.0);
						ua.push_back(uv[j][0]);
						ua.push_back(uv[j][1]);
						ca.push_back(cols[j].r);
						ca.push_back(cols[j].g);
						ca.push_back(cols[j].b);
						e["o"] = oa;
						e["l"] = la;
						e["uv"] = ua;
						e["c"] = ca;
						e["b"] = bias;
						e["s"] = int64_t(si);
						bl.push_back(e);
					}
					continue;
				}
				polys.push_back(Poly{ m, int(si), pts, uv, cols, bias });
			}
		}
	}
	// the road's barriers (road_barriers)
	int barriers = 0;
	if (segments.size() > 0) {
		struct End {
			double ax, az, bx, bz, road;
		};
		std::vector<End> ends;
		int64_t ns = segments.size();
		for (int side = 0; side < 4; side += 2) {
			for (int64_t i = 0; i < ns; i++) {
				Dictionary s = segments[i], nx = segments[(i + 1) % ns];
				Array h = s["h"], nh = nx["h"];
				ends.push_back(End{ double(int64_t(s["x"]) + int64_t(h[side]) - 0x8000), double(int64_t(s["z"]) + int64_t(h[side + 1]) - 0x8000),
						double(int64_t(nx["x"]) + int64_t(nh[side]) - 0x8000), double(int64_t(nx["z"]) + int64_t(nh[side + 1]) - 0x8000),
						double(int64_t(h[8])) / 4.0 });
			}
		}
		for (auto &p : polys) {
			auto P = [&](int i) { return P3{ double(p.pts[i][0]), double(p.pts[i][1]), double(p.pts[i][2]) }; };
			P3 a = P(0), b = P(1), c = P(int(p.pts.size()) - 1);
			double ux = b.x - a.x, uy = b.y - a.y, uz = b.z - a.z, vx = c.x - a.x, vy = c.y - a.y, vz = c.z - a.z;
			double nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
			double ln = std::sqrt(nx * nx + ny * ny + nz * nz);
			if (ln == 0 || std::fabs(ny) >= 0.35 * ln) continue;
			double cx = 0, cz = 0, ymin = 1e300, ymax = -1e300;
			for (auto &q : p.pts) {
				cx += q[0];
				cz += q[2];
				ymin = std::min(ymin, double(q[1]));
				ymax = std::max(ymax, double(q[1]));
			}
			cx /= double(p.pts.size());
			cz /= double(p.pts.size());
			size_t bi = 0;
			double bd = 1e300;
			for (size_t i = 0; i < ends.size(); i++) {
				const End &e = ends[i];
				double abx = e.bx - e.ax, abz = e.bz - e.az;
				double l2 = std::max(abx * abx + abz * abz, 1e-6);
				double t = std::min(std::max(((cx - e.ax) * abx + (cz - e.az) * abz) / l2, 0.0), 1.0);
				double dx = e.ax + abx * t - cx, dz = e.az + abz * t - cz;
				double dd = std::sqrt(dx * dx + dz * dz);
				if (dd < bd) {
					bd = dd;
					bi = i;
				}
			}
			double road = ends[bi].road;
			if (bd <= 160 && road - ymin <= 170 && std::fabs(road - ymax) <= 70) {
				p.m += "_bar";
				barriers++;
			}
		}
	}
	// the hillsides through the walls (hills_through_walls)
	struct Tri {
		P3 a, b, c, n;
		int bias;
		size_t wi;
	};
	std::vector<Tri> tris;
	for (size_t wi = 0; wi < polys.size(); wi++) {
		const Poly &p = polys[wi];
		std::vector<std::array<int, 3>> ts = p.pts.size() == 4 ? std::vector<std::array<int, 3>>{ { 0, 1, 3 }, { 0, 3, 2 } } : std::vector<std::array<int, 3>>{ { 0, 1, 2 } };
		for (auto &t : ts) {
			P3 a{ double(p.pts[t[0]][0]), double(p.pts[t[0]][1]), double(p.pts[t[0]][2]) };
			P3 b{ double(p.pts[t[1]][0]), double(p.pts[t[1]][1]), double(p.pts[t[1]][2]) };
			P3 c{ double(p.pts[t[2]][0]), double(p.pts[t[2]][1]), double(p.pts[t[2]][2]) };
			double ux = b.x - a.x, uy = b.y - a.y, uz = b.z - a.z, vx = c.x - a.x, vy = c.y - a.y, vz = c.z - a.z;
			P3 n{ uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx };
			double ln = std::sqrt(n.x * n.x + n.y * n.y + n.z * n.z);
			if (ln > 0 && std::fabs(n.y) < 0.7 * ln) {
				tris.push_back(Tri{ a, b, c, P3{ n.x / ln, n.y / ln, n.z / ln }, p.bias, wi });
			}
		}
	}
	const double reach = 60, cell = 256;
	std::map<std::pair<long, long>, std::vector<size_t>> grid;
	for (size_t i = 0; i < tris.size(); i++) {
		const Tri &t = tris[i];
		long gx0 = long(std::floor((std::min(std::min(t.a.x, t.b.x), t.c.x) - reach) / cell));
		long gz0 = long(std::floor((std::min(std::min(t.a.z, t.b.z), t.c.z) - reach) / cell));
		long gx1 = long(std::floor((std::max(std::max(t.a.x, t.b.x), t.c.x) + reach) / cell));
		long gz1 = long(std::floor((std::max(std::max(t.a.z, t.b.z), t.c.z) + reach) / cell));
		for (long gx = gx0; gx <= gx1; gx++)
			for (long gz = gz0; gz <= gz1; gz++) grid[{ gx, gz }].push_back(i);
	}
	std::set<size_t> hills, walls;
	auto dot = [](const P3 &a, const P3 &b) { return a.x * b.x + a.y * b.y + a.z * b.z; };
	auto sub = [](const P3 &a, const P3 &b) { return P3{ a.x - b.x, a.y - b.y, a.z - b.z }; };
	auto cross = [](const P3 &a, const P3 &b) { return P3{ a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x }; };
	for (size_t hi = 0; hi < polys.size(); hi++) {
		const Poly &p = polys[hi];
		if (p.bias < 30) continue;
		std::vector<P3> P;
		P3 ctr{ 0, 0, 0 };
		for (auto &q : p.pts) {
			P.push_back(P3{ double(q[0]), double(q[1]), double(q[2]) });
			ctr.x += q[0];
			ctr.y += q[1];
			ctr.z += q[2];
		}
		ctr.x /= double(P.size());
		ctr.y /= double(P.size());
		ctr.z /= double(P.size());
		std::vector<int> ring = P.size() == 4 ? std::vector<int>{ 0, 1, 3, 2 } : std::vector<int>{ 0, 1, 2 };
		std::vector<std::pair<int, int>> edges;
		for (size_t i = 0; i < ring.size(); i++) edges.push_back({ ring[i], ring[(i + 1) % ring.size()] });
		if (P.size() == 4) edges.push_back({ 0, 3 });
		for (auto &e : edges) {
			for (int f = 0; f < 9; f++) {
				double fr = f / 8.0;
				P3 v{ P[e.first].x + (P[e.second].x - P[e.first].x) * fr, P[e.first].y + (P[e.second].y - P[e.first].y) * fr,
					P[e.first].z + (P[e.second].z - P[e.first].z) * fr };
				auto it = grid.find({ long(std::floor(v.x / cell)), long(std::floor(v.z / cell)) });
				if (it == grid.end()) continue;
				for (size_t ti : it->second) {
					const Tri &t = tris[ti];
					if (t.bias > p.bias - 25) continue;
					double s = dot(sub(v, t.a), t.n), sc = dot(sub(ctr, t.a), t.n);
					if (!(0 < std::fabs(s) && std::fabs(s) <= reach) || s * sc >= 0) continue;
					P3 q{ v.x - s * t.n.x, v.y - s * t.n.y, v.z - s * t.n.z };
					bool in = true;
					const P3 *E[3][2] = { { &t.a, &t.b }, { &t.b, &t.c }, { &t.c, &t.a } };
					for (auto &ed : E) {
						if (dot(cross(sub(*ed[1], *ed[0]), sub(q, *ed[0])), t.n) < -1e-6) in = false;
					}
					if (in) {
						hills.insert(hi);
						walls.insert(t.wi);
					}
				}
			}
		}
	}
	for (size_t i : hills) polys[i].m += "_hid";
	int nwalls = 0;
	for (size_t i : walls)
		if (!hills.count(i)) {
			polys[i].m += "_occ";
			nwalls++;
		}
	// the chunks of 6 sections
	std::map<int, std::vector<size_t>> by_chunk;
	for (size_t i = 0; i < polys.size(); i++) by_chunk[polys[i].section / 6].push_back(i);
	Array chunks;
	for (auto &kv : by_chunk) {
		std::vector<std::pair<std::string, std::vector<MVert>>> surfaces;
		std::map<std::string, size_t> sidx;
		std::vector<std::pair<std::string, Array>> runs;
		std::map<std::string, size_t> ridx;
		for (size_t pi : kv.second) {
			const Poly &p = polys[pi];
			std::vector<int> order = p.pts.size() == 4 ? std::vector<int>{ 0, 1, 3, 0, 3, 2 } : std::vector<int>{ 0, 1, 2 };
			if (!ridx.count(p.m)) {
				ridx[p.m] = runs.size();
				runs.push_back({ p.m, Array() });
			}
			Array &r = runs[ridx[p.m]].second;
			int ntri = int(order.size()) / 3;
			if (r.size() > 0 && int(Array(r[r.size() - 1])[0]) == p.section) {
				Array last = r[r.size() - 1];
				last[1] = int(last[1]) + ntri;
			} else {
				Array e;
				e.push_back(p.section);
				e.push_back(ntri);
				r.push_back(e);
			}
			if (!sidx.count(p.m)) {
				sidx[p.m] = surfaces.size();
				surfaces.push_back({ p.m, {} });
			}
			auto &vs = surfaces[sidx[p.m]].second;
			for (int j : order) {
				MVert v;
				v.p[0] = float(p.pts[j][0]);
				v.p[1] = float(-p.pts[j][1]);
				v.p[2] = float(-p.pts[j][2]);
				v.uv[0] = float(p.uv[j][0] / 256.0);
				v.uv[1] = float(p.uv[j][1] / 256.0);
				v.c[0] = uint8_t(p.cols[j].r);
				v.c[1] = uint8_t(p.cols[j].g);
				v.c[2] = uint8_t(p.cols[j].b);
				v.c[3] = uint8_t(p.bias & 0xff);
				vs.push_back(v);
			}
		}
		Dictionary ch;
		Array secs;
		for (int s = kv.first * 6; s < kv.first * 6 + 6; s++) secs.push_back(s);
		Dictionary rd;
		for (auto &r : runs) rd[String(r.first.c_str())] = r.second;
		ch["index"] = kv.first;
		ch["sections"] = secs;
		ch["runs"] = rd;
		ch["mesh"] = to_pba(write_mesh(surfaces));
		chunks.push_back(ch);
	}
	Dictionary out, bd, md, cd;
	for (auto &m : board_order) bd[String(m.c_str())] = boards[m];
	for (auto &kv : mats) md[String(kv.first.c_str())] = String(kv.second.c_str());
	for (auto &kv : codes) cd[kv.first] = kv.second;
	out["chunks"] = chunks;
	out["billboards"] = bd;
	out["mats"] = md;
	out["codes"] = cd;
	out["barriers"] = barriers;
	out["hills"] = int64_t(hills.size());
	out["walls"] = nwalls;
	return out;
}
