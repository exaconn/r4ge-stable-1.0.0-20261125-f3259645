// scripts/car_physics.gd in C++, line for line (its comments there). GDScript's `a & b == c` is (a & b) == c.
#include "r4_car_core.h"
#include <godot_cpp/core/class_db.hpp>

using namespace godot;
using namespace r4;

int64_t R4CarCore::contacts = 0;

#include "r4_car_core_bind.gen.inc"

R4CarCore::R4CarCore() {
	_init_fields();
	ring_p.resize(16);
	ring_r.resize(16);
	rng.instantiate();
	_rev_rng.instantiate();
}

PackedInt64Array R4CarCore::snapshot() const {
	PackedInt64Array o;
	_snap_fields(o);
	o.append((int64_t)gears.size());
	for (const std::vector<i32> &g : gears) {
		o.append((int64_t)g.size());
		for (const i32 &x : g) o.append(x.v);
	}
	for (const V3 &c : corner) {
		o.append(c.x);
		o.append(c.y);
		o.append(c.z);
	}
	o.append(rng.is_valid() ? (int64_t)rng->get_state() : 0);
	o.append(_rev_rng.is_valid() ? (int64_t)_rev_rng->get_state() : 0);
	return o;
}

void R4CarCore::restore(const PackedInt64Array &p) {
	const int64_t *r = p.ptr();
	int64_t k = 0;
	_restore_fields(r, k);
	int64_t ng = r[k++];
	gears.resize(ng);
	for (int64_t g = 0; g < ng; g++) {
		int64_t n = r[k++];
		gears[g].resize(n);
		for (int64_t i = 0; i < n; i++) gears[g][i] = r[k++];
	}
	for (V3 &c : corner) {
		c = V3(r[k], r[k + 1], r[k + 2]);
		k += 3;
	}
	if (rng.is_valid()) rng->set_state(r[k]);
	k++;
	if (_rev_rng.is_valid()) _rev_rng->set_state(r[k]);
	k++;
	sfx.clear();
}

Array R4CarCore::get_gears() const {
	Array a;
	for (const std::vector<i32> &g : gears) {
		a.append(to_packed(g));
	}
	return a;
}

void R4CarCore::set_gears(const Array &p) {
	gears.resize(p.size());
	for (int64_t i = 0; i < p.size(); i++) {
		from_packed(gears[i], (PackedInt32Array)p[i]);
	}
}

Array R4CarCore::get_corner() const {
	Array a;
	for (const V3 &c : corner) {
		a.append(to_v3i(c));
	}
	return a;
}

void R4CarCore::set_corner(const Array &p) {
	for (int i = 0; i < 4 && i < p.size(); i++) {
		corner[i] = from_v3i((Vector3i)p[i]);
	}
}

void R4CarCore::_rumble(I kind, I p) {
	static const StringName n("_rumble");
	call(n, kind, p);
}

void R4CarCore::_force(I lock) {
	static const StringName n("_force");
	call(n, lock);
}

void R4CarCore::_sfx(I id, I vol, I pan) {
	Array e;
	e.append(id);
	e.append(vol);
	e.append(pan);
	sfx.append(e);
}

// FUN_8002293c
void R4CarCore::_init_drivetrain() {
	flags = 0x110;
	mode = 4;
	drift_thr = maxi(e[11], 10000);
	prev_gear = 1;
	gear = 1;
	yaw_div = 4;
	o21e = 0x78;
	for (I g = 0; g < top_gear + 1; g++) {
		gears[g][0] = (((gears[g][1] * 0x36c000) / 0x640) * 0x100) / 100000;
		gears[g][25] = 0;
		if (g == top_gear) {
			vmax = (gears[g][1] * 0x490) / 0xa0;
		}
	}
}

// FUN_80037b3c
void R4CarCore::_init_chassis(int64_t grid_slot) {
	const R4Path &path = **npath;
	p_x = path.grid[grid_slot].first;
	p_y = 0;
	p_z = path.grid[grid_slot].second;
	seg = path.start_segment;
	pos_x = p_x << 8;
	pos_z = p_z << 8;
	seg = _initial_segment(p_x, p_z, seg, path.n + 1);
	pitch = 0;
	roll = 0;
	yaw = (0x800 - path.heading(seg)) & 0xfff;
	vdir_prev = yaw;
	vdir = yaw;
	if (flags > 0xf) {
		yaw_tgt = yaw;
	}
	for (int i = 0; i < 4; i++) {
		wseg[i] = seg;
		wseg_prev[i] = seg;
	}
	o108 = chassis[3] << 2;
	o10c = (chassis[0] + 5) * 2;
	o10e = 0x28 - chassis[2];
	I hx = (chassis[0] + 5) * 4;
	cx = { -hx, hx, -hx, hx };
	I fz = (chassis[2] - 0x14) * -4;
	cz = { fz, fz, -0x50, -0x50 };
	o120 = 0x400 - atan2_(cx[1] << 1, cz[1] + 0x50);
	o122 = 0x400 - atan2_(cx[3] << 1, cz[3] - cz[1]);
	ring_i = 0x10;
	susp_dc = { 0, 0, 0, 0 };
	I s = s16(o108 << 6);
	susp_e4 = { s, s, s, s };
	body_yaw = yaw;
	body_pitch = pitch;
	body_roll = roll;
	for (int i = 0; i < 16; i++) {
		ring_p[i] = pitch;
		ring_r[i] = roll;
	}
	sum164 = 0;
	sum166 = 0;
	sum168 = 0;
	sum16a = 0;
	for (int i = 0; i < 10; i++) {
		sum164 += pitch;
		sum166 += roll;
		sum168 += pitch;
		sum16a += roll;
	}
	for (int i = 0; i < 4; i++) {
		corner[i] = V3(0, p_y, 0);
		air_t[i] = 0;
		air_vy[i] = 0;
	}
	_init_race_dist();
	p3_integrate();
	p5_corners();
	p6_walls();
	p9_heights();
	p10_attitude();
}

// FUN_80026a30
R4CarCore::I R4CarCore::_initial_segment(I px, I pz, I start, I tries) {
	const R4Path &path = **npath;
	I s = start;
	I k = 0;
	while (k <= tries) {
		if (path.inside(s, px, pz)) {
			return s;
		}
		k += 1;
		s = path.idx(s + ((k & 1) ? k : -k));
	}
	return start;
}

// FUN_80025fc0
void R4CarCore::_init_race_dist() {
	const R4Path &path = **npath;
	I i = path.start_segment;
	I d = 0;
	for (I k = 0; k < path.n + 1; k++) {
		d -= path.length(i % path.n);
		if (seg == i % path.n) {
			break;
		}
		i += 1;
	}
	race_dist = d;
}

// FUN_80022c90
void R4CarCore::start_launch() {
	launch = 0;
	I over = rpm - 0x1964;
	if (gear > 1) {
		wheel_rpm = 0;
	}
	if (over < 0) {
		launch = over >> 2;
		wheel_rpm = (wheel_rpm * 7) / 10;
		return;
	}
	launch = over;
	rpm -= over;
	wheel_rpm -= over;
}

void R4CarCore::step() {
	drive();
	for (int ph = 0; ph < 7; ph++) {
		phase(ph);
	}
	after_phases();
	for (int ph = 7; ph < 11; ph++) {
		phase(ph);
	}
}

// FUN_80022b20
void R4CarCore::drive() {
	if (race_state >= 1) {
		backward = _facing_backward() ? 1 : 0;
		gearbox();
		steer_input();
		engine();
	}
}

void R4CarCore::phase(int64_t ph) {
	switch (ph) {
		case 0: p0_wheel_spin(); break;
		case 1: p1_suspension(); break;
		case 2: p2_bounce(); break;
		case 3: p3_integrate(); break;
		case 4: p4_track(); break;
		case 5: p5_corners(); break;
		case 6: p6_walls(); break;
		case 8: p8_shake(); break;
		case 9: p9_heights(); break;
		case 10: p10_attitude(); break;
		default: break;
	}
}

void R4CarCore::after_phases() {
	_wall_response();
	_surface_loss();
}

// FUN_80022804
bool R4CarCore::_facing_backward() {
	I v = ((vdir - (0x800 - npath->heading(seg))) & 0xfff) - 0x401;
	return v >= 0 && v < 0x7ff;
}

// FUN_800267bc
void R4CarCore::gearbox() {
	prev_gear = gear;
	if (manual == 0) {
		if (speed < gears[gear][27] && gear > 1) {
			gear -= 1;
			shift_t = 10;
		} else if (gears[gear][26] <= speed && shift_t == 0 && gear < top_gear) {
			gear += 1;
			shift_t = 10;
			upshift = 1;
		}
		if (speed == 0 && gear > 1 && mode != 4) {
			gear = 1;
			shift_t = 0;
		}
	} else {
		if ((in_flags & 4) == 0) {
			if ((in_flags & 8) != 0 && gear > 1) {
				gear -= 1;
				shift_t = 10;
			}
		} else if (gear < top_gear && shift_t == 0) {
			gear += 1;
			shift_t = 10;
			upshift = 1;
		}
	}
}

// FUN_80022d0c
void R4CarCore::steer_input() {
	I lock = 0x1800;
	bool skip_wheel = false;
	if (race_state < 2) {
		steer = 0;
		wheel_steer = 0;
	} else if (race_state >= 4) {
		I dh = angdiff(yaw, (backward * 0x800 + 0x800) - path_h);
		I k = cos_((lat << 8) / 0x60);
		k = (0x1000 - k) * (speed < 800 ? 8 : 6);
		if (speed < 0x51) {
			steer = 0;
			k = 0;
		} else {
			if (backward == 0) {
				if (lat > 0) {
					k = -k;
				}
			} else if (lat < 0) {
				k = -k;
			}
			k += dh * 0x100;
		}
		steer = clampi(k, -0x1400, 0x1400);
		wheel_steer = -steer;
	} else {
		I t = in_flags & 0xe0;
		if (t == 0x20) {
			lock = (e[4] * 0x1400) / 1000;
			I left = in_flags & 1;
			I right = in_flags & 2;
			if (left == 0) {
				if (right == 0) {
					steer_dir = 0;
					steer = steer / 2;
				} else {
					steer_dir = -1;
					if (steer < 0) {
						steer = 0;
					} else if (steer < lock) {
						steer += 0x500;
					}
				}
			} else {
				steer_dir = 1;
				if (steer < 1) {
					if (-lock < steer) {
						steer -= 0x500;
					}
				} else {
					steer = 0;
				}
			}
		} else if (t == 0x40 || t == 0x60 || t == 0x80) {
			lock = (e[4] * (t == 0x80 ? 0x1400 : 0x1800)) / 1000;
			steer = (lock * in_steer) / 0x7f;
			steer_dir = steer < 0 ? 1 : (steer < 1 ? 0 : -1);
		} else {
			steer = 0;
			skip_wheel = true;
		}
		if (!skip_wheel) {
			wheel_steer = -steer;
		}
	}
	if (air == 0) {
		I b = 0;
		if (o21c < 1 || o21e <= o21c) {
			if (bounce_t == 1 && mode == 0) {
				b = s16(steer_gain / 3) / 0x1e;
			}
		} else {
			b = 200;
		}
		I d = 0;
		if (speed < 0x100 && mode == 0) {
			d = tsr(tsr(steer * (steer_gain + b), 8) * speed, 16);
		} else if (speed > 0x1ff || mode != 4) {
			d = tsr(steer * (steer_gain + b), 16);
		} else {
			d = tsr(tsr(steer * steer_gain, 8) * speed, 17);
		}
		yaw_tgt += d;
	}
	yaw_tgt &= 0xfff;
	if (is_player()) {
		_force(lock);
	}
}

// FUN_80023638
void R4CarCore::engine() {
	const std::vector<i32> &g = gears[gear];
	throttle = in_thr < 0xff ? mini(in_thr, 0x100) : 0x100;
	brake = in_brk < 0xff ? mini(in_brk, 0x100) : 0x100;
	thr_edge = _edge(thr_edge, throttle);
	brk_edge = _edge(brk_edge, brake);

	I k9 = e[0];
	I k8 = 0;
	if (e[5] < 1) {
		k8 = 0x17c - tsr(throttle * 100, 8);
		if (recover_t > 0) {
			k8 += recover_t * 3;
		}
		k8 += (brake * ((e[5] / 2) + 100) * e[6]) / 0x3e800;
	} else {
		k8 = 300;
		if (speed > 800) {
			k8 = lon_acc + 300;
		}
		if (lon_acc > 0) {
			k9 += (lon_acc * e[12]) >> 2;
		}
	}
	if (mode == 1) {
		steer_gain = (steer_gain + k8) / 2;
	} else {
		I bank = steer_dir * roll;
		if (bank > 0) {
			k8 += (mini(bank, e[9]) * e[10]) / 1000;
		}
		steer_gain += tsr(((k8 * k9) / 1000 - steer_gain) * 0x1c, 5);
	}

	I ratio = g[0];
	I ld = 0;
	if (shift_t == 10) {
		rpm_step = dv(dv(rpm * ratio - wheel_rpm, ratio), 10);
		I r = (g[1] * 0x490) / 0xa0;
		rpm_adj = (rpm - dv(speed * 10000, r)) / (recover_t + 1);
	}
	if (shift_t < 1) {
		upshift = 0;
		ld = dv(rpm * ratio - wheel_rpm, ratio);
	} else {
		ld = rpm_step;
		shift_t -= 1;
		if (upshift == 1) {
			ratio = (g[0] * (10 - shift_t) + gears[gear - 1][0] * shift_t) / 10;
		}
	}
	if (recover_t > 0) {
		ld += rpm_adj;
	}

	I tq = 0;
	if (rpm < 10000) {
		I idx = rpm / 500;
		I t0 = (gear == 1 && idx < 8) ? g[idx + 4] * 3 : (I)g[idx + 4];
		tq = (t0 * (500 - rpm % 500) + g[idx + 5] * (rpm % 500)) / 500;
	} else {
		tq = 0x26ac - rpm;
	}
	if (air == 0) {
		I l = tsr(rpm, 8) + (tsr(rpm * brake, 8) * e[6]) / 32000;
		if (mode == 1 || mode == 2) {
			l = 0;
		}
		ld += l;
	}
	if (tq < 1) {
		ld -= tq / 2;
	} else if (throttle < 0x7f) {
		ld += tq / 2;
	}
	I sl = angdist(yaw, vdir);
	if (sl > 0x400) {
		sl = 0x800 - sl;
	}
	ld += tsr(sl, 8);
	if (mode == 0) {
		I s = steer;
		if ((in_flags & 0xe0) != 0x20) {
			s >>= 1;
		}
		if (steer < 0) {
			ld -= dv(s, e[3]);
		} else {
			ld += dv(s, e[3]);
		}
	}
	I pt = clampi(pitch, -200, 100);
	rpm += (((tq * throttle) >> 8) * ((0x100 - power_cut) >> 8) * (pt + 1000)) / 1000 - ld;
	rpm = clampi(rpm, 0, 15000);
	wheel_rpm = rpm * ratio;

	if (air == 0) {
		if (mode == 1 || mode == 2) {
			accel = 0;
			I c = cos_(angdist(vdir, yaw));
			speed = s16((speed * ((e[7] + 9000) - (((0x1000 - c) * 100) >> 12))) / 10000);
		} else if (recover_t < 1) {
			accel = tsr(wheel_rpm, 17);
			speed -= (speed * 6) / 100;
		} else {
			accel = (tsr(wheel_rpm, 17) * (0x1e - recover_t)) / 0x1e;
			speed -= (((speed * 6) / 100) * (0x1e - recover_t)) / 0x1e;
		}
	} else {
		accel = 0;
		I was = air;
		air = was | 0x100;
		speed = (speed * 999) / 1000;
		if (air == 0x100) {
			recover_t = 0x1e;
			I r = (g[1] * 0x490) / 0xa0;
			rpm_adj = (rpm - dv(speed * 10000, r)) / 0x1e;
			air = 0;
		}
	}
	if (speed < 8) {
		vdir = yaw & 0xffff;
	}
	if (race_state < 2) {
		speed = 0;
	} else {
		if (mode == 2) {
			drift();
		} else if (mode == 0) {
			grip();
		} else if (mode == 4) {
			start_spin();
		}
	}
	if (throttle == 0 && speed < 0x20) {
		speed >>= 1;
	}
	I div = maxi(lon_acc > 0 ? 100 : lon_acc + 0x50, 1);
	snd_rpm = s16(snd_rpm + ((rpm - snd_rpm) * 0x14) / div);
	if (snd_rpm < 0x1f5) {
		snd_rpm = s16(snd_rpm + 500 - (((I)rng->randi() & 0x7fff) * 100) / 0x7fff);
	}
	snd_state = (throttle > 0x40 && shift_t == 0) ? 1 : 0;
}

R4CarCore::I R4CarCore::_edge(I state, I v) {
	if (state == 0) {
		return v > 0x84 ? 1 : 0;
	}
	if (state == 1) {
		return 2;
	}
	return v < 0x7c ? 0 : 2;
}

// FUN_80024c94
void R4CarCore::grip() {
	I d = angdiff(yaw, yaw_tgt);
	I k = yaw_div;
	if (d < k && -k < d) {
		yaw += d >> 1;
	} else {
		yaw += dv(d, k);
	}
	recover_t = maxi(recover_t - 1, 0);
	steer_follow();
	vel_x = (speed * sin_(vdir)) >> 8;
	vel_z = (speed * cos_(vdir)) >> 8;
	if (e[5] == 0) {
		if (thr_edge == 1) {
			drift_e = tsr(speed * absi(d) * lift_t, 6);
			lift_t = 0;
			if (speed >= 0x3c1 && drift_e > drift_thr) {
				_start_drift(d);
			}
		} else if (throttle <= 0x7f) {
			if (brk_edge != 1) {
				if (lift_t < 0x3c && recover_t == 0) {
					lift_t += 1;
				}
				drift_e = 0;
			} else {
				lift_t = 0;
				drift_e = (speed * absi(d)) / 5;
				if (speed >= 0x3c1 && drift_e > drift_thr) {
					_start_drift(d);
				}
			}
		}
	} else {
		I tgt = line_target();
		I q = lon_acc < 1 ? 0x21c : 400 - lon_acc;
		I d2 = angdiff(vdir, tgt);
		I lm = mini((absi(lat_norm) * e[5]) >> 7, 0x400);
		I sl = mini(angdist(vdir, yaw), 0x400);
		if (lon_acc < 1) {
			lift_t = (lift_t << 1) / 3;
		} else {
			lift_t += sl >> 3;
		}
		I t = tsr(dv(d2 * e[13], q) * sl, 10);
		vdir = s16(vdir + ((t * lm) >> 10));
	}
	if (air == 0) {
		I i6 = lon_acc >> 3;
		I i7 = absi(lat_acc) >> 2;
		if (lon_acc < 0) {
			i6 = -lon_acc >> 1;
			i7 = absi(lat_acc) + 2;
		}
		_skid(1, 0x1418, mini(i6 * i7, 0x7f));
	} else {
		_skid(0, 0, 0);
	}
	yaw &= 0xfff;
}

void R4CarCore::_skid(I on, I pitch_v, I vol) {
	skid_on = on;
	if (on) {
		skid_pitch = pitch_v;
		skid_vol = chassis[5] == 1 ? 0 : vol;
	}
}

void R4CarCore::_start_drift(I d) {
	drifting = 1;
	drift_k = 0x200;
	drift_lat0 = lat;
	mode = 2;
	I k = (e[0] - 1000) * -8 + 1000;
	I v = d * k;
	if (k < 1000) {
		v = d * 1000;
	}
	drift_rate = (v / 1000) * 0x40;
	o258 = (v / 1000) * 0x80;
	drift_rev = backward;
	I u = d * (backward ? -lat_norm : lat_norm);
	drift_lat = s16(tsr(u, 4));
}

// FUN_800247b8
void R4CarCore::steer_follow() {
	speed = s16(speed + tsr(accel * cos_(vdir - yaw), 12));
	if (e[5] == 0 && recover_t > 0) {
		I dd = angdiff(vdir, line_target());
		vdir = s16(vdir + ((dd * recover_t) >> 2) / 0x3c);
	}
	I d = angdiff(vdir, yaw);
	I k = 0;
	if (e[5] < 1) {
		k = recover_t + 4;
		if (e[14] > 0) {
			k += absi(lat_acc) / e[14];
		}
	} else {
		if (lon_acc < 0) {
			k = speed < 0x3c0 ? (absi(lat_acc) >> 4) : (absi(lat_acc) >> 3);
		} else {
			k = absi(lat_acc) >> 2;
		}
		k = dv(k, e[14] + 1) + 4;
	}
	if (air == 0) {
		if (d < k && -k < d) {
			vdir = s16(vdir + (d >> 1));
		} else {
			vdir = s16(vdir + dv(d, k));
		}
	}
	vdir &= 0xfff;
}

// FUN_80024b88
int64_t R4CarCore::line_target() {
	const R4Path &path = **npath;
	I i = backward ? seg + 2 : seg - 2;
	i = path.idx(i);
	V3 pt = path.lerp_pos(i, along_frac);
	I hh = path.smooth_heading(i, along_frac);
	I tx = pt.x + ((cos_(0x800 - hh) * lat) >> 12);
	I tz = pt.z - ((sin_(0x800 - hh) * lat) >> 12);
	return 0x400 - atan2_(tx - p_x, tz - p_z);
}

// FUN_800252a8
void R4CarCore::drift() {
	const std::vector<i32> &g = gears[gear];
	I d = angdiff(yaw, yaw_tgt);
	if (d > 0x400) {
		yaw_tgt = yaw + 0x400;
	} else if (d < -0x400) {
		yaw_tgt = yaw - 0x400;
	}
	if (air == 0) {
		if (d >= -0x13 && d <= 0x13) {
			yaw += d >> 1;
		} else {
			yaw += d / 0x14;
		}
	}
	I s5 = angdiff(vdir, yaw);
	bool clipped = false;
	if (s5 > 0x600) {
		s5 = 0x600;
		clipped = true;
	} else if (s5 < -0x600) {
		s5 = -0x600;
		clipped = true;
	}
	I s6 = 0x200;
	if (air == 0) {
		s6 = angdist(yaw, vdir);
		_skid(1, s6 < 0x201 ? s6 * 3 + 0x1800 : 0x1e00, s6 < 0x201 ? (s6 >> 3) + 0x40 : 0x7f);
	} else {
		_skid(0, 0, 0);
	}
	I k = e[8];
	if (!clipped && air < 1) {
		if (s5 < k && -k < s5) {
			vdir = s16(vdir + (s5 >> 1));
		} else {
			vdir = s16(vdir + dv(s5, k));
		}
	}
	I tgt = line_target();
	I q = s16(drift_lat) >> 8;
	if (q < 0) {
		q >>= 2;
	}
	I w = clampi(absi(lat_norm) - q, 0, 0x400);
	I t = tsr(((angdiff(vdir, tgt) * e[1]) >> 8) * w, 10);
	if (!clipped && air < 1) {
		vdir = s16(vdir + t);
	}
	speed -= w >> 8;
	vel_x = (speed * sin_(vdir)) >> 8;
	vel_z = (speed * cos_(vdir)) >> 8;
	yaw += dv(drift_rate, drift_k + s6 / 2);
	I m = speed < 0x348 ? (0x348 - speed) * 8 : 0;
	drift_e -= (s6 >> 2) + m + 0x180;
	drift_rate += dv(steer, e[15] + 8);
	if (steer != 0 && e[2] < drift_k) {
		drift_k -= 8;
	}
	drift_rate = clampi(drift_rate, -0x9600, 0x9600);
	if (throttle < 0x80) {
		drift_e -= 0x80;
		drift_rate = tsr(drift_rate * 0x1f, 5);
	} else if (thr_edge == 1) {
		drift_rate += drift_rate >> 9;
	}
	if (drift_e < 0) {
		_skid(0, 0, 0);
		mode = 0;
		recover_t = 0x1e;
		yaw_tgt = yaw;
		I r = (g[1] * 0x490) / 0xa0;
		rpm_adj = (rpm - dv(speed * 10000, r)) / 0x1e;
	}
	yaw &= 0xfff;
	vdir &= 0xfff;
}

// FUN_80025910
void R4CarCore::start_spin() {
	yaw += tsr(angdiff(yaw, yaw_tgt), 2);
	vdir = s16(vdir + angdiff(vdir, yaw) / 10);
	speed = speed / 10;
	vel_x = (speed * sin_(vdir)) >> 8;
	vel_z = (speed * cos_(vdir)) >> 8;
	if (launch < 1) {
		mode = 0;
		_skid(0, 0, 0);
		if (is_player()) {
			_rumble(0, 0);
		}
	} else {
		_skid(1, 0x1a80, (clampi(launch, 0, 0x3c) * 2 * throttle) >> 8);
		if (is_player()) {
			_rumble(2, 1);
		}
		launch -= 0x30;
		launch -= brake * 2;
		if (throttle < 0x80) {
			launch -= 0x30;
		}
		I j = launch >> 10;
		yaw_tgt += ((I)rng->randi() & 3) > 1 ? j : -j;
		if ((I)rng->randi() & 1) {
			susp_e4[0] += 0x10;
		}
		if ((I)rng->randi() & 1) {
			susp_e4[1] += 0x10;
		}
		if (gear > 1) {
			speed = 0;
			wheel_rpm = 0;
			launch = 0;
		}
	}
}

// --- per-car phases ----------------------------------------------------------------------------------------

// FUN_80026758
void R4CarCore::p0_wheel_spin() {
	wheel_spin = (wheel_spin - mini(speed * 3, 0xc0)) & 0xfff;
	wheel_steer = clampi(wheel_steer, -0x1000, 0x1000);
}

// FUN_8002cab4
void R4CarCore::p1_suspension() {
	I wob = 0;
	I dlon = (speed_prev - speed) * 4;
	I slip = angdiff(is_player() ? vdir : vdir_prev, yaw) << 2;
	if (is_player() && e[5] != 0) {
		wob = (sin_((lift_t & 0x7f) << 5) * lon_acc) / 0x1fc0;
	}
	I latf = slip * (speed < 1000 ? 1 : 1000);
	if (dlon < -0x10) {
		lon_acc -= 0x10;
	} else if (dlon > 0x10) {
		lon_acc += 0x10;
	}
	lon_acc = s16(tsr(lon_acc * 0x1a, 5));
	I q = latf / 0x708;
	if (q < -0x20) {
		lat_acc -= 0x20;
	} else if (q > 0x20) {
		lat_acc += 0x20;
	}
	lat_acc = s16(tsr(lat_acc * 0x18, 5));
	for (int i = 0; i < 4; i++) {
		if (air_t[i] == 0) {
			susp_e4[i] += (i & 1) == 0 ? lat_acc : -lat_acc;
			susp_e4[i] += i < 2 ? lon_acc : -lon_acc;
		} else if (air_t[i] > 0) {
			susp_e4[i] -= 8;
		}
		if (susp_e4[i] > 0x100) {
			susp_e4[i] = 0x100;
		} else if (susp_e4[i] < -0x300) {
			susp_e4[i] = -0x300;
		}
		susp_e4[i] = s16(tsr(susp_e4[i] * 0x18, 5));
	}
	if (lon_acc > 0) {
		susp_e4[2] += wob;
		susp_e4[3] += wob;
	}
	I k = 4 - chassis[6];
	if (k < 1) {
		k = 4;
	}
	vis_1ac = atan2_(o10e, ((susp_e4[0] + susp_e4[1]) - (susp_e4[2] + susp_e4[3])) >> 4) >> 3;
	I v = atan2_(o10c, ((susp_e4[0] + susp_e4[2]) - (susp_e4[1] + susp_e4[3])) >> 4);
	vis_1ae = s16(((v << 14) >> 16) / k);
	if (vis_1ae > 0x20) {
		susp_dc[0] += lat_acc / 0x14;
		susp_dc[2] += tsr(lat_acc, 4);
	} else if (vis_1ae < -0x20) {
		susp_dc[1] += -lat_acc / 0x14;
		susp_dc[3] += tsr(-lat_acc, 4);
	}
	for (int i = 0; i < 4; i++) {
		I s = s16(tsr(susp_dc[i] * 0x16, 5));
		if (s < 1) {
			s = 0;
		} else if (s >= o108 << 3) {
			s = o108 << 3;
		}
		susp_dc[i] = s;
	}
	vis_1a8 = atan2_(o10e, ((susp_dc[0] + susp_dc[1]) - (susp_dc[2] + susp_dc[3])) >> 5);
	vis_1aa = atan2_(o10c, ((susp_dc[0] + susp_dc[2]) - (susp_dc[1] + susp_dc[3])) >> 5);
}

// rec_8002c5b4
void R4CarCore::p2_bounce() {
	if (bounce_on != 0 && bounce_t > 0) {
		bounce_t -= 1;
		if (bounce_t < 1) {
			bounce_on = 0;
			bounce_t = 0;
			if (flags & 0x10) {
				power_cut = 0;
			}
		}
		pos_x -= bounce_x;
		pos_z -= bounce_z;
		bounce_x = s16((bounce_x * 7) >> 3);
		bounce_z = s16((bounce_z * 7) >> 3);
	}
}

// FUN_8002446c
void R4CarCore::p3_integrate() {
	I e8 = 0;
	if (is_player()) {
		e8 = s16(((o10e * speed) / (vmax + 1)) / 2);
		speed_prev = speed;
		vdir_prev = vdir;
	} else {
		vel_x <<= 8;
		vel_z <<= 8;
		e8 = s16((o10e * speed) / (tsr(ai_vmax, 7) + 1));
	}
	pos_x += vel_x;
	pos_z += vel_z;
	r_x = pos_x >> 6;
	r_z = pos_z >> 6;
	M3 a = mul_rz(mul_rx(rot_y(0x800 - yaw), pitch), roll);
	M3 b = mul_rz(mul_rx(rot_y(0x800 - body_yaw), body_pitch), body_roll);
	off40 = mvmva(a, 0, -o108, e8);
	body = mvmva(b, 0, (susp_e4[2] + susp_e4[3]) >> 7, 0);
	off60 = mvmva(b, 0, (susp_dc[2] + susp_dc[3]) >> 3, 0);
	r_x += off40.x;
	r_z += off40.z;
	p_x = r_x >> 2;
	p_z = r_z >> 2;
}

// FUN_80026448
void R4CarCore::p4_track() {
	const R4Path &path = **npath;
	I ns = path.find_segment(p_x, p_z, seg);
	if (ns == seg) {
		return;
	}
	I fwd = path.idx(seg - ns);
	if (fwd < path.n / 2) {
		for (I k = 0; k < fwd; k++) {
			race_dist += path.length(path.idx(seg - k));
		}
	} else {
		I back = path.idx(ns - seg);
		for (I k = 0; k < back; k++) {
			race_dist -= path.length(path.idx(seg + 1 + k));
		}
	}
	seg = ns;
}

// FUN_80022844
void R4CarCore::p5_corners() {
	I s = sin_(yaw);
	I c = cos_(yaw);
	M3 m{ { c, 0, s, 0, 4096, 0, -s, 0, c } };
	for (int i = 0; i < 4; i++) {
		corner[i] = mvmva(m, cx[i], corner[i].y, cz[i]);
	}
}

// FUN_80026f18
void R4CarCore::p6_walls() {
	const R4Path &path = **npath;
	I s = seg;
	I nx = (seg + 1) % path.n;
	I f4 = path.f(s, 0x22);
	I f6 = path.f(s, 0x20);
	I a4 = sin_(f4);
	I a6 = cos_(f4);
	I a8 = sin_(f6);
	I aa = cos_(f6);
	I e2 = 0;
	I c0 = 0;
	I e0 = 0;
	if (f4 == f6) {
		e2 = s16((path.length(s) * a6) >> 12);
		c0 = (a4 * path.length(s)) >> 12;
		e0 = path.f(s, 0x1e);
	} else {
		e2 = path.length(s);
		e0 = path.heading(s);
	}
	bool skew = f4 != f6;
	e2 = maxi(e2, 1);
	e0 += 0x400;
	I dx = s16(p_x - s16(path.x[s]));
	I dz = s16(p_z - s16(path.z[s]));
	I ca = cos_(e0);
	I sa = sin_(e0);
	I along = clampi((ca * dx + sa * dz) >> 12, -0x8000, 0x7fff);
	I lt = clampi((-sa * dx + ca * dz) >> 12, -0x8000, 0x7fff);
	I lat98 = 0;
	if (skew) {
		I t = dv(lt * a4, a6);
		I den = (e2 - t) + dv(lt * a8, aa);
		along = den != 0 ? ((along - t) * e2) / den : along;
		lat98 = lt;
	} else {
		lat98 = lt - (c0 * along) / e2;
	}
	along = clampi(along, 0, e2);
	I frac = (along << 10) / e2;
	I vmax_c = 0;
	I vmin_c = 0;
	I imax = 0;
	I imin = 0;
	for (int i = 0; i < 4; i++) {
		I px = dx + (corner[i].x >> 2);
		I pz = dz + (corner[i].z >> 2);
		I b0 = (-sa * px + ca * pz) >> 12;
		if (b0 > vmax_c) {
			vmax_c = b0;
			imax = i + 1;
		} else if (b0 < vmin_c) {
			vmin_c = b0;
			imin = i + 1;
		}
	}
	I wl0 = path.f(s, 0x18) + path.f(s, 0x2e);
	I wr0 = path.f(s, 0x1a) + path.f(s, 0x2c);
	I wl = s16((((path.f(nx, 0x18) + path.f(nx, 0x2e)) - wl0) * frac) >> 10) + wl0;
	I wr = s16((((path.f(nx, 0x1a) + path.f(nx, 0x2c)) - wr0) * frac) >> 10) + wr0;
	I hit = 0;
	I pen = 0;
	if (vmin_c < -wl) {
		pen = s16(vmin_c + wl);
		lat98 -= pen;
		hit = imin;
	} else if (wr < vmax_c) {
		pen = s16(vmax_c - wr);
		lat98 -= pen;
		hit = imax;
	}
	if (hit > 0) {
		I ox = (-sa * pen) >> 12;
		I oz = (ca * pen) >> 12;
		pos_x += ox * -0x100;
		pos_z += oz * -0x100;
		r_x = pos_x >> 6;
		r_z = pos_z >> 6;
	}
	I dh = s16(path.heading(nx) - path.heading(s));
	if (dh > 0x400) {
		dh -= 0x1000;
	} else if (dh <= -0x401) {
		dh = -dh - 0x1000;
	}
	path_h = s16(path.heading(s) + ((dh * along) >> 10));
	along_frac = (along << 10) / e2;
	I wdiv = lat98 < 0 ? wl : wr;
	lat_norm = wdiv != 0 ? s16((lat98 << 10) / wdiv) : 0;
	lat = lat98;
	seg_remain = e2 - along;
	lap_pos_prev = lap_pos;
	I lp = race_dist + seg_remain + path.lap_length;
	lap_pos = lp - dv(lp, path.lap_length) * path.lap_length;
	if (lap_pos < 0) {
		lap_pos += path.lap_length;
	}
	wall_hit = hit;
}

void R4CarCore::_wall_response() {
	if (wall_hit & 7) {
		shake(2);
		_bounce(wall_hit);
	}
	if (wall_hit == 0) {
		return;
	}
	I a = angdist(0x800 - path_h, vdir);
	a = ((a - 0x400) * 3) / 5;
	if (speed > 0xa0) {
		I k = 0;
		if (!is_player()) {
			k = (speed * 0x1e) / ((ai_vmax >> 8) + 1);
		} else {
			if (speed > 0x2f8) {
				power_cut = 0x80;
			}
			k = (speed * 0x3a) / (vmax + 1);
			drift_e -= 5000;
			wheel_rpm = (wheel_rpm * (100 - ((k * cos_(a)) >> 12))) / 100;
		}
		speed = s16((speed * (100 - tsr(k * cos_(a), 12))) / 100);
	}
}

// FUN_8002c3b0
void R4CarCore::_bounce(I w) {
	bounce_on = 1;
	I b = s16(0x800 - (path_h & 0xffff));
	I u = (lat < 0 ? (b - 0x400) : (b + 0x400)) & 0xfff;
	I bx = 0;
	I bz = 0;
	if (w < 3) {
		I m = 0;
		if (speed < 0x321) {
			m = speed < 0xf0 ? 0x1e : 0xc;
		} else {
			m = mini(speed, 0x708);
			m = tsr(m * sin_(angdist(b, vdir)), 16) + 4;
		}
		bx = sin_(u) * m;
		bz = cos_(u) * m;
		bounce_t = 0x1e;
	} else {
		bx = sin_(u) << 3;
		bz = cos_(u) << 3;
		bounce_t = 0xf;
	}
	bounce_x = s16(bx >> 4);
	bounce_z = s16(bz >> 4);
	if (is_player()) {
		I pan = cos_(angdist(b, vdir)) >> 6;
		_sfx(0x21, w < 3 ? 100 : 0x32, (lat < 0 ? -pan : pan) + 0x40);
	}
}

void R4CarCore::_surface_loss() {
	if (speed > 800 && air == 0) {
		for (int i = 0; i < 4; i++) {
			if (surf[i] != 0) {
				speed -= 4;
				if (surf[i] == 2) {
					speed += 4;
				}
				if (bump_t == 0) {
					bump_t = 10;
				}
			}
		}
	}
}

// FUN_8002c650
void R4CarCore::shake(int64_t kind) {
	shake_type = kind;
	if (kind == 2 || kind == 8) {
		I a = kind == 2 ? angdist(path_h, yaw) : 0x400;
		if (a > 0x400) {
			a = 0x800 - a;
		}
		if (speed < 0x140) {
			shake_amp = 0;
		} else {
			shake_amp = s16(tsr((speed - 0x140) * a, 12));
		}
		shake_t = 0x1e;
		shake_amp = -shake_amp;
		if (is_player()) {
			I m = absi(shake_amp);
			_rumble(2, m < 100 ? 0 : (m < 300 ? 1 : 2));
		}
	} else if (kind == 1) {
		shake_t = 0x1e;
		shake_amp = s16(air_land << 3);
		if (is_player()) {
			_rumble(2, 0);
		}
	}
}

// FUN_8002c7a4
void R4CarCore::p8_shake() {
	if (shake_type == 0) {
		if (is_player()) {
			_rumble(bump_t != 0 ? 1 : 0, 1);
		}
		if (bump_t != 0) {
			I amp = bump_t * (s16(speed) >> 2);
			I v = tsr(sin_((bump_t * 0x3000) / 0x1e) * tsr(amp, 7), 11);
			if (air == 0) {
				vis_1b6 = s16(v);
			}
			vis_1ae += vis_1b6;
			bump_t -= 1;
			return;
		}
		vis_1b6 = 0;
		return;
	}
	shake_t = (shake_t - 1) & 0xff;
	if (shake_type == 1 && shake_t == 0x1d && is_player()) {
		_sfx(0x28, mini(air_land << 2, 100), 0x40);
	}
	if (shake_t == 0) {
		shake_type = 0;
		vis_1b4 = 0;
		vis_1b6 = 0;
		vis_1b0 = 0;
		vis_1b2 = 0;
	}
	I i4 = shake_t * shake_amp;
	I i6 = tsr(i4, 7);
	I i2 = tsr(sin_((shake_t * 0x3000) / 0x1e) * i6, 11);
	switch (shake_type) {
		case 2:
		case 8:
			if (air == 0) {
				vis_1b6 = s16(i2);
			}
			vis_1ae += vis_1b6;
			break;
		case 3:
			vis_1b4 = s16(i2 + i6);
			vis_1ac += vis_1b4;
			break;
		case 1:
		case 5:
			vis_1b0 = s16(i2 + i6);
			vis_1b2 = s16((i2 + tsr(i6, 1)) / 2);
			vis_1ac += tsr(vis_1b0, 2);
			vis_1ae += vis_1b2;
			break;
		default:
			break;
	}
}

// FUN_80027c10
void R4CarCore::p9_heights() {
	const R4Path &path = **npath;
	const std::vector<int32_t> *hp = path.h;
	surf = { 0, 0, 0, 0 };
	p_x = r_x >> 2;
	p_z = r_z >> 2;
	I wx[4] = { 0, 0, 0, 0 };
	I wz[4] = { 0, 0, 0, 0 };
	I slot[4] = { 0, 0, 0, 0 };
	// (PackedInt32Array in the GDScript: 32-bit)
	for (int k = 0; k < 4; k += 2) {
		for (int j = 0; j < 2; j++) {
			wx[k + j] = w32(p_x + (corner[k + j].x >> 2));
			wz[k + j] = w32(p_z + (corner[k + j].z >> 2));
		}
		I mx = (wx[k] + wx[k + 1]) / 2;
		I mz = (wz[k] + wz[k + 1]) / 2;
		I w = path.find_segment(mx, mz, wseg[k]);
		slot[k] = w32(w);
		slot[k + 1] = w32((w + 1) % path.n);
		wseg[k] = w;
		wseg[k + 1] = w;
	}
	for (int k = 0; k < 4; k += 2) {
		I s = slot[k];
		I nx = slot[k + 1];
		I f4 = hp[17][s];
		I f6 = hp[16][s];
		I a4 = sin_(f4);
		I a6 = cos_(f4);
		I a8 = sin_(f6);
		I aa = cos_(f6);
		I e2 = 0;
		I c0 = 0;
		I e0 = 0;
		bool planar = f4 == f6;
		if (planar) {
			e2 = s16((hp[14][s] * a6) >> 12);
			c0 = s16((a4 * hp[14][s]) >> 12);
			e0 = hp[15][s];
		} else {
			e2 = hp[14][s];
			e0 = hp[9][s];
		}
		e2 = maxi(e2, 1);
		e0 += 0x400;
		I ca = cos_(e0);
		I sa = sin_(e0);
		I dy = (I)hp[8][nx] - hp[8][s];
		I dbank = (I)hp[11][nx] - hp[11][s];
		I dwr = (I)hp[13][nx] - hp[13][s];
		I dwl = (I)hp[12][nx] - hp[12][s];
		for (int j = 0; j < 2; j++) {
			int wi = k + j;
			I dx = s16(wx[wi] - s16(path.x[s]));
			I dz = s16(wz[wi] - s16(path.z[s]));
			I along = clampi((ca * dx + sa * dz) >> 12, -0x8000, 0x7fff);
			I lt = clampi((-sa * dx + ca * dz) >> 12, -0x8000, 0x7fff);
			if (!planar) {
				I t = dv(lt * a4, a6);
				I den = (e2 - t) + dv(lt * a8, aa);
				if (den != 0) {
					along = ((along - t) * e2) / den;
				}
			} else {
				lt = lt - (c0 * along) / e2;
			}
			I frac = (along << 10) / e2;
			I bank = hp[11][s] + s16((dbank * frac) >> 10);
			I wr = hp[13][s] + s16((dwr * frac) >> 10);
			I wl = s16(hp[12][s] + ((dwl * frac) >> 10));
			I side = 0;
			I ex = 0;
			if (wr < lt) {
				side = 1;
				ex = s16(lt - wr);
				lt = wr;
			} else if (lt < -wl) {
				side = 2;
				ex = s16(-(lt + wl));
				lt = -wl;
			}
			I ee = 0;
			if (side != 0) {
				I sd = side - 1;
				I cw = hp[26 + sd][s] + s16((((I)hp[26 + sd][nx] - hp[26 + sd][s]) * frac) >> 10);
				I cs = hp[28 + sd][s] + s16((((I)hp[28 + sd][nx] - hp[28 + sd][s]) * frac) >> 10);
				I f2 = 0;
				if (ex < cw) {
					f2 = ex;
				} else {
					ex -= cw;
					I vs = hp[24 + sd][s] + s16((((I)hp[24 + sd][nx] - hp[24 + sd][s]) * frac) >> 10);
					ee = s16((vs * ex * 0x800) >> 16);
					if (sd != 0) {
						ee = -ee;
					}
					f2 = cw;
					surf[wi] = hp[20 + sd][s] & 0xff;
				}
				I f0 = s16((cs * f2 * 0x800) >> 16);
				if (sd != 0) {
					f0 = -f0;
				}
				ee += f0;
			}
			_wheel_h[wi] = s16(ee + hp[8][s] + s16((dy * frac) >> 10) + s16((bank * lt) >> 5));
		}
	}
}

// FUN_80028aec
void R4CarCore::p10_attitude() {
	I dh[4] = { 0, 0, 0, 0 };
	for (int i = 0; i < 4; i++) {
		I g = _wheel_h[i];
		if (wseg_prev[i] != wseg[i] && air_t[i] == 0 && _jump_check(i)) {
			air_y0[i] = g;
		}
		I t = air_t[i];
		if (t < 1) {
			corner[i].y = g;
			dh[i] = 0;
		} else {
			I y = air_y0[i] + air_vy[i] * t + (t * t * 0x800) / 900;
			corner[i].y = y;
			if (y < g || air_t[i] < 2) {
				air_t[i] += 1;
			} else {
				corner[i].y = g;
				if (i == 0) {
					air_land = air_t[0];
					shake(1);
				}
				air_t[i] = 0;
				air ^= (I)1 << i;
			}
			dh[i] = w32(s16(corner[i].y - g));
		}
		wseg_prev[i] = wseg[i];
	}
	vis_1a8 = s16(vis_1a8 + atan2_(o10e, ((dh[0] + dh[1]) - (dh[2] + dh[3])) >> 3));
	I sr = atan2_(o10c, ((dh[0] + dh[2]) - (dh[1] + dh[3])) >> 3);
	I fr = (((corner[0].y + corner[1].y) - (corner[2].y + corner[3].y)) >> 1) * 0x14;
	I rear = (corner[2].y + corner[3].y) >> 1;
	vis_1aa = s16(vis_1aa + sr);
	r_y = fr / o10e + rear;
	I gr = (_wheel_h[2] + _wheel_h[3]) >> 1;
	I gf = (((_wheel_h[0] + _wheel_h[1]) - (_wheel_h[2] + _wheel_h[3])) >> 1) * 0x14;
	ring_i &= 0xf;
	I b8 = (ring_i + 6) & 0xf;
	I bc = (ring_i + 12) & 0xf;
	I c0 = (ring_i + 2) & 0xf;
	cc_y = gf / o10e + gr;
	ring_p[ring_i] = atan2_(o10e, ((corner[0].y + corner[1].y) - (corner[2].y + corner[3].y)) >> 3);
	ring_r[ring_i] = atan2_(o10c, ((corner[0].y + corner[2].y) - (corner[1].y + corner[3].y)) >> 3);
	sum164 = s16(sum164 + ring_p[ring_i] - ring_p[b8]);
	sum166 = s16(sum166 + ring_r[ring_i] - ring_r[b8]);
	pitch = s16(sum164) / 10;
	roll = s16(sum166) / 10;
	sum168 = s16(sum168 + ring_p[bc] - ring_p[c0]);
	sum16a = s16(sum16a + ring_r[bc] - ring_r[c0]);
	body_yaw = yaw;
	body = V3(body.x + r_x, body.y + r_y, body.z + r_z);
	r_x += off40.x;
	r_y += off40.y;
	body.x += off40.x;
	r_z += off40.z;
	body_pitch = s16(sum168 / 10 + (vis_1ac >> 1));
	body_roll = s16(vis_1ae + sum16a / 10);
	body.y += off40.y;
	body.z += off40.z;
	cc_y += off40.y;
	p_x = r_x >> 2;
	ring_i += 1;
	p_z = r_z >> 2;
	p_y = r_y >> 2;
}

// FUN_8002d03c
bool R4CarCore::_jump_check(int i) {
	if (speed > 799) {
		const std::unordered_map<I, I> &tbl = backward ? npath->jumps_reverse : npath->jumps_forward;
		auto it = tbl.find(wseg_prev[i]);
		if (it != tbl.end()) {
			I v = it->second;
			air_t[i] = 1;
			air_vy[i] = s16(-((v * speed) / 0xaf0));
			air ^= (I)1 << i;
			return true;
		}
	}
	return false;
}

// FUN_8002c598
void R4CarCore::push(int64_t x, int64_t z) {
	bounce_on = 2;
	bounce_x = s16(x);
	bounce_z = s16(z);
	bounce_t = 0xf;
}

// --- phase 7 -----------------------------------------------------------------------------------------------

struct P2 {
	I x, y;
};

// FUN_80038a70: centroid, the 4 corners, the 4 edge midpoints
static void contact_points(const R4CarCore *c, I dx, I dz, P2 *p) {
	P2 q[4];
	for (int i = 0; i < 4; i++) {
		q[i] = { s16(c->corner[i].x + dx), s16(c->corner[i].z + dz) };
	}
	p[0] = { (q[0].x + q[1].x + q[2].x + q[3].x) >> 2, (q[0].y + q[1].y + q[2].y + q[3].y) >> 2 };
	for (int i = 0; i < 4; i++) {
		p[1 + i] = q[i];
	}
	static const int pr[4][2] = { { 0, 1 }, { 0, 2 }, { 1, 3 }, { 2, 3 } };
	for (int i = 0; i < 4; i++) {
		p[5 + i] = { (q[pr[i][0]].x + q[pr[i][1]].x) >> 1, (q[pr[i][0]].y + q[pr[i][1]].y) >> 1 };
	}
}

// FUN_800389d4
static bool inside_quad(const P2 *q, const P2 &pt) {
	static const int edges[4][2] = { { 3, 4 }, { 4, 2 }, { 2, 1 }, { 1, 3 } };
	for (int k = 0; k < 4; k++) {
		const P2 &a = q[edges[k][0]];
		const P2 &b = q[edges[k][1]];
		if (nclip(a.x, a.y, b.x, b.y, pt.x, pt.y) < 0) {
			return false;
		}
	}
	return true;
}

void R4CarCore::collide_v(Object *a, const Array &cars) {
	std::vector<R4CarCore *> v;
	v.reserve(cars.size());
	for (int64_t i = 0; i < cars.size(); i++) {
		v.push_back(Object::cast_to<R4CarCore>((Object *)cars[i]));
	}
	collide(Object::cast_to<R4CarCore>(a), v);
}

// FUN_80038b74
void R4CarCore::collide(R4CarCore *a, const std::vector<R4CarCore *> &cars) {
	I lap = a->npath->lap_length;
	for (R4CarCore *b : cars) {
		if (b == a) {
			continue;
		}
		I dlat = absi(b->lat - a->lat);
		I dl = md(b->lap_pos + lap - a->lap_pos, lap);
		I dy = absi(b->p_y - a->p_y);
		if (!((b->air == a->air || dy < 0x1a) && dlat < 100 && (dl < 200 || lap - 200 < dl) && dy < 0x3c)) {
			continue;
		}
		I dx = b->r_x - a->r_x;
		I dz = b->r_z - a->r_z;
		P2 pts[2][9];
		contact_points(a, 0, 0, pts[0]);
		contact_points(b, dx, dz, pts[1]);
		for (int pass_ = 0; pass_ < 2; pass_++) {
			int other = pass_ ^ 1;
			int k = 0;
			bool last = false;
			while (k < 9) {
				last = inside_quad(pts[pass_], pts[other][k]);
				if (last) {
					contacts += 1;
					R4CarCore *x = pass_ == 0 ? a : b;
					R4CarCore *y = pass_ == 0 ? b : a;
					x->touched += 1;
					y->touched += 1;
					I s = sin_(-x->yaw);
					I c = cos_(-x->yaw);
					I ox = 0;
					I oz = 0;
					I rx = tsr(dx * c + dz * s, 12);
					I rz = tsr(-dx * s + dz * c, 12);
					if (pass_ == 1) {
						ox = dx;
						oz = dz;
						rx = tsr(-((dx + dz) * c), 12);
						rz = tsr(-((dz - dx) * s), 12);
					}
					I ang = 0x400 - atan2_(rx, rz);
					I side = 0;
					if (ang < -x->o122 || x->o122 < ang) {
						side = 1;
					} else if (ang <= -x->o120 || x->o120 <= ang) {
						side = 2;
					}
					I pa = atan2_(other != 0 ? dx : -dx, other != 0 ? dz : -dz);
					I pbx = sin_(0xc00 - pa) << 4;
					I pbz = cos_(0xc00 - pa) << 4;
					const P2 pt = pts[other][k];
					I l6c = pt.x - (pbx >> 6) - ox;
					I l64 = pt.y - (pbz >> 6) - oz;
					I l70 = pt.x - ox;
					I l68 = pt.y - oz;
					I p1x = (l6c * c + l64 * s) >> 12;
					I p1z = (-l6c * s + l64 * c) >> 12;
					I p0x = (l70 * c + l68 * s) >> 12;
					I p0z = (-l70 * s + l68 * c) >> 12;
					I u = atan2_(p1x - p0x, p1z - p0z) & 0xfff;
					I arr[4] = { atan2_(x->cx[1] - p0x, x->cz[1] - p0z) & 0xfff,
						atan2_(x->cx[0] - p0x, x->cz[0] - p0z) & 0xfff,
						atan2_(x->cx[2] - p0x, x->cz[2] - p0z) & 0xfff,
						atan2_(x->cx[3] - p0x, x->cz[3] - p0z) & 0xfff };
					int ed = 0;
					while (ed < 3) {
						if (arr[ed] <= u && u <= arr[ed + 1]) {
							break;
						}
						if (ed == 2) {
							ed = 3;
						}
						ed += 1;
					}
					I depth = 0;
					I span = 0;
					if ((ed & 1) == 0) {
						span = p1z - p0z;
						depth = (ed < 4 ? (I)x->cz[ed] : x->o122) - p0z;
					} else {
						span = p1x - p0x;
						depth = x->cx[0] - p0x;
					}
					span = absi(span);
					depth = absi(depth);
					if (span == 0 || span < depth) {
						pbx >>= 6;
						pbz >>= 6;
					} else {
						pbx = (pbx / span) * depth;
						pbz = (pbz / span) * depth;
					}
					I cosv = cos_(angdist(x->vdir, y->vdir));
					y->pos_x -= pbx;
					y->pos_z -= pbz;
					y->r_x -= pbx >> 6;
					y->r_z -= pbz >> 6;
					y->wall_hit |= 8;
					if (side < 2) {
						x->push(-pbx, -pbz);
						y->push(pbx, pbz);
						R4CarCore *w = side == 0 ? x : y;
						R4CarCore *zc = side == 0 ? y : x;
						if (!w->is_player()) {
							if (w->speed > 0) {
								zc->speed = maxi(0, (zc->speed + tsr(w->speed * cosv, 12)) / 2);
								if (w->speed > 0xf0 || zc->flags > 0xf) {
									w->speed = (zc->speed * -99) / 100;
								}
							}
						} else {
							if (w->speed > 0xf0) {
								a->power_cut = 0x40;
							}
							w->drift_e -= 5000;
							w->wheel_rpm = (w->wheel_rpm * 0x5c) / 100;
							zc->speed = maxi(0, (zc->speed + tsr(w->speed * cosv, 12)) / 2);
							if (w->speed > 0xf0) {
								w->speed = (zc->speed * 0x5f) / 100;
							}
						}
					} else {
						x->push(-pbx >> 1, -pbz >> 1);
						y->push(pbx >> 1, pbz >> 1);
					}
					if (k != 0) {
						if (x->shake_t == 0) {
							x->shake(8);
						}
						if (y->shake_t == 0) {
							y->shake(8);
						}
						if (a->is_player() && a->shake_t == 0x1e) {
							R4CarCore *ws = side != 1 ? x : y;
							I dvv = mini(absi(ws->speed_prev - ws->speed), 0x1ff);
							I pan = (b->lat - a->lat) / 2;
							if (a->backward) {
								pan = -pan;
							}
							a->_sfx(0x21, (dvv >> 3) + 0x3c, clampi(pan + 0x40, 0, 0x7f));
						}
						break;
					}
					dx = b->r_x - a->r_x;
					dz = b->r_z - a->r_z;
					contact_points(b, dx, dz, pts[1]);
				}
				k += 1;
			}
			if (last) {
				break;
			}
		}
	}
}

void R4CarCore::_bind_methods() {
	_bind_fields();
	_bind_rival();
	ClassDB::bind_method(D_METHOD("get_gears"), &R4CarCore::get_gears);
	ClassDB::bind_method(D_METHOD("set_gears", "v"), &R4CarCore::set_gears);
	ADD_PROPERTY(PropertyInfo(Variant::ARRAY, "gears"), "set_gears", "get_gears");
	ClassDB::bind_method(D_METHOD("get_corner"), &R4CarCore::get_corner);
	ClassDB::bind_method(D_METHOD("set_corner", "v"), &R4CarCore::set_corner);
	ADD_PROPERTY(PropertyInfo(Variant::ARRAY, "corner"), "set_corner", "get_corner");
	ClassDB::bind_method(D_METHOD("get_sfx"), &R4CarCore::get_sfx);
	ClassDB::bind_method(D_METHOD("set_sfx", "v"), &R4CarCore::set_sfx);
	ADD_PROPERTY(PropertyInfo(Variant::ARRAY, "sfx"), "set_sfx", "get_sfx");
	ClassDB::bind_method(D_METHOD("get_rng"), &R4CarCore::get_rng);
	ClassDB::bind_method(D_METHOD("set_rng", "v"), &R4CarCore::set_rng);
	// (the two generators made by the constructor: no editor nor storage use, or ClassDB takes those instances for
	// the properties' default values and warns about it; GDScript reads them all the same)
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "rng", PROPERTY_HINT_RESOURCE_TYPE, "RandomNumberGenerator", PROPERTY_USAGE_NONE),
			"set_rng", "get_rng");
	ClassDB::bind_method(D_METHOD("get_rev_rng"), &R4CarCore::get_rev_rng);
	ClassDB::bind_method(D_METHOD("set_rev_rng", "v"), &R4CarCore::set_rev_rng);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "_rev_rng", PROPERTY_HINT_RESOURCE_TYPE, "RandomNumberGenerator",
			PROPERTY_USAGE_NONE), "set_rev_rng", "get_rev_rng");
	ClassDB::bind_method(D_METHOD("get_npath"), &R4CarCore::get_npath);
	ClassDB::bind_method(D_METHOD("set_npath", "v"), &R4CarCore::set_npath);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "npath", PROPERTY_HINT_RESOURCE_TYPE, "R4Path"), "set_npath",
			"get_npath");
	ClassDB::bind_static_method("R4CarCore", D_METHOD("get_contacts"), &R4CarCore::get_contacts);
	ClassDB::bind_static_method("R4CarCore", D_METHOD("set_contacts", "v"), &R4CarCore::set_contacts);
	ClassDB::bind_static_method("R4CarCore", D_METHOD("collide_cars", "a", "cars"), &R4CarCore::collide_v);

	ClassDB::bind_method(D_METHOD("snapshot"), &R4CarCore::snapshot);
	ClassDB::bind_method(D_METHOD("restore", "state"), &R4CarCore::restore);
	ClassDB::bind_method(D_METHOD("is_player"), &R4CarCore::is_player);
	ClassDB::bind_method(D_METHOD("_init_drivetrain"), &R4CarCore::_init_drivetrain);
	ClassDB::bind_method(D_METHOD("_init_chassis", "grid_slot"), &R4CarCore::_init_chassis, DEFVAL(0));
	ClassDB::bind_method(D_METHOD("progress"), &R4CarCore::progress);
	ClassDB::bind_method(D_METHOD("kmh"), &R4CarCore::kmh);
	ClassDB::bind_method(D_METHOD("start_launch"), &R4CarCore::start_launch);
	ClassDB::bind_method(D_METHOD("step"), &R4CarCore::step);
	ClassDB::bind_method(D_METHOD("drive"), &R4CarCore::drive);
	ClassDB::bind_method(D_METHOD("phase", "ph"), &R4CarCore::phase);
	ClassDB::bind_method(D_METHOD("after_phases"), &R4CarCore::after_phases);
	ClassDB::bind_method(D_METHOD("line_target"), &R4CarCore::line_target);
	ClassDB::bind_method(D_METHOD("shake", "kind"), &R4CarCore::shake);
	ClassDB::bind_method(D_METHOD("push", "x", "z"), &R4CarCore::push);
	ClassDB::bind_method(D_METHOD("p3_integrate"), &R4CarCore::p3_integrate);
	ClassDB::bind_method(D_METHOD("p5_corners"), &R4CarCore::p5_corners);
	ClassDB::bind_method(D_METHOD("p6_walls"), &R4CarCore::p6_walls);
	ClassDB::bind_method(D_METHOD("p9_heights"), &R4CarCore::p9_heights);
	ClassDB::bind_method(D_METHOD("p10_attitude"), &R4CarCore::p10_attitude);
}
