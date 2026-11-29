// scripts/rival_car.gd in C++ (R4CarCore's rival half), line for line (its comments there). Vector2i results are
// 32-bit (w32).
#include "r4_ai_core.h"
#include "r4_car_core.h"
#include <godot_cpp/core/class_db.hpp>

using namespace godot;
using namespace r4;

void R4CarCore::_set_ai(Object *ctx) {
	ai_core = Object::cast_to<R4AiCore>(ctx);
}

// FUN_800467f8
R4CarCore::Proj R4CarCore::_project(I dx, I dz, I s) {
	const R4Path &path = **npath;
	I nx = (s + 1) % path.n;
	I h = path.heading(s);
	I s1 = sin_((h + 0x800) & 0xfff);
	I c1 = sin_((h + 0x400) & 0xfff);
	I fwd = tsr(s1 * dx + c1 * dz, 12);
	I la = tsr(-c1 * dx + s1 * dz, 12);
	fwd = maxi(fwd, 0);
	I dh = sin_((path.heading(nx) - h) & 0xfff);
	I ln = path.length(s) - tsr(la * dh, 12);
	if (ln < fwd) {
		fwd = ln;
	}
	if (ln == 0) {
		ln = 1;
	}
	I along = s16((fwd << 10) / ln);
	I remain = ln - ((ln * along) >> 10);
	I wn = 0;
	I wc = 0;
	if (la < 0) {
		wn = path.f(nx, 0x18) + path.f(nx, 0x2e);
		wc = path.f(s, 0x18) + path.f(s, 0x2e);
	} else {
		wn = path.f(nx, 0x1a) + path.f(nx, 0x2c);
		wc = path.f(s, 0x1a) + path.f(s, 0x2c);
	}
	I d = wc - wn;
	I w = d == 0 ? wc : tsr(d * along, 10) + wn;
	I ln_ = w != 0 ? s16((la << 10) / w) : 0;
	return { along, ln_, remain };
}

// FUN_80046c00
void R4CarCore::project_position() {
	const R4Path &path = **npath;
	Proj r = _project(s16(s16(p_x) - s16(path.x[seg])), s16(s16(p_z) - s16(path.z[seg])), seg);
	along_frac = r.along;
	lat_norm = r.lat;
	seg_remain = r.remain;
}

// FUN_8004c76c
R4CarCore::I R4CarCore::_line_dir(I s, I m) {
	return ai_core->line_dirs(this, m == 0)[s];
}

R4CarCore::I R4CarCore::line_dir_of(I s, I m) {
	const R4Path &path = **npath;
	I p = (s - 1) % path.n;
	if (p < 0) {
		p += path.n;
	}
	I dx = (I)path.x[p] - path.x[s];
	I dz = (I)path.z[p] - path.z[s];
	if (m == 0) {
		const std::vector<std::pair<I, I>> &l = ai_core->line;
		dx += w32(l[p].first) - w32(l[s].first);
		dz += w32(l[p].second) - w32(l[s].second);
	}
	return atan_ai(dz, dx);
}

// FUN_80048108
R4CarCore::I R4CarCore::_curvature(I m, I *out) {
	const R4Path &path = **npath;
	I dist = maxi(tsr(speed * 0xc, 4), 0x200);
	I s = seg;
	I neg = 0;
	I pos = 0;
	I mx = 0;
	I prev = (0x400 - vdir) & 0xfff;
	const std::vector<I> &dirs = ai_core->line_dirs(this, m == 0);
	while (dist > 0) {
		I a = dirs[s];
		I d = _sx12(prev - (a & 0xfff));
		if (d < 1) {
			neg += d;
		} else {
			pos += d;
		}
		mx = maxi(mx, absi(d));
		s -= 1;
		if (s < 0) {
			s += path.n;
		}
		prev = a & 0xfff;
		dist -= path.length(s);
	}
	out[0] = mx << 12;
	out[1] = neg;
	out[2] = pos;
	return ((pos - neg) * 0x1000) / 0xc;
}

// FUN_80047ff0
R4CarCore::I R4CarCore::_turn_rate() {
	I s8 = tsr(speed, 3);
	I r = 0;
	if (speed != 0) {
		if (turn_fall < s8) {
			r = 0x10;
		} else {
			I k = turn_fall != 0 ? ((turn_cap - 0x10) * 0x1000) / turn_fall : 0;
			r = turn_cap - tsr(k * s8, 12);
		}
		if (ramp_t > 0 && ramp_frames != 0) {
			r += ((turn_cap - r) * ramp_t) / absi(ramp_frames);
		}
	}
	return s16(r);
}

// FUN_8004a488 before the start
void R4CarCore::grid_rev(int64_t state_now) {
	if (state_now == 0) {
		rev_limit = (I)_rev_rng->randi() % 1000 + 0x1d4c;
		throttle_on = 1;
		engine_rpm = 0x400;
		rpm_track = 0;
		rev_step = (I)_rev_rng->randi() % 100 + 400;
	} else if (throttle_on == 1) {
		engine_rpm = (engine_rpm + rev_step) & 0xffff;
		if (rev_limit < engine_rpm) {
			throttle_on = 0;
			rev_limit = (I)_rev_rng->randi() % 1000 + 0x157c;
			rev_step = (I)_rev_rng->randi() % 100 + 200;
		}
	} else {
		engine_rpm = (engine_rpm - rev_step) & 0xffff;
		if (engine_rpm < rev_limit) {
			throttle_on = 1;
			rev_limit = (I)_rev_rng->randi() % 1000 + 0x1d4c;
			rev_step = (I)_rev_rng->randi() % 100 + 400;
		}
	}
}

// FUN_80049d78
void R4CarCore::rubber() {
	I f = ai_core->rubber_blend(this);
	if (ramp_t > 0 && ai_core->gp) {
		I fr = ramp_frames != 0 ? (ramp_t << 10) / absi(ramp_frames) : 0;
		I f2 = maxi(f, fr);
		for (int k = 1; k < 6; k++) {
			gear_accel[k] = (tsr(((I)rec[4] - rec[4 + k]) * f2, 10) + rec[4 + k]) * 4;
		}
		ai_vmax = (tsr((launch_top - _s32(rec, 0)) * fr, 10) + _s32(rec, 0)) << 8;
	}
}

// FUN_8004669c
void R4CarCore::line_lateral() {
	const R4Path &path = **npath;
	const std::vector<std::pair<I, I>> &ln = ai_core->line;
	I u = 0x400 - along_frac;
	I s = seg - tsr(u, 10);
	if (s < 0) {
		s += path.n;
	}
	I s1 = s - 1;
	if (s1 < 0) {
		s1 += path.n;
	}
	I ax = w32(ln[s].first), ay = w32(ln[s].second);
	I bx = w32(ln[s1].first), by = w32(ln[s1].second);
	I x = s16(ax + tsr((bx - ax) * (u & 0x3ff), 10));
	I z = s16(ay + tsr((by - ay) * (u & 0x3ff), 10));
	line_lat = _project(x, z, seg).lat;
	if (line_mode == 0) {
		lane_tgt = line_lat;
	}
}

// FUN_800470c8
void R4CarCore::overtake() {
	R4AiCore &ai = *ai_core;
	I ret = ai.nearest_ahead(this);
	if (ret >= 0) {
		R4CarCore *o = ai.order[clampi(ret, 0, (I)ai.order.size() - 1)].car;
		I v = ai.decide(this, ret);
		if (v < 1 || ramp_t != 0) {
			ret = -1;
		} else if (changing == 0) {
			line_mode = 10;
			changing = 1;
			block_mode = 0;
			lane_cur = lane_tgt;
			if (absi(ai.near_gap) < o10e + o10e / 2) {
				lane_tgt = o->lat_norm < lat_norm ? (o->lat_norm + 0x400) / 2 : (o->lat_norm - 0x400) / 2;
			} else {
				lane_tgt = o->lat_norm < 1 ? o->lat_norm + 0x200 : o->lat_norm - 0x200;
			}
			lane_tgt = clampi(lane_tgt, -0x220, 0x220);
			lane_delta = s16(lane_tgt - lane_cur);
		}
	}
	I who = -1;
	if (ai.gap < 0 && block_gap < ai.gap) {
		who = 0;
	}
	if (who < 0) {
		block_mode = 0;
	} else {
		if (changing == 0 && block_mode == 0) {
			if (curv_neg + curv_pos < 0) {
				if (ai.player->lat_norm < lat_norm) {
					line_mode = 10;
					changing = 1;
					block_mode = 2;
					lane_cur = lane_tgt;
				}
			} else if (lat_norm < ai.player->lat_norm) {
				line_mode = 10;
				changing = 1;
				block_mode = 1;
				lane_cur = lane_tgt;
			}
		}
		ret = 0;
	}
	if (ret >= 0) {
		return;
	}
	bool blocked = false;
	I me = race_dist + seg_remain;
	for (const R4AiCore::Entry &en : ai.order) {
		R4CarCore *c = en.car;
		if (c == this) {
			continue;
		}
		if (absi(en.prog - me) < o10e + o10e / 2) {
			bool b = line_lat < lane_cur ? (line_lat - 0x100 < c->lat_norm) : (c->lat_norm < line_lat + 0x100);
			if (b) {
				blocked = true;
			}
		}
	}
	bool going = false;
	if (block_mode == 1) {
		going = lane_cur < line_lat;
	} else if (block_mode == 2) {
		going = line_lat < lane_cur;
	}
	if (!blocked && line_mode != 0 && !going) {
		if (hold_t < 1) {
			line_mode = 0;
			changing = 1;
			line_lateral();
			block_mode = 3;
			lane_delta = s16(lane_tgt - lane_cur);
		} else {
			hold_t -= 1;
		}
	}
}

// FUN_80047540 (x, z in V3.x, V3.z)
V3 R4CarCore::_lane_point(I a, I b, I l, I frac) {
	const R4Path &path = **npath;
	I pax = 0, paz = 0, pbx = 0, pbz = 0;
	for (int k = 0; k < 2; k++) {
		I s = k == 0 ? a : b;
		I w = 0, extra = 0, ex = 0, ez = 0;
		if (l < 0) {
			w = path.f(s, 0x18);
			extra = path.f(s, 0x2e);
			ex = path.f(s, 4);
			ez = path.f(s, 6);
		} else {
			w = path.f(s, 0x1a);
			extra = path.f(s, 0x2c);
			ex = path.f(s, 0);
			ez = path.f(s, 2);
		}
		I al = absi(l);
		I wd = w != 0 ? w : 1;
		I px = w32(tsr(((ex * (w + extra)) / wd) * al, 10) + path.x[s]);
		I pz = w32(tsr(((ez * (w + extra)) / wd) * al, 10) + path.z[s]);
		if (k == 0) {
			pax = px;
			paz = pz;
		} else {
			pbx = px;
			pbz = pz;
		}
	}
	return V3(tsr((pbx - pax) * frac, 10) + pax, 0, tsr((pbz - paz) * frac, 10) + paz);
}

// FUN_80047d60
void R4CarCore::target_point() {
	const R4Path &path = **npath;
	const std::vector<std::pair<I, I>> &ln = ai_core->line;
	I u = 0x400 - along_frac;
	I s = seg - tsr(u, 10);
	if (s < 0) {
		s += path.n;
	}
	I s1 = s - 1;
	if (s1 < 0) {
		s1 += path.n;
	}
	I frac = u & 0x3ff;
	I tx = w32(p_x), tz = w32(p_z);
	if (changing == 0) {
		if (line_mode == 0) {
			I ax = w32(path.x[s] + w32(ln[s].first)), az = w32(path.z[s] + w32(ln[s].second));
			I bx = w32(path.x[s1] + w32(ln[s1].first)), bz = w32(path.z[s1] + w32(ln[s1].second));
			tx = s16(tsr((bx - ax) * frac, 10) + ax);
			tz = s16(tsr((bz - az) * frac, 10) + az);
		} else {
			V3 t = _lane_point(s, s1, lane_cur, frac);
			tx = t.x;
			tz = t.z;
		}
	} else {
		if (absi(lane_delta) < 0x10) {
			changing = 0;
			lane_cur = lane_tgt;
			if (block_mode == 3) {
				block_mode = 0;
			}
		} else {
			if (lane_delta < 1) {
				lane_delta = mini(s16(lane_delta + 0xe), 0);
			} else {
				lane_delta = maxi(s16(lane_delta - 0xe), 0);
			}
			lane_cur = clampi(s16(lane_tgt - lane_delta), -800, 800);
			lane_delta = s16(lane_tgt - lane_cur);
		}
		V3 t = _lane_point(s, s1, lane_cur, frac);
		tx = t.x;
		tz = t.z;
	}
	tgt_dx = s16(tx - p_x);
	tgt_dz = s16(tz - p_z);
}

// FUN_800489dc
void R4CarCore::steer_and_throttle() {
	vdir_prev = vdir;
	I tgt = atan_ai(tgt_dx, tgt_dz);
	vdir = s16(_sx12(vdir));
	I err = _sx12(vdir - tgt);
	turn_rate = _turn_rate();
	I cap = turn_rate << 12;
	I dd = err - err_prev;
	err_prev = err;
	I st = s16(-tsr(dd, 2) - tsr(err, 3));
	st = clampi(st, -turn_rate, turn_rate);
	steer_avg = s16((steer_avg + st) / 2);
	steer_rate = steer_avg;
	wheel_steer = clampi(steer_avg * -0x90, -0xf000, 0xf000);
	if (speed > 0 && air == 0) {
		vdir = s16(vdir + steer_rate);
	}
	I tmp[3] = { 0, 0, 0 };
	I curv = _curvature(line_mode, tmp);
	braking = 0;
	if (gear_req != 0) {
		ai_gear = clampi(ai_gear + gear_req, 0, 5);
		shift_wait = gear_req < 1 ? 5 : 0x10;
	}
	if (shift_wait < 1) {
		if (curv < cap) {
			accel_cmd = gear_accel[ai_gear];
		} else if (speed == 0) {
			accel_cmd = gear_accel[0];
		} else {
			accel_cmd = 0;
			if ((turn_rate << 11) < curv - cap) {
				braking = 1;
				if ((cap * 2) / 3 < curv - cap && can_slide != 0 && slide_state == 0) {
					_start_slide();
				}
			}
		}
	} else {
		shift_wait -= 1;
		accel_cmd = 0;
	}
	if (accel_cmd > 0) {
		I pc = clampi(pitch, -200, 100);
		accel_cmd = maxi(0, (accel_cmd * (pc + 1000)) / 1000);
	}
	if (hit_t > 0) {
		accel_cmd = tsr(accel_cmd * (0x10 - hit_t), 4);
	}
	throttle_on = accel_cmd != 0 ? 1 : 0;
	engine_note();
}

// FUN_800486e8
void R4CarCore::engine_note() {
	I g = ai_gear;
	I lo = 0;
	I k = 0x2134;
	I base = 0x2134;
	I span = shift[0];
	bool top = false;
	if (g != 0) {
		lo = shift[g - 1];
		k = 0x9c4;
		if (g < gear_count - 1) {
			span = shift[g] - lo;
		} else {
			k = 0x1090;
			base = 0x2800;
			span = (ai_vmax >> 8) - lo;
			top = true;
		}
	}
	span &= 0xffff;
	I u = 0;
	if (shift_wait == 0) {
		if (span == 0) {
			u = 6000;
		} else {
			u = (k * (speed - lo)) / span + (base - k);
			if (top && throttle_on != 0) {
				u = ((u - engine_rpm) * 0x1d) / 0x1e + engine_rpm - absi(steer_rate) * 0x40;
			}
		}
	} else if (gear_dir < 1) {
		throttle_on = 1;
		u = engine_rpm + rpm_dip;
	} else if (shift_wait < 0xc) {
		u = maxi(engine_rpm - 500, 6000);
	} else {
		throttle_on = 1;
		u = mini(engine_rpm + 300, 0x2800);
	}
	u = clampi(u, 0, 0x2800);
	I vm = mini(ai_vmax >> 8, 0x88e);
	if (u > 4000) {
		u = ((u - 4000) * vm) / 0x88e + 4000;
	}
	if (rpm_track != 0) {
		engine_rpm = u;
	} else if (u <= engine_rpm) {
		engine_rpm -= 0x14;
	} else {
		rpm_track = 1;
	}
}

// FUN_8004d66c
void R4CarCore::_curve_set(std::array<i32, 6> &c, I a, I n, I b) {
	I h = n / 2;
	if (h == 0) {
		h = 1;
	}
	I a12 = a << 12;
	I i3 = a12 / h + b * -0x800;
	I i2 = i3 + b * -0x1000;
	c[0] = a12;
	c[1] = n;
	c[2] = b * 0x1000;
	c[3] = i3;
	c[4] = i2 / h;
	c[5] = -i3 / h;
}

// FUN_8004d738
R4CarCore::I R4CarCore::_curve_eval(const std::array<i32, 6> &c, I t) {
	if (c[1] <= t) {
		return -(c[5] / 2);
	}
	I h = c[1] / 2;
	if (t < h) {
		return c[2] + c[4] / 2 + c[4] * t;
	}
	return c[3] + c[5] / 2 + c[5] * (t - h);
}

// FUN_800482cc
void R4CarCore::_start_slide() {
	const R4Path &path = **npath;
	slide_dist = maxi(speed * 6, 0x400);
	I acc = 0;
	I s = seg;
	I best = seg;
	I a0 = _line_dir(s, line_mode);
	I vy = s16(vdir);
	I s1 = s - 1;
	if (s1 < 0) {
		s1 += path.n;
	}
	I turn = 0;
	while (acc < slide_dist) {
		I a1 = _line_dir(s1, line_mode);
		I dd = _sx12(a1 - a0);
		I rel = _sx12(a1 - ((-vy + 0x400) & 0xfff));
		bool found = false;
		if (turn == 0) {
			turn = dd > 0 ? 1 : (dd < 0 ? -1 : 0);
		} else if (turn < 1) {
			found = turn == -1 && (dd > 0 || rel > 0);
		} else {
			found = dd < 0 || rel < 0;
		}
		if (found) {
			acc = slide_dist;
		} else {
			acc += path.length(s1);
			best = s1;
			s1 -= 1;
			if (s1 < 0) {
				s1 += path.n;
			}
		}
		a0 = a1;
	}
	I k = (best - seg) % path.n;
	if (path.n / 2 < k) {
		k -= path.n;
	}
	if (absi(k) > 4) {
		I t = _line_dir(best, line_mode);
		slide_seg = best;
		I u = _sx12(t - ((-vdir + 0x400) & 0xfff));
		slide_len = clampi(absi(tsr(u, 5)), 0x20, 0x40);
		slide_yaw = _sx12(yaw) << 12;
		_curve_set(curve_a, u, slide_len, -steer_rate);
		slide_k = 0;
		slide_t = 0;
		slide_state = 1;
		slide_tgt = u * 0x1000;
	}
}

// FUN_800490c8
void R4CarCore::slide() {
	const R4Path &path = **npath;
	if (can_slide == 0) {
		yaw = vdir;
		return;
	}
	if (slide_state == 1) {
		I d = _curve_eval(curve_a, slide_t);
		slide_yaw -= d;
		slide_d = d;
		slide_tgt -= d;
		yaw = tsr(slide_yaw, 12);
		if (slide_k == 0) {
			I w = tsr(slide_d, 3);
			wheel_steer = w;
			I q = tsr(slide_len, 2);
			if (q <= slide_t) {
				_curve_set(curve_b, tsr(w, 8) << 1, slide_len - q, 0);
				slide_steer = tsr(wheel_steer, 8) << 12;
				slide_k = 1;
			}
		}
		if (slide_k > 0) {
			slide_steer -= _curve_eval(curve_b, slide_k - 1);
			wheel_steer = tsr(slide_steer, 4);
			slide_k += 1;
		}
		slide_t += 1;
		if (slide_len <= slide_t) {
			slide_state = 2;
		}
	} else if (slide_state == 0) {
		yaw = vdir;
	} else {
		if (slide_state == 2) {
			slide_steer = tsr(slide_steer, 4);
			slide_mid = seg - (seg - slide_seg) / 2;
			slide_state = 3;
		}
		if (slide_mid < seg) {
			wheel_steer = slide_steer;
		} else {
			slide_steer = tsr((slide_steer - wheel_steer) * 3, 2) + wheel_steer;
			wheel_steer = slide_steer;
		}
		I d = (slide_seg - seg) % path.n;
		if (path.n / 2 < d) {
			d -= path.n;
		}
		if (d >= 0) {
			I u = _sx12(yaw - vdir);
			if (u == 0 || (u >> 2) == 0) {
				slide_state = 0;
			} else {
				yaw -= u >> 2;
			}
		}
	}
	wheel_steer = clampi(wheel_steer, -0xf000, 0xf000);
}

// FUN_80048d84
void R4CarCore::integrate_speed() {
	if (accel_cmd == 0) {
		if (shift_wait == 0) {
			spd8 = (spd8 * (braking == 0 ? 99 : 0x5e)) / 100;
		}
	} else {
		if (ramp_t < 1) {
			spd8 += accel_cmd;
		} else {
			I rf = absi(ramp_frames);
			I t = (accel_cmd * (rf - ramp_t)) / rf;
			if (ramp_frames < 1) {
				spd8 += t;
			} else {
				spd8 += accel_cmd + tsr(t * ramp_gain, 10);
			}
			ramp_t -= 1;
		}
		braking = 0;
		spd8 = mini(spd8, ai_vmax);
	}
	speed_prev = speed;
	speed = s16(tsr(spd8, 8));
	I v = tsr(speed, 4);
	vel_x = (sin_(vdir & 0xfff) * v) >> 12;
	vel_z = (cos_(vdir & 0xfff) * v) >> 12;
	gear_req = 0;
	if (ai_gear < gear_count - 1 && shift[ai_gear] < speed) {
		gear_req = 1;
		gear_dir = 1;
	}
	if (ai_gear > 0 && speed < maxi(shift[ai_gear - 1] - 0x24, 0)) {
		gear_req = -1;
		gear_dir = -1;
		rpm_dip = maxi((0x2800 - engine_rpm) >> 2, 0);
	}
	project_position();
}

// FUN_8004a78c
void R4CarCore::wall_recover() {
	hit_t = maxi(hit_t - 1, 0);
	if (wall_hit == 0) {
		hit_t = 0;
		return;
	}
	lane_cur = lane_tgt;
	project_position();
	line_mode = 10;
	changing = 1;
	lane_tgt = lat_norm;
	hit_t = speed < 0 ? 0x20 : 0x10;
	spd8 = absi(speed) << 8;
}

void R4CarCore::_bind_rival() {
	ClassDB::bind_method(D_METHOD("_set_ai", "ctx"), &R4CarCore::_set_ai);
	ClassDB::bind_method(D_METHOD("project_position"), &R4CarCore::project_position);
	ClassDB::bind_method(D_METHOD("grid_rev", "state_now"), &R4CarCore::grid_rev);
	ClassDB::bind_method(D_METHOD("rubber"), &R4CarCore::rubber);
	ClassDB::bind_method(D_METHOD("line_lateral"), &R4CarCore::line_lateral);
	ClassDB::bind_method(D_METHOD("overtake"), &R4CarCore::overtake);
	ClassDB::bind_method(D_METHOD("target_point"), &R4CarCore::target_point);
	ClassDB::bind_method(D_METHOD("steer_and_throttle"), &R4CarCore::steer_and_throttle);
	ClassDB::bind_method(D_METHOD("slide"), &R4CarCore::slide);
	ClassDB::bind_method(D_METHOD("integrate_speed"), &R4CarCore::integrate_speed);
	ClassDB::bind_method(D_METHOD("wall_recover"), &R4CarCore::wall_recover);
}
