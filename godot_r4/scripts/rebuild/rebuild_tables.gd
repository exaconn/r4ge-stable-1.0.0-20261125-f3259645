## data/tables.json: the EXE's sine quadrant (0x800a6a78, 1025 s16) and arctangent (0x800a249c, 1025 s16) tables
## (tools/godot_export.py export_tables), the AI's: its arctangent (0x800ab418, 1025 s16), the rubber-band curve
## (0x800a0028, 7 x {s16 gap, s16 weight}) and the overtaking table (0x80010f24, 96 s8) (export_ai).
class_name RebuildTables
extends RefCounted


static func run(rb: R4Rebuild) -> bool:
	var ov := []
	for b in rb.exe_bytes(0x80010f24, 96):
		ov.append(b - 256 if b > 127 else b)
	rb.write_json("tables.json", {"sin_q": rb.exe_s16(0x800a6a78, 1025), "atan": rb.exe_s16(0x800a249c, 1025),
			"atan_ai": rb.exe_s16(0x800ab418, 1025), "rubber": rb.exe_s16(0x800a0028, 14), "overtake": ov})
	return true
