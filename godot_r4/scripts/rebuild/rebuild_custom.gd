## The recreation's own cars (tools/godot_custom_cars.py; the Time Attack's team "Custom"): a street car's car.json
## with the handling (engine block) of another car, as car_<entry>/car.json (its other files its base car's: AssetPath
## reads them through custom_cars.json), its index.json item. After RebuildCars.
class_name RebuildCustom
extends RefCounted

## stage, entry, base team car (its street version the body), car whose handling it takes
const CARS := [[3, "0869", "0229", "0189"], [4, "0794", "0154", "0114"]]


static func run(rb: R4Rebuild) -> bool:
	var ip := rb.out.path_join("cars/index.json")
	var index: Array = JSON.parse_string(FileAccess.get_file_as_string(ip))
	index = index.filter(func(c): return not c.get("custom", false))
	var by := {}
	for c: Dictionary in index:
		by[c["entry"]] = c
	var aliases := {}
	for e: Array in CARS:
		var street: String = by[e[2]]["paint_entry"]
		var car: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(rb.out.path_join("cars/car_%s/car.json" % street)))
		var donor: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(rb.out.path_join("cars/car_%s/car.json" % e[3])))
		car["entry"] = e[1]
		car["engine"] = donor["engine"]
		car["custom"] = true
		rb.write_json("cars/car_%s/car.json" % e[1], car)
		var item: Dictionary = (by[street] as Dictionary).duplicate()
		item.merge({"entry": e[1], "grip": donor["engine"][5], "custom": true, "base": street, "paint_entry": e[1], "stage": e[0]}, true)
		index.append(item)
		aliases[e[1]] = street
	rb.write_json("cars/index.json", index)
	rb.write_json("cars/custom_cars.json", aliases)
	return true
