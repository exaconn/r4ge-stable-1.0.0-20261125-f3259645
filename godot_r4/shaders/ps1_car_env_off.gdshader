// The car's reflection pass left out (CarView.set_env_off): its faces outside the screen.
shader_type spatial;
render_mode unshaded;

void vertex() {
	POSITION = vec4(0.0, 0.0, 2.0, 1.0);
}
