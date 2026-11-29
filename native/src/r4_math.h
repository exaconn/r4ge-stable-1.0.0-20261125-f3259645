// The fixed-point helpers of scripts/r4.gd (and RivalAI.atan_ai), with GDScript's integer semantics: every value an
// int64 (wrapping: -fwrapv), divisions truncating, shifts arithmetic. The values stored in a PackedInt32Array or a
// Vector3i are 32-bit: i32 keeps that wrap (a store truncates, a read gives an int64).
#pragma once
#include <cstdint>
#include <vector>

namespace r4 {

typedef int64_t I;

struct i32 {
	int32_t v = 0;
	i32() = default;
	i32(I x) : v((int32_t)x) {}
	operator I() const { return v; }
	i32 &operator=(I x) { v = (int32_t)x; return *this; }
	i32 &operator+=(I x) { v = (int32_t)(v + x); return *this; }
	i32 &operator-=(I x) { v = (int32_t)(v - x); return *this; }
	i32 &operator^=(I x) { v = (int32_t)(v ^ x); return *this; }
	i32 &operator|=(I x) { v = (int32_t)(v | x); return *this; }
	i32 &operator&=(I x) { v = (int32_t)(v & x); return *this; }
};

// Vector3i: three 32-bit components
struct V3 {
	i32 x, y, z;
	V3() = default;
	V3(I a, I b, I c) : x(a), y(b), z(c) {}
};

extern std::vector<int32_t> sin_q;
extern std::vector<int32_t> atan_t;
extern std::vector<int32_t> atan_ai_t;

// GDScript's integer division and modulo by zero raise an error; here they give 0 (the port never divides by zero)
inline I dv(I a, I b) { return b == 0 ? 0 : a / b; }
inline I md(I a, I b) { return b == 0 ? 0 : a % b; }
inline I mini(I a, I b) { return a < b ? a : b; }
inline I maxi(I a, I b) { return a > b ? a : b; }
inline I absi(I a) { return a < 0 ? -a : a; }
inline I clampi(I v, I lo, I hi) { return v < lo ? lo : (v > hi ? hi : v); }

inline I sin_pos(I a) {
	if (a < 0x801) {
		if (a < 0x401) return sin_q[a];
		return sin_q[0x800 - a];
	}
	if (a < 0xc01) return -(I)sin_q[a - 0x800];
	return -(I)sin_q[0x1000 - a];
}

inline I sin_(I a) {
	if (a < 0) return -sin_pos(-a & 0xfff);
	return sin_pos(a & 0xfff);
}

inline I cos_(I a) {
	if (a < 0) a = -a;
	a &= 0xfff;
	if (a < 0x801) {
		if (a < 0x401) return sin_q[0x400 - a];
		return -(I)sin_q[a - 0x400];
	}
	if (a < 0xc01) return -(I)sin_q[0xc00 - a];
	return sin_q[a - 0xc00];
}

inline I atan2_(I x, I y) {
	if (x == 0) {
		if (y == 0) return 0;
		return y > 0 ? 0x400 : -0x400;
	}
	if (x < 0) {
		I ax = -x;
		if (y < 0) {
			I ay = -y;
			if (ay <= ax) return atan_t[(ay * 1024) / ax] + 0x800;
			return 0xc00 - atan_t[(ax * 1024) / ay];
		}
		if (ax < y) return atan_t[(ax * 1024) / y] + 0x400;
		return 0x800 - atan_t[(y * 1024) / ax];
	}
	if (y < 0) {
		I ay = -y;
		if (x < ay) return atan_t[(x * 1024) / ay] - 0x400;
		return -(I)atan_t[(ay * 1024) / x];
	}
	if (x < y) return 0x400 - atan_t[(x * 1024) / y];
	return atan_t[(y * 1024) / x];
}

inline I angdiff(I a, I b) {
	a &= 0xfff;
	b &= 0xfff;
	bool lt = a < b;
	I d = lt ? (b - a) : (a - b);
	if (d > 0x800) {
		d = 0x1000 - d;
		lt = !lt;
	}
	return lt ? d : -d;
}

inline I angdist(I a, I b) {
	a &= 0xfff;
	b &= 0xfff;
	I d = a < b ? (b - a) : (a - b);
	if (d > 0x800) d = 0x1000 - d;
	return d;
}

inline I anglerp(I a, I b, I t) {
	a &= 0xfff;
	b &= 0xfff;
	if (b < a) {
		if (a - b >= 0x801) b += 0x1000;
	} else if (b - a >= 0x801) {
		a += 0x1000;
	}
	return ((a * (0x400 - t) + b * t) >> 10) & 0xfff;
}

inline I tsr(I x, I n) {
	if (x < 0) x += ((I)1 << n) - 1;
	return x >> n;
}

inline I s16(I x) {
	x &= 0xffff;
	return (x & 0x8000) ? x - 0x10000 : x;
}

inline I sat(I v) { return clampi(v, -0x8000, 0x7fff); }

struct M3 {
	I m[9];
	I operator[](int i) const { return m[i]; }
};

inline V3 mvmva(const M3 &m, I vx, I vy, I vz) {
	return V3(sat((m[0] * vx + m[1] * vy + m[2] * vz) >> 12), sat((m[3] * vx + m[4] * vy + m[5] * vz) >> 12),
			sat((m[6] * vx + m[7] * vy + m[8] * vz) >> 12));
}

// The R4 functions return a PackedInt32Array: the elements are 32-bit
inline I w32(I v) { return (int32_t)v; }

inline M3 rot_y(I a) {
	I s = sin_(a), c = cos_(a);
	return M3{ { c, 0, -s, 0, 4096, 0, s, 0, c } };
}

inline M3 mul_rx(const M3 &m, I a) {
	I s = sin_(a), c = cos_(a);
	return M3{ { m[0], w32((m[1] * c + m[2] * s) >> 12), w32((m[2] * c - m[1] * s) >> 12),
			m[3], w32((m[4] * c + m[5] * s) >> 12), w32((m[5] * c - m[4] * s) >> 12),
			m[6], w32((m[7] * c + m[8] * s) >> 12), w32((m[8] * c - m[7] * s) >> 12) } };
}

inline M3 mul_rz(const M3 &m, I a) {
	I s = sin_(a), c = cos_(a);
	return M3{ { w32((m[0] * c + m[1] * s) >> 12), w32((m[1] * c - m[0] * s) >> 12), m[2],
			w32((m[3] * c + m[4] * s) >> 12), w32((m[4] * c - m[3] * s) >> 12), m[5],
			w32((m[6] * c + m[7] * s) >> 12), w32((m[7] * c - m[6] * s) >> 12), m[8] } };
}

inline I nclip(I ax, I ay, I bx, I by, I cx, I cy) {
	return ax * by + bx * cy + cx * ay - ax * cy - bx * ay - cx * by;
}

// RivalAI.atan_ai (FUN_800926b0)
inline I atan_ai(I p1, I p2) {
	bool n2 = p2 < 0;
	if (n2) p2 = -p2;
	bool n1 = p1 < 0;
	if (n1) p1 = -p1;
	if (p2 == 0 && p1 == 0) return 0;
	I r = 0;
	if (p1 < p2) {
		I i = (p1 & 0x7fe00000) == 0 ? (p1 << 10) / p2 : p1 / maxi(p2 >> 10, 1);
		r = atan_ai_t[clampi(i, 0, 1024)];
	} else {
		I i = (p2 & 0x7fe00000) == 0 ? (p2 << 10) / p1 : p2 / maxi(p1 >> 10, 1);
		r = 0x400 - atan_ai_t[clampi(i, 0, 1024)];
	}
	if (n2) r = 0x800 - r;
	if (n1) r = -r;
	return r;
}

} // namespace r4
