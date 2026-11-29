// scripts/rival_ai.gd in C++, line for line (its comments there).
#include "r4_ai_core.h"
#include "r4_car_core.h"
#include <godot_cpp/core/class_db.hpp>

using namespace godot;
using namespace r4;

static void to_cars(const Array &a, std::vector<R4CarCore *> &v) {
	v.clear();
	for (int64_t i = 0; i < a.size(); i++) {
		v.push_back(Object::cast_to<R4CarCore>((Object *)a[i]));
	}
}

void R4AiCore::sync() {
	to_cars(cars, v_cars);
	to_cars(players, v_players);
	to_cars(rivals, v_rivals);
}

Array R4AiCore::get_line() const {
	Array a;
	for (const std::pair<I, I> &l : line) {
		Array e;
		e.append(l.first);
		e.append(l.second);
		a.append(e);
	}
	return a;
}

void R4AiCore::set_line(const Array &p) {
	line.clear();
	for (int64_t i = 0; i < p.size(); i++) {
		Array l = p[i];
		// (Vector2i(l[0], l[1]) in the GDScript: the JSON's floats truncated)
		line.push_back({ (int64_t)l[0], (int64_t)l[1] });
	}
	dirs[0].clear();
	dirs[1].clear();
}

PackedInt32Array R4AiCore::get_rubber() const {
	return R4CarCore::to_packed(rubber);
}

void R4AiCore::set_rubber(const PackedInt32Array &p) {
	R4CarCore::from_packed(rubber, p);
}

PackedInt32Array R4AiCore::get_overtake_t() const {
	return R4CarCore::to_packed(overtake_t);
}

void R4AiCore::set_overtake_t(const PackedInt32Array &p) {
	R4CarCore::from_packed(overtake_t, p);
}

Array R4AiCore::get_order() const {
	Array a;
	for (const Entry &e : order) {
		Array x;
		x.append(e.idx);
		x.append(e.prog);
		x.append((Object *)e.car);
		a.append(x);
	}
	return a;
}

// FUN_8004c76c for every segment
const std::vector<R4AiCore::I> &R4AiCore::line_dirs(R4CarCore *r, bool on_line) {
	int k = on_line ? 1 : 0;
	if (dirs[k].empty()) {
		I n = r->npath->n;
		dirs[k].resize(n);
		for (I s = 0; s < n; s++) {
			dirs[k][s] = w32(r->line_dir_of(s, on_line ? 0 : 10));
		}
	}
	return dirs[k];
}

R4AiCore::I R4AiCore::_along(R4CarCore *c) {
	I a = ((0x400 - c->vdir) - c->npath->heading(c->seg)) & 0xfff;
	return -tsr(sin_(a) * c->speed, 12);
}

// FUN_80049f80
void R4AiCore::_prepare() {
	for (R4CarCore *r : v_rivals) {
		r->along_speed = _along(r);
	}
	player_along = _along(player.ptr());
	order.clear();
	for (size_t i = 0; i < v_cars.size(); i++) {
		R4CarCore *c = v_cars[i];
		if (ghost) {
			bool is_p = false;
			for (R4CarCore *p : v_players) {
				is_p = is_p || p == c;
			}
			if (is_p) {
				continue;
			}
		}
		Entry e{ (I)i - (ghost ? 1 : 0), c->race_dist + c->seg_remain, c };
		size_t k = order.size();
		while (k > 0 && order[k - 1].prog < e.prog) {
			k -= 1;
		}
		order.insert(order.begin() + k, e);
	}
}

// FUN_8004a488
void R4AiCore::update(int64_t race_state) {
	sync();
	_prepare();
	R4CarCore *pl = player.ptr();
	for (R4CarCore *r : v_rivals) {
		if (r->flags <= 0) {
			continue;
		}
		gap = (pl->race_dist + pl->seg_remain) - (r->race_dist + r->seg_remain);
		if (race_state < 2) {
			r->grid_rev(race_state);
			continue;
		}
		r->rubber();
		r->line_lateral();
		r->overtake();
		r->target_point();
		r->steer_and_throttle();
		r->slide();
		r->integrate_speed();
	}
}

// FUN_8004a78c
void R4AiCore::after_phases() {
	sync();
	for (R4CarCore *r : v_rivals) {
		r->wall_recover();
	}
}

// FUN_80049870
R4AiCore::I R4AiCore::factor(R4CarCore *r) {
	I f = 0;
	if (gap >= rubber[0]) {
		int k = 1;
		while (k < 7 && gap >= rubber[k * 2]) {
			k += 1;
		}
		if (k < 7) {
			I g0 = rubber[(k - 1) * 2];
			I w0 = rubber[(k - 1) * 2 + 1];
			I g1 = rubber[k * 2];
			I w1 = rubber[k * 2 + 1];
			f = w1 + dv((w1 - w0) * (gap - g1), g1 - g0);
			if (k < 4) {
				I v = clampi(r->along_speed - player_along, 0, maxi(r->speed, 0));
				if (r->speed > 0) {
					v = (v << 10) / r->speed;
				}
				if (v > 0xff) {
					f = tsr(f * (0x400 - ((v - 0x100) * 4) / 3), 10);
				}
				if (r->ramp_t > 0 && r->ramp_frames != 0) {
					f = tsr(f * (0x400 - (r->ramp_t << 10) / absi(r->ramp_frames)), 10);
				}
			} else {
				f += 0x800;
			}
		}
		if (order.size() > 1 && order[0].idx == 0 && order[1].idx == r->index && rubber[4] < gap) {
			f = 0xc00;
		}
	}
	return f;
}

// FUN_80049d78's rubber band
R4AiCore::I R4AiCore::rubber_blend(R4CarCore *r) {
	if (v_players.size() < 2) {
		I fac = factor(r);
		blend(r, fac);
		return fac;
	}
	struct Res {
		I vmax;
		std::array<i32, 6> acc, sh;
		I cap, fall;
	};
	std::vector<Res> res;
	I f = 0;
	for (R4CarCore *p : v_players) {
		gap = (p->race_dist + p->seg_remain) - (r->race_dist + r->seg_remain);
		player_along = _along(p);
		f = factor(r);
		blend(r, f);
		res.push_back({ r->ai_vmax, r->gear_accel, r->shift, r->turn_cap, r->turn_fall });
	}
	const Res &a = res[0];
	const Res &b = res[1];
	if (res.size() > 2) {
		I n = res.size();
		I vmax = 0;
		I acc[6] = { 0, 0, 0, 0, 0, 0 };
		I sh[6] = { 0, 0, 0, 0, 0, 0 };
		I cap = 0;
		I fall = 0;
		for (const Res &e : res) {
			vmax += e.vmax;
			for (int k = 0; k < 6; k++) {
				acc[k] += e.acc[k];
				sh[k] += e.sh[k];
			}
			cap += e.cap;
			fall += e.fall;
		}
		r->ai_vmax = vmax / n;
		for (int k = 0; k < 6; k++) {
			r->gear_accel[k] = acc[k] / n;
			r->shift[k] = sh[k] / n;
		}
		r->turn_cap = cap / n;
		r->turn_fall = fall / n;
	} else {
		r->ai_vmax = (a.vmax + b.vmax) / 2;
		for (int k = 0; k < 6; k++) {
			r->gear_accel[k] = ((I)a.acc[k] + b.acc[k]) >> 1;
			r->shift[k] = ((I)a.sh[k] + b.sh[k]) >> 1;
		}
		r->turn_cap = (a.cap + b.cap) / 2;
		r->turn_fall = (a.fall + b.fall) / 2;
	}
	R4CarCore *pl = player.ptr();
	gap = (pl->race_dist + pl->seg_remain) - (r->race_dist + r->seg_remain);
	player_along = _along(pl);
	return f;
}

// FUN_80049540
void R4AiCore::blend(R4CarCore *r, I f) {
	I t = f < 0x401 ? tsr(f * r->ramp_gain, 10) : f - 0x800;
	const std::vector<i32> &a = r->rec;
	const std::vector<i32> &b = r->tmpl;
	I top_a = R4CarCore::_s32(a, 0);
	r->ai_vmax = (tsr((R4CarCore::_s32(b, 0) - top_a) * t, 10) + top_a) << 8;
	for (int k = 0; k < 6; k++) {
		r->gear_accel[k] = (tsr(((I)b[4 + k] - a[4 + k]) * t, 10) + a[4 + k]) * 4;
		r->shift[k] = a[10 + k] + tsr(((I)b[10 + k] - a[10 + k]) * t, 10);
	}
	r->turn_cap = a[16] + tsr(((I)b[16] - a[16]) * t, 10);
	r->turn_fall = a[17] + tsr(((I)b[17] - a[17]) * t, 10);
}

// FUN_80046cb4
R4AiCore::I R4AiCore::nearest_ahead(R4CarCore *r) {
	I lap = r->npath->lap_length;
	I win = (r->speed + 1) * 0x10;
	I me = r->index - (ghost ? 1 : 0);
	I n = order.size();
	I pos = me;
	for (I k = 0; k < n; k++) {
		if (order[k].idx == me) {
			pos = k;
			break;
		}
	}
	pos = clampi(pos, 0, n - 1);
	I ret = -1;
	for (I k = 0; k < n; k++) {
		if (k == pos) {
			continue;
		}
		I rank = order[k].idx;
		if (rank < 0 || rank >= n) {
			continue;
		}
		I d = order[rank].prog - order[pos].prog;
		d = d - dv(d, lap) * lap;
		if (lap / 2 <= d) {
			d -= lap;
		}
		if (d < (-lap) / 2) {
			d += lap;
		}
		if (0 < d && d < win) {
			near_gap = d;
			win = d;
			ret = rank;
		}
	}
	return ret;
}

// FUN_80046e2c
R4AiCore::I R4AiCore::decide(R4CarCore *r, I idx) {
	R4CarCore *o = order[clampi(idx, 0, (I)order.size() - 1)].car;
	I a = sin_(((0x400 - o->vdir) - o->npath->heading(o->seg)) & 0xfff) * o->speed;
	I g = mini(near_gap / 100, 0xf);
	I v = (I)overtake_t[g] + overtake_t[g + 0x10];
	I rel = ((r->along_speed + tsr(a, 12)) * 0xa0) / 0x490;
	if (rel < 1) {
		v -= 8;
	} else {
		v += overtake_t[mini(rel, 0x4f) / 5 + 0x20];
	}
	I out[3] = { 0, 0, 0 };
	r->curv_main = r->_curvature(0, out);
	r->curv_max = out[0];
	r->curv_neg = out[1];
	r->curv_pos = out[2];
	I o2[3] = { 0, 0, 0 };
	r->curv_lane = r->_curvature(10, o2);
	r->turn_rate = r->_turn_rate();
	if (v > 0 && (r->turn_rate << 12) < r->curv_lane) {
		v = 0;
	}
	return v;
}

// FUN_800382ac
void R4AiCore::step_cars(int64_t race_state) {
	sync();
	const std::vector<R4CarCore *> moving = ghost ? v_rivals : v_cars;
	if (!ghost) {
		for (R4CarCore *p : v_players) {
			p->drive();
		}
	}
	update(race_state);
	for (int ph = 0; ph < 7; ph++) {
		for (R4CarCore *c : moving) {
			c->phase(ph);
		}
	}
	for (R4CarCore *c : moving) {
		c->after_phases();
	}
	for (R4CarCore *c : moving) {
		R4CarCore::collide(c, moving);
	}
	for (int ph = 8; ph < 11; ph++) {
		for (R4CarCore *c : moving) {
			c->phase(ph);
		}
	}
	after_phases();
}

void R4AiCore::_bind_methods() {
#define R4_PROP(type, name, getter, setter) \
	ClassDB::bind_method(D_METHOD(#getter), &R4AiCore::getter); \
	ClassDB::bind_method(D_METHOD(#setter, "v"), &R4AiCore::setter); \
	ADD_PROPERTY(PropertyInfo(Variant::type, name), #setter, #getter);
	ClassDB::bind_method(D_METHOD("get_player"), &R4AiCore::get_player);
	ClassDB::bind_method(D_METHOD("set_player", "v"), &R4AiCore::set_player);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "player", PROPERTY_HINT_RESOURCE_TYPE, "R4CarCore"), "set_player",
			"get_player");
	R4_PROP(ARRAY, "players", get_players, set_players)
	R4_PROP(ARRAY, "cars", get_cars, set_cars)
	R4_PROP(ARRAY, "rivals", get_rivals, set_rivals)
	R4_PROP(ARRAY, "line", get_line, set_line)
	R4_PROP(PACKED_INT32_ARRAY, "rubber", get_rubber, set_rubber)
	R4_PROP(PACKED_INT32_ARRAY, "overtake_t", get_overtake_t, set_overtake_t)
	R4_PROP(INT, "player_along", get_player_along, set_player_along)
	R4_PROP(INT, "gap", get_gap, set_gap)
	R4_PROP(INT, "near_gap", get_near_gap, set_near_gap)
	R4_PROP(BOOL, "_gp", get_gp, set_gp)
	R4_PROP(BOOL, "ghost", get_ghost, set_ghost)
#undef R4_PROP
	ClassDB::bind_method(D_METHOD("get_order"), &R4AiCore::get_order);
	ADD_PROPERTY(PropertyInfo(Variant::ARRAY, "order"), "", "get_order");
	ClassDB::bind_method(D_METHOD("update", "race_state"), &R4AiCore::update);
	ClassDB::bind_method(D_METHOD("after_phases"), &R4AiCore::after_phases);
	ClassDB::bind_method(D_METHOD("step_cars", "race_state"), &R4AiCore::step_cars);
}
