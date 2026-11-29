/* r4_ffb: the steering wheel's force feedback for the Godot recreation (Godot has no force feedback API).
 *
 * The game sends the Jog Con's motor a direction and a strength (0-15) every frame (FUN_80022d0c, FUN_8004bf74);
 * the race (WheelInput) turns them into a signed force and a "hold" (the motor braked: direction 0) and writes them
 * here, one line per 30 Hz frame, on standard input; this plays them on the wheel through SDL3's haptic API as a
 * constant force (the motor's push) and a damper (its brake).
 *
 * Commands (one per line):
 *   LIST                 the haptic devices: "DEV <index> <constant 0/1> <damper 0/1> <name>", then "END"
 *   OPEN <name part>     open the first device whose name holds <name part> (any device with a constant force
 *                        when empty): "OK <name>" then "FEAT <constant 0/1> <damper 0/1>", or "ERR <why>" (no
 *                        damper, as the Linux driver of a Logitech G25 / G27 / G29: the game makes the hold itself,
 *                        a constant force against the wheel's turning)
 *   GAIN <0-100>         the overall strength
 *   F <force> <hold>     force -32767..32767 (+ = to the right), hold 0..32767 (the damper's strength)
 *   STOP                 every effect off
 *   QUIT                 (or the end of standard input) everything off, exit
 *   DRYPAD <hat> <btn>   (--dry only) the d-pad and buttons 11-14 as the wheel's, for the tests
 * With no F for 250 ms (the game paused, stalled or gone) the force drops to 0.
 *
 * The wheel's d-pad: Godot gives a joystick's hat as buttons 11-14 (a pad's d-pad), the numbers of its own buttons
 * 11-14 (a Logitech G25 has 19 or more): the two cannot be told apart there. OPEN also opens the joystick of the same
 * name (SDL keeps its hats and buttons apart) and every change prints
 *   PAD <hat> <btn>      hat: its first hat (SDL_HAT_*: 1 up, 2 right, 4 down, 8 left); btn: buttons 11-14 held
 *                        (bit 0 button 11 .. bit 3 button 14)
 * after "JOY <buttons> <hats>" (its counts; "JOY 0 0" none of that name). The helper runs with the force feedback off
 * too (the game sends F 0 0) for that.
 *
 * SDL's HIDAPI drivers are off (the system's driver plays the forces): the wheel keeps its driver's range.
 * --dry: no device ("FEAT 1 0": no damper); every F prints "PLAY <force> <hold>" (tests).
 * Build: gcc -O2 r4_ffb.c $(pkg-config --cflags --libs sdl3) -o ../../bin/r4_ffb
 */
#include <SDL3/SDL.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static SDL_Mutex *lock;
static char pending[64][128];
static int n_pending;
static bool in_eof;

static int SDLCALL reader(void *unused)
{
	char line[128];
	(void)unused;
	while (fgets(line, sizeof line, stdin)) {
		line[strcspn(line, "\r\n")] = 0;
		SDL_LockMutex(lock);
		if (n_pending < 64)
			SDL_strlcpy(pending[n_pending++], line, sizeof line);
		SDL_UnlockMutex(lock);
	}
	SDL_LockMutex(lock);
	in_eof = true;
	SDL_UnlockMutex(lock);
	return 0;
}

static SDL_Haptic *hap;
static SDL_Joystick *joy;
static int pad_hat = -1, pad_btn = -1;      /* the last PAD printed (-1: none yet) */
static int dry_hat, dry_btn;
static bool dry_open;
static SDL_HapticEffectID constant_id = -1, damper_id = -1;
static bool dry;

static void close_device(void)
{
	if (joy)
		SDL_CloseJoystick(joy);
	joy = NULL;
	pad_hat = pad_btn = -1;
	if (hap) {
		SDL_StopHapticEffects(hap);
		SDL_CloseHaptic(hap);
	}
	hap = NULL;
	constant_id = damper_id = -1;
}

static void list_devices(void)
{
	int n = 0;
	SDL_HapticID *ids = SDL_GetHaptics(&n);
	for (int i = 0; i < n; i++) {
		SDL_Haptic *h = SDL_OpenHaptic(ids[i]);
		Uint32 f = h ? SDL_GetHapticFeatures(h) : 0;
		printf("DEV %d %d %d %s\n", i, (f & SDL_HAPTIC_CONSTANT) != 0, (f & SDL_HAPTIC_DAMPER) != 0,
		       SDL_GetHapticNameForID(ids[i]) ? SDL_GetHapticNameForID(ids[i]) : "?");
		if (h)
			SDL_CloseHaptic(h);
	}
	SDL_free(ids);
	printf("END\n");
}

/* the joystick named as the wheel (its first one holding `part`; with none, the first with a hat): its d-pad */
static void open_joystick(const char *part)
{
	int n = 0;
	SDL_JoystickID *ids = SDL_GetJoysticks(&n);
	for (int i = 0; i < n && !joy; i++) {
		const char *name = SDL_GetJoystickNameForID(ids[i]);
		if (*part && (!name || !SDL_strcasestr(name, part)))
			continue;
		SDL_Joystick *j = SDL_OpenJoystick(ids[i]);
		if (j && (*part || SDL_GetNumJoystickHats(j) > 0))
			joy = j;
		else if (j)
			SDL_CloseJoystick(j);
	}
	SDL_free(ids);
	printf("JOY %d %d\n", joy ? SDL_GetNumJoystickButtons(joy) : 0, joy ? SDL_GetNumJoystickHats(joy) : 0);
}

/* PAD when the d-pad or buttons 11-14 changed */
static void read_pad(void)
{
	int hat = 0, btn = 0;
	if (dry) {
		if (!dry_open)
			return;
		hat = dry_hat;
		btn = dry_btn;
	} else if (joy) {
		SDL_UpdateJoysticks();
		if (SDL_GetNumJoystickHats(joy) > 0)
			hat = SDL_GetJoystickHat(joy, 0) & 0xf;
		for (int b = 0; b < 4; b++)
			if (11 + b < SDL_GetNumJoystickButtons(joy) && SDL_GetJoystickButton(joy, 11 + b))
				btn |= 1 << b;
	} else {
		return;
	}
	if (hat != pad_hat || btn != pad_btn) {
		pad_hat = hat;
		pad_btn = btn;
		printf("PAD %d %d\n", hat, btn);
	}
}

static void open_device(const char *part)
{
	close_device();
	if (dry) {
		printf("OK dry\nFEAT 1 0\nJOY 19 1\n");
		dry_open = true;
		return;
	}
	open_joystick(part);
	int n = 0;
	SDL_HapticID *ids = SDL_GetHaptics(&n);
	for (int i = 0; i < n && !hap; i++) {
		const char *name = SDL_GetHapticNameForID(ids[i]);
		if (*part && (!name || !SDL_strcasestr(name, part)))
			continue;
		SDL_Haptic *h = SDL_OpenHaptic(ids[i]);
		if (!h)
			continue;
		if (!(SDL_GetHapticFeatures(h) & SDL_HAPTIC_CONSTANT)) {
			SDL_CloseHaptic(h);
			continue;
		}
		hap = h;
		printf("OK %s\n", name ? name : "?");
	}
	SDL_free(ids);
	if (!hap) {
		printf("ERR no force feedback device%s%s\n", *part ? " named " : "", part);
		return;
	}
	Uint32 f = SDL_GetHapticFeatures(hap);
	/* the game's force is the only one: the wheel's own centring spring off */
	if (f & SDL_HAPTIC_AUTOCENTER)
		SDL_SetHapticAutocenter(hap, 0);
	SDL_HapticEffect e;
	SDL_zero(e);
	e.type = SDL_HAPTIC_CONSTANT;
	e.constant.direction.type = SDL_HAPTIC_CARTESIAN;
	e.constant.direction.dir[0] = 1;
	e.constant.length = SDL_HAPTIC_INFINITY;
	constant_id = SDL_CreateHapticEffect(hap, &e);
	if (constant_id >= 0)
		SDL_RunHapticEffect(hap, constant_id, 1);
	if (f & SDL_HAPTIC_DAMPER) {
		SDL_zero(e);
		e.type = SDL_HAPTIC_DAMPER;
		e.condition.direction.type = SDL_HAPTIC_CARTESIAN;
		e.condition.direction.dir[0] = 1;
		e.condition.length = SDL_HAPTIC_INFINITY;
		damper_id = SDL_CreateHapticEffect(hap, &e);
		if (damper_id >= 0)
			SDL_RunHapticEffect(hap, damper_id, 1);
	}
	printf("FEAT %d %d\n", constant_id >= 0, damper_id >= 0);
}

static int last_force = 0x7fffffff, last_hold = -1;

static void play(int force, int hold)
{
	force = SDL_clamp(force, -32767, 32767);
	hold = SDL_clamp(hold, 0, 32767);
	if (force == last_force && hold == last_hold)
		return;
	last_force = force;
	last_hold = hold;
	if (dry) {
		printf("PLAY %d %d\n", force, hold);
		return;
	}
	if (!hap)
		return;
	SDL_HapticEffect e;
	if (constant_id >= 0) {
		SDL_zero(e);
		e.type = SDL_HAPTIC_CONSTANT;
		e.constant.direction.type = SDL_HAPTIC_CARTESIAN;
		e.constant.direction.dir[0] = 1;
		e.constant.length = SDL_HAPTIC_INFINITY;
		e.constant.level = (Sint16)force;
		SDL_UpdateHapticEffect(hap, constant_id, &e);
	}
	if (damper_id >= 0) {
		SDL_zero(e);
		e.type = SDL_HAPTIC_DAMPER;
		e.condition.direction.type = SDL_HAPTIC_CARTESIAN;
		e.condition.direction.dir[0] = 1;
		e.condition.length = SDL_HAPTIC_INFINITY;
		e.condition.right_sat[0] = e.condition.left_sat[0] = (Uint16)(hold * 2);
		e.condition.right_coeff[0] = e.condition.left_coeff[0] = (Sint16)hold;
		SDL_UpdateHapticEffect(hap, damper_id, &e);
	}
}

int main(int argc, char **argv)
{
	for (int i = 1; i < argc; i++)
		if (!strcmp(argv[i], "--dry"))
			dry = true;
	setvbuf(stdout, NULL, _IOLBF, 0);
	/* the system's driver, not SDL's own HIDAPI ones: SDL 3.4's Logitech one (lg4ff) set the wheel's range back to
	 * 900 degrees (SDL_HIDAPI_LG4FF_RANGE's default) over the driver's, and took the pads' devices */
	SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI, "0");
	if (!SDL_Init(SDL_INIT_HAPTIC | SDL_INIT_JOYSTICK)) {
		printf("ERR %s\n", SDL_GetError());
		if (!dry)
			return 1;
	}
	lock = SDL_CreateMutex();
	SDL_DetachThread(SDL_CreateThread(reader, "stdin", NULL));
	Uint64 last_f = SDL_GetTicks();
	bool quit = false;
	while (!quit) {
		char cmds[64][128];
		int n;
		SDL_LockMutex(lock);
		n = n_pending;
		memcpy(cmds, pending, sizeof(cmds[0]) * n);
		n_pending = 0;
		quit = in_eof;
		SDL_UnlockMutex(lock);
		for (int i = 0; i < n; i++) {
			char *c = cmds[i];
			int a, b;
			if (sscanf(c, "F %d %d", &a, &b) == 2) {
				play(a, b);
				last_f = SDL_GetTicks();
			} else if (!strcmp(c, "LIST")) {
				list_devices();
			} else if (!strncmp(c, "OPEN", 4)) {
				open_device(c[4] == ' ' ? c + 5 : "");
				last_force = 0x7fffffff;
			} else if (sscanf(c, "GAIN %d", &a) == 1) {
				if (hap && (SDL_GetHapticFeatures(hap) & SDL_HAPTIC_GAIN))
					SDL_SetHapticGain(hap, SDL_clamp(a, 0, 100));
			} else if (!strcmp(c, "STOP")) {
				play(0, 0);
			} else if (!strcmp(c, "QUIT")) {
				quit = true;
			} else if (dry && sscanf(c, "DRYPAD %d %d", &a, &b) == 2) {
				dry_hat = a;
				dry_btn = b;
			}
		}
		if (SDL_GetTicks() - last_f > 250)
			play(0, 0);
		read_pad();
		SDL_Delay(2);
	}
	play(0, 0);
	close_device();
	SDL_Quit();
	return 0;
}
