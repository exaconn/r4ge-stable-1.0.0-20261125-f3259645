// The native module's entry point: its classes registered at the scene level.
#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

#include "r4_ai_core.h"
#include "r4_archive.h"
#include "r4_car.h"
#include "r4_course.h"
#include "r4_car_core.h"
#include "r4_disc.h"
#include "r4_native.h"
#include "r4_path.h"
#include "r4_seq.h"

using namespace godot;

static void initialize_r4native(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(R4Native);
	GDREGISTER_CLASS(R4Path);
	GDREGISTER_CLASS(R4CarCore);
	GDREGISTER_CLASS(R4AiCore);
	GDREGISTER_CLASS(R4Disc);
	GDREGISTER_CLASS(R4Archive);
	GDREGISTER_CLASS(R4Vram);
	GDREGISTER_CLASS(R4Seq);
	GDREGISTER_CLASS(R4Course);
	GDREGISTER_CLASS(R4Car);
}

static void uninitialize_r4native(ModuleInitializationLevel p_level) {
}

extern "C" {
GDExtensionBool GDE_EXPORT r4native_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_r4native);
	init_obj.register_terminator(uninitialize_r4native);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
