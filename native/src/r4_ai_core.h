// R4AiCore: the AI context of FUN_8004a488 (scripts/rival_ai.gd: RivalAI extends it) and the per-frame loop of the
// cars (step_cars). `cars`, `players`, `rivals` are the GDScript's arrays (the same objects: R4CarCore); the native
// lists are rebuilt from them at each step.
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <vector>

#include "r4_car_core.h"
#include "r4_math.h"

namespace godot {


class R4AiCore : public RefCounted {
	GDCLASS(R4AiCore, RefCounted)

protected:
	static void _bind_methods();

public:
	typedef r4::I I;
	struct Entry {
		I idx;
		I prog;
		R4CarCore *car;
	};

	Ref<R4CarCore> player;
	Array players;   // the players' cars (the first is `player`)
	Array cars;      // player first, then rivals 1..7 (then the other players)
	Array rivals;
	std::vector<std::pair<I, I>> line;   // racing line offset per segment
	std::vector<I> dirs[2];              // RivalCar._line_dir per segment: [the path's, the racing line's]
	std::vector<r4::i32> rubber;
	std::vector<r4::i32> overtake_t;
	I player_along = 0;
	I gap = 0;
	I near_gap = 0;
	std::vector<Entry> order;
	bool gp = true;
	bool ghost = false;

	std::vector<R4CarCore *> v_cars, v_players, v_rivals;
	void sync();

	Ref<R4CarCore> get_player() const { return player; }
	void set_player(const Ref<R4CarCore> &p) { player = p; }
	Array get_players() const { return players; }
	void set_players(const Array &p) { players = p; }
	Array get_cars() const { return cars; }
	void set_cars(const Array &p) { cars = p; }
	Array get_rivals() const { return rivals; }
	void set_rivals(const Array &p) { rivals = p; }
	Array get_line() const;
	void set_line(const Array &p);
	PackedInt32Array get_rubber() const;
	void set_rubber(const PackedInt32Array &p);
	PackedInt32Array get_overtake_t() const;
	void set_overtake_t(const PackedInt32Array &p);
	int64_t get_player_along() const { return player_along; }
	void set_player_along(int64_t v) { player_along = v; }
	int64_t get_gap() const { return gap; }
	void set_gap(int64_t v) { gap = v; }
	int64_t get_near_gap() const { return near_gap; }
	void set_near_gap(int64_t v) { near_gap = v; }
	Array get_order() const;
	bool get_gp() const { return gp; }
	void set_gp(bool v) { gp = v; }
	bool get_ghost() const { return ghost; }
	void set_ghost(bool v) { ghost = v; }

	const std::vector<I> &line_dirs(R4CarCore *r, bool on_line);
	static I _along(R4CarCore *c);
	void _prepare();
	void update(int64_t race_state);
	void after_phases();
	I factor(R4CarCore *r);
	I rubber_blend(R4CarCore *r);
	void blend(R4CarCore *r, I f);
	I nearest_ahead(R4CarCore *r);
	I decide(R4CarCore *r, I idx);
	void step_cars(int64_t race_state);
};

} // namespace godot
