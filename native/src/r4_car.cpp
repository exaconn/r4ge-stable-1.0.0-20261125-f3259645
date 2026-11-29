#include "r4_car.h"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <tuple>
#include <vector>

using namespace godot;

void R4Car::_bind_methods() {
	ClassDB::bind_static_method("R4Car", D_METHOD("page_image", "page", "clut"), &R4Car::page_image);
	ClassDB::bind_static_method("R4Car", D_METHOD("index_image", "page"), &R4Car::index_image);
	ClassDB::bind_static_method("R4Car", D_METHOD("mesh_parts", "d", "page", "opts"), &R4Car::mesh_parts);
	ClassDB::bind_static_method("R4Car", D_METHOD("conform_decal", "decal", "body"), &R4Car::conform_decal);
	ClassDB::bind_static_method("R4Car", D_METHOD("paint_use", "d", "page"), &R4Car::paint_use);
}

namespace {

const double PI = 3.141592653589793;
const int TYRE_SEGMENTS_LOW = 12;
const int HUB_SEGMENTS = 24;
const double HUB_CROP = 0.96;
const double TYRE_BEVEL = 1.5;
const int DECAL_GRID = 8;
const double DECAL_LIFT = 0.6;
const double DECAL_REACH = 12.0;

uint32_t u32(const uint8_t *p) { return uint32_t(p[0]) | uint32_t(p[1]) << 8 | uint32_t(p[2]) << 16 | uint32_t(p[3]) << 24; }
uint16_t u16(const uint8_t *p) { return uint16_t(p[0] | p[1] << 8); }
int16_t s16(const uint8_t *p) { return int16_t(u16(p)); }
double pyround(double x) { return std::nearbyint(x); }   // (round half to even, as Python's round)

uint16_t page_word(const PackedByteArray &page, int row, int col) {
	int64_t o = (int64_t(row) * 64 + col) * 2;
	return o + 1 < page.size() ? uint16_t(page[o] | page[o + 1] << 8) : 0;
}
int page_index(const PackedByteArray &page, int x, int y) {
	return page_word(page, y, x / 4) >> ((x & 3) * 4) & 15;
}

void rgba(uint16_t c, uint8_t *o, bool transparent_zero = true) {
	int r = (c & 31) << 3, g = (c >> 5 & 31) << 3, b = (c >> 10 & 31) << 3;
	o[0] = uint8_t(r | r >> 5);
	o[1] = uint8_t(g | g >> 5);
	o[2] = uint8_t(b | b >> 5);
	o[3] = (transparent_zero && c == 0) ? 0 : 255;
}

typedef std::array<double, 3> V3;
typedef std::array<double, 2> V2;

struct Poly {
	int t = 0;
	std::vector<V3> p, n;
	std::vector<V2> uv;
	std::string m;
	std::array<int, 3> rgb{ 255, 255, 255 };
	int bias = 0, env = 0, sec = 0;
	std::vector<int> order;         // empty: (0, 1, 2, 1, 3, 2)
	std::string role;
	bool has_ring = false;
	std::array<double, 2> ring{ 0, 0 };
	long id = 0;                    // the read polygon's number (polys.index(f))
};

struct Disc {
	double x, cy, cz, R, k, xt;
	int outward;
	std::array<double, 2> xs;
};

// the alpha of a car texture texel (the painted page's CLUT entry != 0)
struct Tex {
	const PackedByteArray *page;
	bool opaque(const std::string &m, int x, int y) const {
		if (m.rfind("clut_", 0) != 0) return false;
		int clut = std::stoi(m.substr(5), nullptr, 16);
		int row = clut >> 6, col = (clut & 3) * 16;
		return page_word(*page, row, col + page_index(*page, x, y)) != 0;
	}
};

std::optional<double> rim_ratio(const Tex &tex, const Poly &f) {
	if (f.m.rfind("clut_", 0) != 0) return std::nullopt;
	double u0 = 1e9, u1 = -1e9, v0 = 1e9, v1 = -1e9;
	for (auto &t : f.uv) {
		u0 = std::min(u0, t[0]);
		u1 = std::max(u1, t[0]);
		v0 = std::min(v0, t[1]);
		v1 = std::max(v1, t[1]);
	}
	u1 += 1;
	v1 += 1;
	if (u1 - u0 < 8 || v1 - v0 < 8) return std::nullopt;
	double cu = (u0 + u1) / 2, cv = (v0 + v1) / 2, half = std::min(u1 - u0, v1 - v0) / 2;
	double sum = 0;
	for (int k = 0; k < 16; k++) {
		double a = k * PI / 8;
		double r = 0;
		int nmax = int(half * 4) + 1;
		for (int i = 0; i < nmax; i++) {
			double t = i / 4.0;
			int x = int(cu + t * std::cos(a)), y = int(cv + t * std::sin(a));
			if (u0 <= x && x < std::min(u1, 256.0) && v0 <= y && y < std::min(v1, 256.0) && tex.opaque(f.m, x, y)) r = t;
		}
		sum += r + 0.25;
	}
	return sum / 16 / half;
}

struct FaceUV {
	bool ok = false;
	double det = 0, y0, z0, y1, z1, y2, z2;
	V2 uv0, uv1, uv2;
	V2 at(double y, double z) const {
		double a = ((y - y0) * (z2 - z0) - (y2 - y0) * (z - z0)) / det;
		double b = ((y1 - y0) * (z - z0) - (y - y0) * (z1 - z0)) / det;
		return V2{ uv0[0] + a * (uv1[0] - uv0[0]) + b * (uv2[0] - uv0[0]), uv0[1] + a * (uv1[1] - uv0[1]) + b * (uv2[1] - uv0[1]) };
	}
};

FaceUV face_uv(const Poly &f) {
	FaceUV r;
	r.y0 = f.p[0][1];
	r.z0 = f.p[0][2];
	r.y1 = f.p[1][1];
	r.z1 = f.p[1][2];
	r.y2 = f.p[2][1];
	r.z2 = f.p[2][2];
	r.det = (r.y1 - r.y0) * (r.z2 - r.z0) - (r.y2 - r.y0) * (r.z1 - r.z0);
	r.uv0 = f.uv[0];
	r.uv1 = f.uv[1];
	r.uv2 = f.uv[2];
	r.ok = r.det != 0;
	return r;
}

std::optional<Poly> disc(const Poly &f, double x, double cy, double cz, const std::vector<V2> &ring) {
	FaceUV fu = face_uv(f);
	if (!fu.ok) return std::nullopt;
	Poly d = f;
	d.p.clear();
	d.p.push_back(V3{ x, cy, cz });
	for (auto &r : ring) d.p.push_back(V3{ x, r[0], r[1] });
	d.order.clear();
	int L = int(d.p.size());
	for (int j = 1; j < L; j++) {
		int k = j + 1 < L ? j + 1 : 1;
		if (fu.det > 0) {
			d.order.insert(d.order.end(), { 0, j, k });
		} else {
			d.order.insert(d.order.end(), { 0, k, j });
		}
	}
	d.n.assign(size_t(L), f.n[0]);
	d.uv.clear();
	for (auto &p : d.p) d.uv.push_back(fu.at(p[1], p[2]));
	return d;
}

std::set<double> xset(const Poly &q) {
	std::set<double> s;
	for (auto &p : q.p) s.insert(p[0]);
	return s;
}

std::vector<Poly> round_tyres(std::vector<Poly> polys, const Tex &tex, std::vector<Disc> *discs, int segments) {
	std::vector<size_t> faces;
	for (size_t i = 0; i < polys.size(); i++) {
		const Poly &q = polys[i];
		if (q.t == 3 && xset(q).size() == 1 && (q.sec == 4 || q.sec == 5 || q.sec == 6)) faces.push_back(i);
	}
	std::vector<std::pair<std::array<double, 2>, std::vector<size_t>>> rings;
	for (size_t i = 0; i < polys.size(); i++) {
		const Poly &q = polys[i];
		auto xs = xset(q);
		if (xs.size() != 2 || std::find(faces.begin(), faces.end(), i) != faces.end()) continue;
		double x0 = *xs.begin(), x1 = *xs.rbegin();
		std::vector<std::pair<double, double>> ya, yb;
		for (auto &p : q.p) {
			if (p[0] == x0) ya.push_back({ p[1], p[2] });
			if (p[0] == x1) yb.push_back({ p[1], p[2] });
		}
		std::sort(ya.begin(), ya.end());
		std::sort(yb.begin(), yb.end());
		if (ya.size() != 2 || ya != yb || ya[0] == ya[1]) continue;
		std::array<double, 2> key{ x0, x1 };
		auto it = std::find_if(rings.begin(), rings.end(), [&](auto &e) { return e.first == key; });
		if (it == rings.end()) {
			rings.push_back({ key, { i } });
		} else {
			it->second.push_back(i);
		}
	}
	std::vector<Poly> out;
	std::set<size_t> done;
	for (auto &rg : rings) {
		auto xs = rg.first;
		auto &idx = rg.second;
		if (idx.size() < 5) continue;
		std::vector<size_t> near;
		for (size_t fi : faces) {
			double fx = polys[fi].p[0][0];
			if (xs[0] - 4 <= fx && fx <= xs[1] + 4) near.push_back(fi);
		}
		std::set<std::pair<double, double>> pts;
		for (size_t i : idx)
			for (auto &p : polys[i].p) pts.insert({ p[1], p[2] });
		double cy, cz;
		double fymin = 0, fymax = 0, fzmin = 0, fzmax = 0;
		if (!near.empty()) {
			const Poly &f = polys[near[0]];
			fymin = fymax = f.p[0][1];
			fzmin = fzmax = f.p[0][2];
			for (auto &p : f.p) {
				fymin = std::min(fymin, p[1]);
				fymax = std::max(fymax, p[1]);
				fzmin = std::min(fzmin, p[2]);
				fzmax = std::max(fzmax, p[2]);
			}
			cy = (fymin + fymax) / 2;
			cz = (fzmin + fzmax) / 2;
		} else {
			double sy = 0, sz = 0;
			for (auto &p : pts) {
				sy += p.first;
				sz += p.second;
			}
			cy = sy / double(pts.size());
			cz = sz / double(pts.size());
		}
		double r0 = 0;
		for (auto &p : pts) r0 += std::hypot(p.first - cy, p.second - cz);
		r0 /= double(pts.size());
		double R = r0;
		if (!near.empty()) {
			double half = (fymax - fymin + fzmax - fzmin) / 4;
			auto ratio = rim_ratio(tex, polys[near[0]]);
			if (ratio && *ratio != 0 && 0.8 * r0 <= half * *ratio && half * *ratio <= 1.25 * r0) R = half * *ratio;
		}
		size_t first_piece = out.size();
		for (size_t i : idx) {
			const Poly &q = polys[i];
			std::set<std::pair<double, double>> es;
			for (auto &p : q.p) es.insert({ p[1], p[2] });
			std::vector<std::pair<double, double>> ends(es.begin(), es.end());
			double ang[2] = { std::atan2(ends[0].second - cz, ends[0].first - cy), std::atan2(ends[1].second - cz, ends[1].first - cy) };
			double arc = std::fmod(ang[1] - ang[0] + PI, 2 * PI);
			if (arc < 0) arc += 2 * PI;
			arc -= PI;
			if (segments == TYRE_SEGMENTS_LOW) {
				double step = 2 * PI / segments;
				double a0 = pyround(ang[0] / step) * step;
				arc = pyround((ang[0] + arc) / step) * step - a0;
				ang[0] = a0;
				ang[1] = a0 + arc;
				if (std::fabs(arc) < 1e-6) {
					done.insert(i);
					continue;
				}
			}
			int k = std::max(1, int(pyround(std::fabs(arc) * segments / (2 * PI))));
			for (int s = 0; s < k; s++) {
				double fr[2] = { double(s) / k, double(s + 1) / k };
				Poly piece = q;
				piece.p.clear();
				piece.n.clear();
				piece.uv.clear();
				for (int j = 0; j < 4; j++) {
					double x = q.p[j][0], y = q.p[j][1], z = q.p[j][2];
					int e = (std::make_pair(y, z) == ends[0]) ? 0 : 1;
					double t = e == 0 ? fr[0] : fr[1];
					double a = ang[0] + arc * t;
					int other = -1;
					for (int jj = 0; jj < 4; jj++)
						if (q.p[jj][0] == x && jj != j) {
							other = jj;
							break;
						}
					V2 uva = e == 0 ? q.uv[j] : q.uv[other], uvb = e == 0 ? q.uv[other] : q.uv[j];
					piece.p.push_back(V3{ x, cy + R * std::cos(a), cz + R * std::sin(a) });
					piece.n.push_back(V3{ 0, pyround(4096 * std::cos(a)), pyround(4096 * std::sin(a)) });
					piece.uv.push_back(V2{ uva[0] + (uvb[0] - uva[0]) * t, uva[1] + (uvb[1] - uva[1]) * t });
				}
				piece.has_ring = true;
				piece.ring = xs;
				piece.role = "tread";
				out.push_back(piece);
			}
			done.insert(i);
		}
		std::vector<size_t> pieces;
		for (size_t i = 0; i < out.size(); i++)
			if (out[i].has_ring && out[i].ring == xs) pieces.push_back(i);
		(void)first_piece;
		for (size_t fi : near) {
			const Poly f = polys[fi];
			std::set<std::tuple<double, double, double>> rp;
			for (size_t pi : pieces)
				for (auto &p : out[pi].p) rp.insert({ std::nearbyint(std::atan2(p[2] - cz, p[1] - cy) * 1e9) / 1e9, p[1], p[2] });
			if (rp.size() < 8) continue;
			double fx = f.p[0][0];
			double x = std::fabs(xs[0] - fx) <= std::fabs(xs[1] - fx) ? xs[0] : xs[1];
			int outward = x == xs[1] ? 1 : -1;
			double fy0 = 1e300, fy1 = -1e300, umin = 1e300, umax = -1e300;
			for (auto &p : f.p) {
				fy0 = std::min(fy0, p[1]);
				fy1 = std::max(fy1, p[1]);
			}
			for (auto &u : f.uv) {
				umin = std::min(umin, u[0]);
				umax = std::max(umax, u[0]);
			}
			double span = umax - umin + 1;
			double w = TYRE_BEVEL * (fy1 - fy0) / std::max(span, 1.0);
			double k = (R - w) / R;
			double xt = x - outward * w * 0.6;
			std::vector<V2> ring;
			for (auto &e : rp) ring.push_back(V2{ cy + (std::get<1>(e) - cy) * k, cz + (std::get<2>(e) - cz) * k });
			auto d = disc(f, x, cy, cz, ring);
			if (!d) continue;
			d->role = "rim";
			out.push_back(*d);
			done.insert(fi);
			if (discs) discs->push_back(Disc{ x, cy, cz, R, k, xt, outward, xs });
			FaceUV fu = face_uv(f);
			for (size_t pi : pieces) {
				const Poly q = out[pi];
				Poly bev = q;
				bev.has_ring = false;
				bev.role = "bevel";
				bev.m = f.m;
				bev.rgb = f.rgb;
				bev.env = f.env;
				for (int j = 0; j < 4; j++) {
					double px = q.p[j][0], py = q.p[j][1], pz = q.p[j][2];
					if (px == x) {
						bev.p[j] = V3{ xt, py, pz };
						continue;
					}
					int jo = -1;
					for (int jj = 0; jj < 4; jj++)
						if (q.p[jj][0] == x && q.p[jj][1] == py && q.p[jj][2] == pz) {
							jo = jj;
							break;
						}
					double ny = q.p[jo][1], nz = q.p[jo][2];
					bev.p[j] = V3{ x, cy + (ny - cy) * k, cz + (nz - cz) * k };
					bev.uv[j] = q.uv[jo];
				}
				for (int j = 0; j < 4; j++) {
					double a = std::atan2(bev.p[j][2] - cz, bev.p[j][1] - cy);
					bev.n[j] = V3{ pyround(2896.0 * outward), pyround(2896 * std::cos(a)), pyround(2896 * std::sin(a)) };
					bev.uv[j] = fu.at(bev.p[j][1], bev.p[j][2]);
				}
				out.push_back(bev);
			}
			for (size_t pi : pieces)
				for (auto &p : out[pi].p)
					if (p[0] == x) p[0] = xt;
		}
	}
	std::vector<Poly> res;
	for (size_t i = 0; i < polys.size(); i++)
		if (!done.count(i)) res.push_back(polys[i]);
	res.insert(res.end(), out.begin(), out.end());
	return res;
}

std::vector<Poly> fit_hubs(const std::vector<Poly> &polys, const std::vector<Disc> &discs) {
	std::vector<Poly> out;
	for (Poly q : polys) {
		auto xs = xset(q);
		if (q.t == 3 && xs.size() == 1 && !discs.empty()) {
			double x = *xs.begin();
			double y0 = 1e300, y1 = -1e300, z0 = 1e300, z1 = -1e300;
			for (auto &p : q.p) {
				y0 = std::min(y0, p[1]);
				y1 = std::max(y1, p[1]);
				z0 = std::min(z0, p[2]);
				z1 = std::max(z1, p[2]);
			}
			double cy = (y0 + y1) / 2, cz = (z0 + z1) / 2, half = std::max(y1 - y0, z1 - z0) / 2;
			const Disc *best = nullptr;
			for (auto &d : discs) {
				if (std::fabs(cy - d.cy) <= 2 && std::fabs(cz - d.cz) <= 2 && d.xs[0] - 6 <= x && x <= d.xs[1] + 6) {
					if (!best || std::fabs(d.x - x) < std::fabs(best->x - x)) best = &d;
				}
			}
			if (best) {
				const Disc &d = *best;
				double f = std::min(1.0, d.R * d.k / std::max(half, 1e-6));
				double inner = d.xt - d.outward * 0.5;
				double nx = d.outward * (x - inner) > 0 ? inner : x;
				for (auto &p : q.p) p = V3{ nx, d.cy + (p[1] - d.cy) * f, d.cz + (p[2] - d.cz) * f };
				double rr = half * f * HUB_CROP;
				std::vector<V2> ring;
				for (int i = 0; i < HUB_SEGMENTS; i++)
					ring.push_back(V2{ d.cy + rr * std::cos(2 * PI * i / HUB_SEGMENTS), d.cz + rr * std::sin(2 * PI * i / HUB_SEGMENTS) });
				auto dd = disc(q, nx, d.cy, d.cz, ring);
				if (dd) q = *dd;
			}
		}
		out.push_back(q);
	}
	return out;
}

// --- r4mesh -----------------------------------------------------------------------------------------------------

struct MV {
	float p[3], n[3], uv[2];
	uint8_t c[4];
};
typedef std::vector<std::pair<std::string, std::vector<MV>>> Surfaces;

void put_u32(std::vector<uint8_t> &o, uint32_t v) {
	for (int i = 0; i < 4; i++) o.push_back(uint8_t(v >> (8 * i)));
}
void put_f(std::vector<uint8_t> &o, float f) {
	uint8_t b[4];
	std::memcpy(b, &f, 4);
	o.insert(o.end(), b, b + 4);
}

PackedByteArray write_mesh(const Surfaces &s, bool normals) {
	std::vector<uint8_t> o = { 'R', '4', 'M', '1' };
	put_u32(o, normals ? 1 : 0);
	put_u32(o, uint32_t(s.size()));
	for (auto &e : s) {
		o.push_back(uint8_t(e.first.size()));
		o.push_back(uint8_t(e.first.size() >> 8));
		o.insert(o.end(), e.first.begin(), e.first.end());
		put_u32(o, uint32_t(e.second.size()));
		for (auto &v : e.second)
			for (int i = 0; i < 3; i++) put_f(o, v.p[i]);
		if (normals)
			for (auto &v : e.second)
				for (int i = 0; i < 3; i++) put_f(o, v.n[i]);
		for (auto &v : e.second)
			for (int i = 0; i < 2; i++) put_f(o, v.uv[i]);
		for (auto &v : e.second) o.insert(o.end(), v.c, v.c + 4);
	}
	PackedByteArray b;
	b.resize(int64_t(o.size()));
	std::memcpy(b.ptrw(), o.data(), o.size());
	return b;
}

Surfaces read_mesh(const PackedByteArray &b, bool &normals) {
	Surfaces s;
	const uint8_t *d = b.ptr();
	normals = (u32(d + 4) & 1) != 0;
	uint32_t ns = u32(d + 8);
	size_t o = 12;
	for (uint32_t k = 0; k < ns; k++) {
		int ln = u16(d + o);
		std::string name(reinterpret_cast<const char *>(d + o + 2), size_t(ln));
		o += 2 + size_t(ln);
		uint32_t n = u32(d + o);
		o += 4;
		std::vector<MV> vs(n);
		for (uint32_t i = 0; i < n; i++) std::memcpy(vs[i].p, d + o + 12 * i, 12);
		o += 12 * size_t(n);
		if (normals) {
			for (uint32_t i = 0; i < n; i++) std::memcpy(vs[i].n, d + o + 12 * i, 12);
			o += 12 * size_t(n);
		} else {
			for (auto &v : vs) v.n[0] = v.n[1] = v.n[2] = 0;
		}
		for (uint32_t i = 0; i < n; i++) std::memcpy(vs[i].uv, d + o + 8 * i, 8);
		o += 8 * size_t(n);
		for (uint32_t i = 0; i < n; i++) std::memcpy(vs[i].c, d + o + 4 * i, 4);
		o += 4 * size_t(n);
		s.push_back({ name, vs });
	}
	return s;
}

} // namespace

Ref<Image> R4Car::page_image(const PackedByteArray &page, int64_t clut) {
	int row = int(clut >> 6), col = int(clut & 3) * 16;
	PackedByteArray px;
	px.resize(256 * 256 * 4);
	uint8_t *o = px.ptrw();
	for (int y = 0; y < 256; y++)
		for (int x = 0; x < 256; x++) rgba(page_word(page, row, col + page_index(page, x, y)), o + (y * 256 + x) * 4);
	return Image::create_from_data(256, 256, false, Image::FORMAT_RGBA8, px);
}

Ref<Image> R4Car::index_image(const PackedByteArray &page) {
	PackedByteArray px;
	px.resize(256 * 256 * 4);
	uint8_t *o = px.ptrw();
	for (int y = 0; y < 256; y++)
		for (int x = 0; x < 256; x++) {
			uint8_t g = uint8_t(page_index(page, x, y) * 17);
			uint8_t *p = o + (y * 256 + x) * 4;
			p[0] = p[1] = p[2] = g;
			p[3] = 255;
		}
	return Image::create_from_data(256, 256, false, Image::FORMAT_RGBA8, px);
}

Dictionary R4Car::mesh_parts(const PackedByteArray &db, const PackedByteArray &page, const Dictionary &opts) {
	const uint8_t *d = db.ptr();
	uint32_t n = u32(d), vo = u32(d + 4), no = u32(d + 8);
	std::vector<uint32_t> secs;
	for (uint32_t i = 0; i < n; i++) secs.push_back(u32(d + 12 + 4 * i));
	secs.push_back(vo);
	uint32_t nv = (no - vo) / 8, nn = (uint32_t(db.size()) - no) / 8;
	std::set<std::string> drop, keep;
	bool has_keep = opts.has("keep");
	Array da = opts.get("drop", Array()), ka = opts.get("keep", Array());
	for (int64_t i = 0; i < da.size(); i++) drop.insert(String(da[i]).utf8().get_data());
	for (int64_t i = 0; i < ka.size(); i++) keep.insert(String(ka[i]).utf8().get_data());
	int segments = int(opts.get("segments", 32));
	bool wheels_only = bool(opts.get("wheels_only", false)), original = bool(opts.get("original", false));
	bool lods = bool(opts.get("lods", false));
	Tex tex{ &page };
	long counter = 0;
	auto read = [&](uint32_t sec) {
		std::vector<Poly> polys;
		if (sec >= n) return polys;
		size_t o = secs[sec], end = secs[sec + 1] - 4;
		while (o < end) {
			int t = u16(d + o), c = u16(d + o + 2);
			o += 4;
			for (int k = 0; k < c; k++) {
				int vi[4], ni[4];
				for (int j = 0; j < 4; j++) {
					vi[j] = u16(d + o + 2 * j);
					ni[j] = u16(d + o + 8 + 2 * j);
				}
				size_t size = t == 2 ? 24 : 32;
				if (*std::max_element(vi, vi + 4) >= int(nv) || *std::max_element(ni, ni + 4) >= int(nn)) {
					o += size;
					continue;
				}
				Poly q;
				q.t = t;
				q.sec = int(sec);
				if (t == 3) {
					char b[16];
					std::snprintf(b, sizeof b, "clut_%04x", u16(d + o + 18));
					q.m = b;
					q.uv = { V2{ double(d[o + 16]), double(d[o + 17]) }, V2{ double(d[o + 20]), double(d[o + 21]) },
						V2{ double(d[o + 24]), double(d[o + 25]) }, V2{ double(d[o + 26]), double(d[o + 27]) } };
					q.bias = int8_t(d[o + 29]);
				} else {
					q.rgb = { d[o + 16], d[o + 17], d[o + 18] };
					char b[16];
					std::snprintf(b, sizeof b, "flat_%02x%02x%02x", q.rgb[0], q.rgb[1], q.rgb[2]);
					q.m = b;
					q.uv.assign(4, V2{ 0, 0 });
					q.bias = int8_t(d[o + 21]);
				}
				if (drop.count(q.m) || (has_keep && !keep.count(q.m))) {
					o += size;
					continue;
				}
				q.env = t == 3 ? (u16(d + o + 30) & 3) : 0;
				for (int j = 0; j < 4; j++) {
					const uint8_t *v = d + vo + vi[j] * 8, *nm = d + no + ni[j] * 8;
					q.p.push_back(V3{ double(s16(v)), double(s16(v + 2)), double(s16(v + 4)) });
					q.n.push_back(V3{ double(s16(nm)), double(s16(nm + 2)), double(s16(nm + 4)) });
				}
				q.id = counter++;
				polys.push_back(q);
				o += size;
			}
		}
		return polys;
	};
	static const std::vector<std::pair<std::string, int>> CAR_PARTS = { { "body", 0 }, { "shadow", 3 }, { "rear_wheels", 6 },
		{ "rear_hubs", 9 }, { "front_left", 5 }, { "front_left_hub", 8 }, { "front_right", 4 }, { "front_right_hub", 7 } };
	static const std::vector<std::pair<std::string, int>> LOD_PARTS = { { "lod1", 1 }, { "lod2", 2 } };
	std::map<int, std::vector<Poly>> pending;
	Dictionary out;
	for (auto &pg : (lods ? LOD_PARTS : CAR_PARTS)) {
		const std::string &part = pg.first;
		if (wheels_only && (part == "body" || part == "shadow")) continue;
		if (has_keep && part != "body") continue;
		int sec = pg.second;
		if (sec >= int(n)) continue;
		std::vector<Poly> polys;
		if (pending.count(sec)) {
			polys = pending[sec];
			pending.erase(sec);
		} else if ((sec == 4 || sec == 5 || sec == 6) && !original) {
			std::vector<Disc> discs;
			std::vector<Poly> both = read(uint32_t(sec));
			std::vector<Poly> hubs = read(uint32_t(sec + 3));
			both.insert(both.end(), hubs.begin(), hubs.end());
			both = round_tyres(both, tex, &discs, segments);
			std::vector<Poly> mine, rest;
			for (auto &q : both) (q.sec == sec ? mine : rest).push_back(q);
			polys = mine;
			pending[sec + 3] = fit_hubs(rest, discs);
		} else {
			polys = read(uint32_t(sec));
		}
		Surfaces surfaces;
		auto add = [&](const std::string &name, const MV &v) {
			auto it = std::find_if(surfaces.begin(), surfaces.end(), [&](auto &e) { return e.first == name; });
			if (it == surfaces.end()) {
				surfaces.push_back({ name, { v } });
			} else {
				it->second.push_back(v);
			}
		};
		for (auto &q : polys) {
			static const std::vector<int> QUAD = { 0, 1, 2, 1, 3, 2 };
			const std::vector<int> &order = q.order.empty() ? QUAD : q.order;
			for (int j : order) {
				MV v;
				v.p[0] = float(q.p[j][0]);
				v.p[1] = float(-q.p[j][1]);
				v.p[2] = float(-q.p[j][2]);
				v.n[0] = float(q.n[j][0] / 4096);
				v.n[1] = float(-q.n[j][1] / 4096);
				v.n[2] = float(-q.n[j][2] / 4096);
				v.uv[0] = float(q.uv[j][0] / 256);
				v.uv[1] = float(q.uv[j][1] / 256);
				v.c[0] = uint8_t(q.rgb[0]);
				v.c[1] = uint8_t(q.rgb[1]);
				v.c[2] = uint8_t(q.rgb[2]);
				v.c[3] = uint8_t(q.bias & 0xff);
				add(q.m + (q.role.empty() ? "" : "@" + q.role), v);
				if (q.env) add(std::string((q.env & 2) ? "envc_" : "env_") + q.m, v);
			}
		}
		if (!surfaces.empty()) out[String((has_keep ? std::string("decal") : part).c_str())] = write_mesh(surfaces, true);
	}
	return out;
}

PackedByteArray R4Car::conform_decal(const PackedByteArray &decal, const PackedByteArray &body) {
	bool dn = false, bn = false;
	Surfaces dec = read_mesh(decal, dn), bod = read_mesh(body, bn);
	std::vector<MV> verts;
	std::set<std::vector<double>> env;
	auto r3 = [](double c) { return std::nearbyint(c * 1000.0) / 1000.0; };
	auto key = [&](const float *a, const float *b, const float *c) {
		std::vector<std::array<double, 3>> pts = { { r3(a[0]), r3(a[1]), r3(a[2]) }, { r3(b[0]), r3(b[1]), r3(b[2]) },
			{ r3(c[0]), r3(c[1]), r3(c[2]) } };
		std::sort(pts.begin(), pts.end());
		std::vector<double> k;
		for (auto &p : pts) k.insert(k.end(), p.begin(), p.end());
		return k;
	};
	for (auto &s : bod) {
		if (s.first.rfind("env", 0) == 0) {
			for (size_t i = 0; i + 2 < s.second.size(); i += 3) env.insert(key(s.second[i].p, s.second[i + 1].p, s.second[i + 2].p));
		} else {
			verts.insert(verts.end(), s.second.begin(), s.second.end());
		}
	}
	size_t nt = verts.size() / 3;
	std::vector<V3> T0(nt), E1(nt), E2(nt);
	std::vector<std::array<V3, 3>> TN(nt);
	std::vector<bool> on_env(nt);
	for (size_t i = 0; i < nt; i++) {
		const MV &a = verts[3 * i], &b = verts[3 * i + 1], &c = verts[3 * i + 2];
		T0[i] = V3{ a.p[0], a.p[1], a.p[2] };
		E1[i] = V3{ double(b.p[0]) - a.p[0], double(b.p[1]) - a.p[1], double(b.p[2]) - a.p[2] };
		E2[i] = V3{ double(c.p[0]) - a.p[0], double(c.p[1]) - a.p[1], double(c.p[2]) - a.p[2] };
		for (int j = 0; j < 3; j++) TN[i][j] = V3{ verts[3 * i + j].n[0], verts[3 * i + j].n[1], verts[3 * i + j].n[2] };
		on_env[i] = env.count(key(a.p, b.p, c.p)) > 0;
	}
	auto cross = [](const V3 &a, const V3 &b) { return V3{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] }; };
	auto dot = [](const V3 &a, const V3 &b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; };
	struct Hit {
		double t;
		bool has_n;
		V3 n;
		bool paint;
	};
	auto surface = [&](const V3 &p, const V3 &dir) -> std::optional<Hit> {
		long best = -1;
		double bt = 0, bu = 0, bv = 0;
		for (size_t i = 0; i < nt; i++) {
			V3 h = cross(dir, E2[i]);
			double a = dot(E1[i], h);
			if (!(std::fabs(a) > 1e-9)) continue;
			double f = 1.0 / a;
			V3 s{ p[0] - T0[i][0], p[1] - T0[i][1], p[2] - T0[i][2] };
			double u = f * dot(s, h);
			V3 qv = cross(s, E1[i]);
			double v = f * dot(qv, dir);
			double t = f * dot(E2[i], qv);
			if (u >= 0 && v >= 0 && u + v <= 1 && std::fabs(t) < DECAL_REACH) {
				if (best < 0 || t > bt) {
					best = long(i);
					bt = t;
					bu = u;
					bv = v;
				}
			}
		}
		if (best < 0) return std::nullopt;
		const auto &tn = TN[size_t(best)];
		V3 n{ tn[0][0] * (1 - bu - bv) + tn[1][0] * bu + tn[2][0] * bv, tn[0][1] * (1 - bu - bv) + tn[1][1] * bu + tn[2][1] * bv,
			tn[0][2] * (1 - bu - bv) + tn[1][2] * bu + tn[2][2] * bv };
		double ln = std::sqrt(dot(n, n));
		Hit h{ bt, ln > 1e-6, ln > 1e-6 ? V3{ n[0] / ln, n[1] / ln, n[2] / ln } : V3{ 0, 0, 0 }, bool(on_env[size_t(best)]) };
		return h;
	};
	Surfaces out;
	for (auto &sm : dec) {
		const auto &vs = sm.second;
		size_t nq = vs.size() / 6;
		std::vector<size_t> group(nq);
		for (size_t i = 0; i < nq; i++) group[i] = i;
		auto find = [&](size_t i) {
			while (group[i] != i) i = group[i];
			return i;
		};
		auto close = [](const float *a, const float *b) {
			for (int c = 0; c < 3; c++)
				if (std::fabs(double(a[c]) - double(b[c])) > 1e-3 + 1e-5 * std::fabs(double(b[c]))) return false;
			return true;
		};
		for (size_t i = 0; i < nq; i++)
			for (size_t j = i + 1; j < nq; j++) {
				bool any = false;
				for (int a = 0; a < 6 && !any; a++)
					for (int b = 0; b < 6 && !any; b++) any = close(vs[i * 6 + a].p, vs[j * 6 + b].p);
				if (any) group[find(j)] = find(i);
			}
		std::vector<std::pair<size_t, std::vector<size_t>>> slots;
		for (size_t i = 0; i < nq; i++) {
			size_t r = find(i);
			auto it = std::find_if(slots.begin(), slots.end(), [&](auto &e) { return e.first == r; });
			if (it == slots.end()) {
				slots.push_back({ r, { i } });
			} else {
				it->second.push_back(i);
			}
		}
		for (size_t si = 0; si < slots.size(); si++) {
			std::vector<MV> pieces;
			int paint[2] = { 0, 0 };
			for (size_t q : slots[si].second) {
				const MV *tri = &vs[q * 6];
				const MV *corner[4] = { &tri[0], &tri[1], &tri[2], &tri[4] };
				V3 P[4];
				V2 UV[4];
				for (int c = 0; c < 4; c++) {
					P[c] = V3{ corner[c]->p[0], corner[c]->p[1], corner[c]->p[2] };
					UV[c] = V2{ corner[c]->uv[0], corner[c]->uv[1] };
				}
				V3 nn = cross(V3{ P[1][0] - P[0][0], P[1][1] - P[0][1], P[1][2] - P[0][2] }, V3{ P[2][0] - P[0][0], P[2][1] - P[0][1], P[2][2] - P[0][2] });
				double ln = std::sqrt(dot(nn, nn));
				nn = V3{ nn[0] / ln, nn[1] / ln, nn[2] / ln };
				V3 centre{ 0, 0, 0 };
				for (int c = 0; c < 4; c++)
					for (int k = 0; k < 3; k++) centre[k] += P[c][k] / 4;
				int axis = 0;
				for (int k = 1; k < 3; k++)
					if (std::fabs(nn[k]) > std::fabs(nn[axis])) axis = k;
				if (nn[axis] * centre[axis] < 0) nn = V3{ -nn[0], -nn[1], -nn[2] };
				const int g = DECAL_GRID;
				struct G {
					V3 p;
					V2 uv;
					bool has_n;
					V3 n;
				};
				std::vector<G> grid(size_t((g + 1) * (g + 1)));
				for (int i = 0; i <= g; i++)
					for (int j = 0; j <= g; j++) {
						double a = double(i) / g, b = double(j) / g;
						double w0 = (1 - a) * (1 - b), w1 = a * (1 - b), w2 = (1 - a) * b, w3 = a * b;
						V3 p{ w0 * P[0][0] + w1 * P[1][0] + w2 * P[2][0] + w3 * P[3][0], w0 * P[0][1] + w1 * P[1][1] + w2 * P[2][1] + w3 * P[3][1],
							w0 * P[0][2] + w1 * P[1][2] + w2 * P[2][2] + w3 * P[3][2] };
						V2 uv{ w0 * UV[0][0] + w1 * UV[1][0] + w2 * UV[2][0] + w3 * UV[3][0], w0 * UV[0][1] + w1 * UV[1][1] + w2 * UV[2][1] + w3 * UV[3][1] };
						auto hit = surface(p, nn);
						G e{ p, uv, false, V3{ 0, 0, 0 } };
						if (hit) {
							double s = hit->t + DECAL_LIFT;
							e.p = V3{ p[0] + nn[0] * s, p[1] + nn[1] * s, p[2] + nn[2] * s };
							e.has_n = hit->has_n;
							e.n = hit->n;
							paint[hit->paint ? 0 : 1]++;
						}
						grid[size_t(i * (g + 1) + j)] = e;
					}
				const MV &base = *corner[0];
				static const int DD[6][2] = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 0 }, { 1, 1 }, { 0, 1 } };
				for (int i = 0; i < g; i++)
					for (int j = 0; j < g; j++)
						for (auto &dd : DD) {
							const G &e = grid[size_t((i + dd[0]) * (g + 1) + j + dd[1])];
							MV v;
							for (int k = 0; k < 3; k++) v.p[k] = float(e.p[k]);
							for (int k = 0; k < 3; k++) v.n[k] = e.has_n ? float(e.n[k]) : base.n[k];
							v.uv[0] = float(e.uv[0]);
							v.uv[1] = float(e.uv[1]);
							std::memcpy(v.c, base.c, 4);
							pieces.push_back(v);
						}
			}
			out.push_back({ sm.first + "@slot" + std::to_string(si) + (paint[0] > paint[1] ? ":env" : ""), pieces });
		}
	}
	return write_mesh(out, dn);
}

Array R4Car::paint_use(const PackedByteArray &db, const PackedByteArray &page) {
	std::vector<std::array<int64_t, 16>> use(20);
	for (auto &u : use) u.fill(0);
	const uint8_t *d = db.ptr();
	uint32_t n = u32(d), vo = u32(d + 4);
	std::vector<uint32_t> secs;
	for (uint32_t i = 0; i < n; i++) secs.push_back(u32(d + 12 + 4 * i));
	secs.push_back(vo);
	for (uint32_t s = 0; s < n; s++) {
		size_t o = secs[s], end = secs[s + 1] - 4;
		while (o < end) {
			int t = u16(d + o), cnt = u16(d + o + 2);
			o += 4;
			for (int k = 0; k < cnt; k++) {
				if (t == 3) {
					int clut = u16(d + o + 18);
					int row = (clut >> 6) - 216;
					if ((clut & 3) * 16 == 48 && row >= 0 && row < 20) {
						int us[4] = { d[o + 16], d[o + 20], d[o + 24], d[o + 26] }, vs[4] = { d[o + 17], d[o + 21], d[o + 25], d[o + 27] };
						int u0 = *std::min_element(us, us + 4), u1 = *std::max_element(us, us + 4);
						int v0 = *std::min_element(vs, vs + 4), v1 = *std::max_element(vs, vs + 4);
						for (int y = v0; y <= v1; y++)
							for (int x = u0; x <= u1; x++) use[size_t(row)][size_t(page_index(page, x, y))]++;
					}
					o += 32;
				} else {
					o += 24;
				}
			}
		}
	}
	Array out;
	for (auto &u : use) {
		Array r;
		for (auto v : u) r.push_back(v);
		out.push_back(r);
	}
	return out;
}
