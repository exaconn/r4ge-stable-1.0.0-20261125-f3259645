## The race setups of R4.BIN 0751-0758 (one per course 1, 3 ... 15; tools/r4_tables.py race_setups), as the lab's
## assets/tables/race_setups_0751-0758.json: child 000's seven segment tables (counts s16 at 0, pointers s32 at 0x10:
## bump_forward, bump_reverse and final_lap_cue {segment, value} s16 pairs; the others {seg_from, seg_to s16, value
## s32}), child 001 the AI's racing line (s16 dx, dz per segment, 8 bytes), child 002 the start grid, child 003 the
## intro cameras, screen filters, lighting rigs and TV cameras. The parts the steps need, read on demand.
class_name RebuildSetups
extends RefCounted

const NAMES := ["bump_forward", "bump_reverse", "reverb_depth", "lighting_presets", "side_echo", "unused_table5",
		"final_lap_cue"]


## Setup k (0..7: entry 751 + k) segment tables: {name: [{segment, value}] or [{seg_from, seg_to, value}]}.
static func segment_tables(rb: R4Rebuild, k: int) -> Dictionary:
	var d0 := rb.arc.leaf("%04d/000" % (751 + k))
	var tables := {}
	for t in 7:
		var n := d0.decode_s16(2 * t)
		var p := d0.decode_s32(0x10 + 4 * t)
		var l := []
		for j in n:
			if t in [0, 1, 6]:
				l.append({"segment": d0.decode_s16(p + 4 * j), "value": d0.decode_s16(p + 4 * j + 2)})
			else:
				l.append({"seg_from": d0.decode_s16(p + 8 * j), "seg_to": d0.decode_s16(p + 8 * j + 2),
						"value": d0.decode_s32(p + 8 * j + 4)})
		tables[NAMES[t]] = l
	return tables


## Setup k's start grid (child 002): s32 start segment, three unread s32, 8 slots {s32 x, z} from 16, s16 headings at 0x50.
static func start_grid(rb: R4Rebuild, k: int) -> Dictionary:
	var d2 := rb.arc.leaf("%04d/002" % (751 + k))
	var slots := []
	for i in 8:
		slots.append({"x": d2.decode_s32(16 + 8 * i), "z": d2.decode_s32(20 + 8 * i)})
	var hd := []
	for i in 8:
		hd.append(d2.decode_s16(0x50 + 2 * i))
	return {"start_segment": d2.decode_s32(0), "unread_words": [d2.decode_s32(4), d2.decode_s32(8), d2.decode_s32(12)],
			"slots": slots, "heading": hd}
