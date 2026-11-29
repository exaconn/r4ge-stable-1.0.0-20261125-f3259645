// R4CarCore: the car state block and its physics (scripts/car_physics.gd, rival_car.gd: CarPhysics / RivalCar extend
// it). The fields (native/car_fields.txt, tools/gen_car_core.py) are the GDScript's, as properties of the same names;
// the methods those of car_physics.gd, line for line. What the physics asks outside itself (the pad's vibration, the
// Jog Con's force) goes to the GDScript's _rumble / _force (CarPhysics).
#pragma once
#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/vector3i.hpp>
#include <array>
#include <vector>

#include "r4_math.h"
#include "r4_path.h"

namespace godot {

class R4AiCore;

class R4CarCore : public RefCounted {
	GDCLASS(R4CarCore, RefCounted)

protected:
	static void _bind_methods();
	static void _bind_fields();
	void _init_fields();
	void _snap_fields(PackedInt64Array &o) const;
	void _restore_fields(const int64_t *r, int64_t &k);

public:
	typedef r4::I I;

	template <size_t N>
	static PackedInt32Array to_packed(const std::array<r4::i32, N> &a) {
		PackedInt32Array p;
		p.resize(N);
		int32_t *w = p.ptrw();
		for (size_t i = 0; i < N; i++) w[i] = a[i].v;
		return p;
	}
	static PackedInt32Array to_packed(const std::vector<r4::i32> &a) {
		PackedInt32Array p;
		p.resize(a.size());
		int32_t *w = p.ptrw();
		for (size_t i = 0; i < a.size(); i++) w[i] = a[i].v;
		return p;
	}
	template <size_t N>
	static void from_packed(std::array<r4::i32, N> &a, const PackedInt32Array &p) {
		const int32_t *r = p.ptr();
		size_t n = (size_t)p.size();
		for (size_t i = 0; i < N; i++) a[i].v = i < n ? r[i] : 0;
	}
	static void from_packed(std::vector<r4::i32> &a, const PackedInt32Array &p) {
		const int32_t *r = p.ptr();
		a.resize(p.size());
		for (size_t i = 0; i < a.size(); i++) a[i].v = r[i];
	}
	static Vector3i to_v3i(const r4::V3 &v) { return Vector3i(v.x.v, v.y.v, v.z.v); }
	static r4::V3 from_v3i(const Vector3i &v) { return r4::V3(v.x, v.y, v.z); }

#include "r4_car_core_fields.gen.h"

	// --- the fields not of a plain type -------------------------------------------------------------------------
	std::vector<std::vector<r4::i32>> gears;   // 0x20c: 7 x 30 s16 gear records (word 0 = runtime ratio)
	std::array<r4::V3, 4> corner;              // 0x88 + 16*i (x, wheel y, z)
	Array sfx;                                 // FUN_8004f520 calls of this frame: [id, volume, pan]
	Ref<RandomNumberGenerator> rng;
	Ref<RandomNumberGenerator> _rev_rng;
	Ref<R4Path> npath;                         // the course path (CoursePath.native)
	R4AiCore *ai_core = nullptr;               // a rival's AI context (RivalAI), not counted
	static int64_t contacts;                   // car-to-car contacts (debug)

	Array get_gears() const;
	void set_gears(const Array &p);
	Array get_corner() const;
	void set_corner(const Array &p);
	Array get_sfx() const { return sfx; }
	void set_sfx(const Array &p) { sfx = p; }
	Ref<RandomNumberGenerator> get_rng() const { return rng; }
	void set_rng(const Ref<RandomNumberGenerator> &p) { rng = p; }
	Ref<RandomNumberGenerator> get_rev_rng() const { return _rev_rng; }
	void set_rev_rng(const Ref<RandomNumberGenerator> &p) { _rev_rng = p; }
	Ref<R4Path> get_npath() const { return npath; }
	void set_npath(const Ref<R4Path> &p) { npath = p; }
	static int64_t get_contacts() { return contacts; }
	static void set_contacts(int64_t v) { contacts = v; }

	R4CarCore();

	// the whole state in one array and back (RaceReplay.save / start): the fields, the gears, the corners, the
	// generators' states
	PackedInt64Array snapshot() const;
	void restore(const PackedInt64Array &p);

	// --- car_physics.gd -----------------------------------------------------------------------------------------
	bool is_player() const { return (flags & 0x10) != 0; }
	void _init_drivetrain();
	void _init_chassis(int64_t grid_slot);
	I _initial_segment(I px, I pz, I start, I tries);
	void _init_race_dist();
	int64_t progress() const { return race_dist + seg_remain; }
	int64_t kmh() const { return (speed * 0xa0) / 0x490; }
	void start_launch();
	void step();
	void drive();
	void phase(int64_t ph);
	void after_phases();
	bool _facing_backward();
	void gearbox();
	void steer_input();
	void engine();
	static I _edge(I state, I v);
	void grip();
	void _skid(I on, I pitch_v, I vol);
	void _start_drift(I d);
	void steer_follow();
	int64_t line_target();
	void drift();
	void start_spin();
	void p0_wheel_spin();
	void p1_suspension();
	void p2_bounce();
	void p3_integrate();
	void p4_track();
	void p5_corners();
	void p6_walls();
	void _wall_response();
	void _bounce(I w);
	void _surface_loss();
	void shake(int64_t kind);
	void p8_shake();
	void p9_heights();
	void p10_attitude();
	bool _jump_check(int i);
	void push(int64_t x, int64_t z);
	static void collide(R4CarCore *a, const std::vector<R4CarCore *> &cars);
	static void collide_v(Object *a, const Array &cars);

	// --- rival_car.gd (r4_rival.cpp) -------------------------------------------------------------------------
	struct Proj {
		I along, lat, remain;
	};
	static I _sx12(I v) {
		v &= 0xfff;
		return (v & 0x800) ? v - 0x1000 : v;
	}
	static I _s32(const std::vector<r4::i32> &r, int i) { return ((I)r[i] & 0xffff) | ((I)r[i + 1] << 16); }
	void _set_ai(Object *ctx);
	Proj _project(I dx, I dz, I s);
	void project_position();
	I _line_dir(I s, I m);
	I line_dir_of(I s, I m);
	I _curvature(I m, I *out);
	I _turn_rate();
	void grid_rev(int64_t state_now);
	void rubber();
	void line_lateral();
	void overtake();
	r4::V3 _lane_point(I a, I b, I l, I frac);
	void target_point();
	void steer_and_throttle();
	void engine_note();
	static void _curve_set(std::array<r4::i32, 6> &c, I a, I n, I b);
	static I _curve_eval(const std::array<r4::i32, 6> &c, I t);
	void _start_slide();
	void slide();
	void integrate_speed();
	void wall_recover();
	static void _bind_rival();

	void _rumble(I kind, I p);
	void _force(I lock);
	void _sfx(I id, I vol, I pan);
};

} // namespace godot
