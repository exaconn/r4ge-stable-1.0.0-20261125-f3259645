#!/bin/bash
# Runs the test suite (tests/suite.txt) or the tests given, several at once.
#
#   tests/run_suite.sh                              the whole suite
#   tests/run_suite.sh fixes_test:-- --notitle ...   some tests (each argument a line of suite.txt)
#
# A line of suite.txt: [realtime] [headless] name[:-- args] [& name[:-- args] ...]
#   - "a & b": started together, one job (the two sides of a LINK BATTLE);
#   - "realtime": the test runs at the real pace. The others get --fixed-fps 60: each frame advances 1/60 s of game
#     time whatever it took, so a race goes as fast as the machine renders it (frame for frame the same run, the
#     30 Hz ticks two frames apart as on a 60 Hz screen). Real-time is for the tests that wait on what goes at the
#     clock's pace: the sound (heard by its position), the mouse's timings, the costs measured in ms;
#   - "headless": nothing drawn (--headless: no window, no GPU), for the tests that picture nothing.
#
# Each test runs in a sandbox so it never shows up on the desktop nor takes the focus, and no real input reaches
# it: an invisible compositor on the GPU (gamescope headless, 1000 Hz so it caps nothing), no gamepad (/dev/input
# empty, /dev/hidraw* -> /dev/null), its own X socket dir and processes (all killed with it); the network and the
# files are shared. Each has its own user:// (XDG_DATA_HOME = tests/logs/run/<log>/, its captures kept there): it
# starts as on a first launch (no settings), the tests don't meet each other's files, and the player's own game
# data is never touched (checked: a warning if it changed during the run).
#
# Variables: JOBS=tests at once (4: the lab server's shared memory, an AMD iGPU; the drawn ones also wait for the
# player's game to be closed, and on an NVIDIA GPU for its BAR1, see run_one: one drawn test at a time on a GTX 1080 Ti); VIS=1 the windows on the desktop instead (no sandbox; JOBS=1 then advised);
# FAST=0 every test at the real pace; HZ=the compositor's refresh (1000: caps nothing; 240: a 240 Hz screen, for the
# V-Sync); RES=WxH (1280x720); TO=seconds per test (400); AD=audio driver (Dummy);
# DD=display driver; TAG=log name suffix; GODOT=binary (godot); GARGS=more Godot arguments (before -s).
#
# Logs: tests/logs/<log>.log (<log>: the test's name, then _2, _3 for the same test again in the list, + TAG), the
# summary in tests/logs/suite_<date>.txt in the list's order; tests/logs/times.txt keeps each one's time, the
# longest started first the next time. tests/logs is ignored by git and by Godot. One run at a time (a lock).
# The counts: errors (ERROR, SCRIPT ERROR, the test's own "FAIL" lines), warnings, then the leaks at exit apart; the
# messages naming "expected_error" (provoked on purpose by a test) left out (docs/validation.md).

cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}
U="$HOME/.local/share/godot/app_userdata/R4GE"
L=tests/logs
mkdir -p "$L/run"
[ -e "$L/.gdignore" ] || touch "$L/.gdignore"
exec 9> "$L/.lock"
if ! flock -n 9; then echo "A run is already going on (lock $L/.lock)"; exit 1; fi

# The player's game data, to check it is left alone.
sums() { (cd "$U" 2>/dev/null && find . -maxdepth 1 -type f ! -name '*.png' -exec md5sum {} + | sort); }
BEFORE=$(sums)
# The player's own game running: a Godot process neither a test of this suite nor an editor, or an exported build
# (R4GE.x86_64 / .exe)
player_game() {
	pgrep -a godot | grep -v -e 'res://tests/' | grep -vE ' (--editor|-e)( |$)' | grep -q . || pgrep -f 'R4GE\.(x86_64|exe)' > /dev/null
}
# MiB free in the GPU's BAR1 (999 without nvidia-smi)
bar1_free() { nvidia-smi -q -d MEMORY 2>/dev/null | awk '/BAR1/ {b = 1} b && /Free/ {print $3; exit}' | grep . || echo 999; }

BOX=()
BOX2=()
if [ -z "$VIS" ]; then
	W=${RES:-1280x720}
	BOX=(bwrap --dev-bind / / --unshare-pid --die-with-parent --proc /proc --tmpfs /dev/input)
	BOX2=(env -u WAYLAND_DISPLAY
		gamescope --backend headless -W "${W%x*}" -H "${W#*x}" -w "${W%x*}" -h "${W#*x}" -r "${HZ:-1000}" -- env -u WAYLAND_DISPLAY)
fi

LINES=("$@")
if [ ${#LINES[@]} -eq 0 ]; then
	mapfile -t LINES < <(grep -v '^\s*\(#\|$\)' tests/suite.txt)
fi

# Each test of each line: its log name (the same test again: _2, _3).
declare -A SEEN
JOBLOGS=()
for i in "${!LINES[@]}"; do
	logs=""
	l=${LINES[$i]#realtime }; l=${l#headless }
	IFS='&' read -ra parts <<< "$l"
	for p in "${parts[@]}"; do
		p=$(echo "$p" | sed 's/^ *//; s/ *$//'); name=${p%%:*}
		SEEN[$name]=$(( ${SEEN[$name]:-0} + 1 ))
		n=$name; [ "${SEEN[$name]}" -gt 1 ] && n="${name}_${SEEN[$name]}"
		logs+="$n$TAG "
	done
	JOBLOGS[$i]=$logs
done

# One test: in the sandbox, with its own user://. Prints its summary block into $L/run/<log>.sum.
run_one() {
	local spec=$1 log=$2 rt=$3 hl=$4 name args d ff t0 tw rc dt waited=0 box2 try
	name=${spec%%:*}; args=${spec#*:}; [ "$args" = "$spec" ] && args=""
	d="$PWD/$L/run/$log"
	rm -rf "${d:?}" "$L/run/$log.retries"; mkdir -p "$d"
	# real-time: at most 60 frames a second, as on a 60 Hz screen (gamescope's 1000 Hz caps nothing)
	ff="--fixed-fps 60"; { [ -n "$rt" ] || [ "$FAST" = 0 ]; } && ff="--max-fps 60"
	t0=$(date +%s%N)
	for try in 1 2 3; do
		# gamescope crashes (SIGSEGV in libnvidia-glcore, before the game is up) when the BAR1 is short: retried.
		box2=("${BOX2[@]}")
		if [ -n "$hl" ]; then
			box2=(); ff+=" --headless"
		elif [ -z "$VIS" ]; then
			# A drawn test takes ~85 MiB of the GPU's BAR1 (256 MiB on a GTX 1080 Ti, shared with the desktop and the
			# player's own game, which asks for more as it goes: a race, ~85 MiB, the editor ~40): when it runs out,
			# gamescope crashes in NVIDIA's driver and the player's editor froze (2026-11-06). So a drawn test waits
			# while the player's game runs (a Godot not of this suite and not an editor), and starts only with BAR_FREE
			# MiB free (185: itself and 100 MiB left over: one drawn test at a time), the next one 5 s later.
			tw=$(date +%s%N)
			( flock 8; while [ "$(bar1_free)" -lt "${BAR_FREE:-185}" ] || player_game; do sleep 2; done; sleep 5 ) \
				8> "$L/.start"
			waited=$(( waited + ($(date +%s%N) - tw) / 1000000000 ))
		fi
		# the sandbox: the /dev/hidraw* present now (a device unplugged during a run: bwrap could not hide its node,
		# "Can't create file /dev/hidraw8", and every test after failed)
		local box=()
		if [ ${#BOX[@]} -gt 0 ]; then
			box=("${BOX[@]}")
			for h in /dev/hidraw*; do [ -e "$h" ] && box+=(--ro-bind-try /dev/null "$h"); done
			box+=(--tmpfs /tmp/.X11-unix --)
		fi
		# the game's window at the sandbox's size (Main: --res, the default resolution 1920 x 1080 since 2026-11-15)
		case " $args " in *" --res="*) ;; *" -- "*) args+=" --res=${RES:-1280x720}" ;; esac   # (Main's; the others: --resolution)
		# shellcheck disable=SC2086  # the arguments are split on spaces on purpose
		# Godot's own exit code kept in a file: gamescope's (a drawn test's) is not Godot's, a test's quit(1) was lost
		rm -f "$d/exit_code"
		XDG_DATA_HOME="$d" "${box[@]}" timeout "${TO:-400}" "${box2[@]}" sh -c '"$@"; echo $? > "$0"' "$d/exit_code" \
			"$G" --path . ${DD:+--display-driver $DD} \
			--resolution "${RES:-1280x720}" --audio-driver "${AD:-Dummy}" --debug $ff $GARGS -s "res://tests/$name.gd" $args \
			> "$L/$log.log" 2>&1 < /dev/null
		rc=$?
		[ $rc -eq 0 ] && [ -s "$d/exit_code" ] && rc=$(cat "$d/exit_code")
		# a script error stops in Godot's debugger (--debug), which then quits on the closed input: a failure
		grep -q '^Debugger Break' "$L/$log.log" && [ $rc -eq 0 ] && rc=70
		[ $rc -ne 0 ] && [ -z "$VIS$hl" ] && ! grep -q '^Godot Engine' "$L/$log.log" || break
		echo "(gamescope crashed before the game started, try $try)" >> "$L/run/$log.retries"
	done
	dt=$(( ($(date +%s%N) - t0) / 1000000000 - waited ))   # (its turn to start not counted)
	rm -rf "$d/godot/app_userdata/R4GE/shader_cache" "$d/godot/app_userdata/R4GE/vulkan"
	{
		# the counts without the exit leaks (their own: "leaks objects/resources") and the sandbox's noise (V-Sync,
		# the headless display's keyboard layout)
		local lo lr errs warns
		lo=$(grep -oE '^WARNING: [0-9]+ ObjectDB' "$L/$log.log" | grep -oE '[0-9]+' | head -1)
		lr=$(grep -oE '^ERROR: [0-9]+ resources still in use' "$L/$log.log" | grep -oE '[0-9]+' | head -1)
		# (a message naming "expected_error": one a test provokes on purpose, a file of that name damaged by it)
		errs=$(grep '^ERROR\|^SCRIPT ERROR' "$L/$log.log" | grep -vc 'resources still in use at exit\|Not supported by this display server\|expected_error')
		# a check the test prints as failed (its "FAIL" line), counted with the errors whatever its exit code
		errs=$((errs + $(grep -cE '^ *FAIL\b' "$L/$log.log")))
		warns=$(grep '^WARNING' "$L/$log.log" | grep -vc 'V-Sync mode\|ObjectDB instance.*leaked\|expected_error')
		echo "=== $log: exit $rc  errors $errs  warnings $warns$([ -n "$lo$lr" ] && echo "  leaks ${lo:-0}/${lr:-0}")  time ${dt}s$([ $waited -gt 0 ] && echo " (+${waited}s waiting)")$([[ $ff == --max-fps* ]] && echo '  (real-time)')"
		[ -e "$L/run/$log.retries" ] && echo "  (gamescope restarted $(wc -l < "$L/run/$log.retries") time(s))"
		# what remains once the exit leaks and the sandbox's V-Sync fallback are set aside
		grep -E "^(ERROR|SCRIPT ERROR|WARNING| *FAIL\b)" -A4 "$L/$log.log" | grep -v "V-Sync mode" | grep -E "^(ERROR|SCRIPT ERROR|WARNING|  | *FAIL\b)" \
			| grep -vE "ObjectDB|resources still|Not supported by this display|expected_error|at: (cleanup|clear|swap_chain_resize|keyboard_get_keycode)" | head -12
	} > "$L/run/$log.sum"
	echo "$log $dt" >> "$L/run/times.new"
}

# A line: its tests started together.
run_line() {
	local line=$1 rt="" hl="" logs p k=0
	read -ra logs <<< "$2"
	[[ $line == realtime\ * ]] && rt=1 && line=${line#realtime }
	[[ $line == headless\ * ]] && hl=1 && line=${line#headless }
	IFS='&' read -ra parts <<< "$line"
	for p in "${parts[@]}"; do
		p=$(echo "$p" | sed 's/^ *//; s/ *$//')
		run_one "$p" "${logs[$k]}" "$rt" "$hl" &
		k=$((k + 1))
	done
	wait
	for p in "${logs[@]}"; do cat "$L/run/$p.sum"; done
}

# The longest first (times of the last runs), the others after in the list's order.
ORDER=$(for i in "${!LINES[@]}"; do
	t=0; for lg in ${JOBLOGS[$i]}; do s=$(awk -v n="$lg" '$1 == n {print $2}' "$L/times.txt" 2>/dev/null | tail -1); t=$(( t > ${s:-0} ? t : ${s:-0} )); done
	echo "$t $i"; done | sort -k1,1nr -k2,2n -s | awk '{print $2}')

rm -f "$L/run/times.new"
SUM="$L/suite_$(date +%Y-%m-%d_%H%M%S).txt"
T0=$(date +%s)
echo "${#LINES[@]} lines, ${JOBS:-4} at once, $(date '+%F %T'), $([ -n "$VIS" ] && echo desktop || echo sandbox)$([ "$FAST" = 0 ] && echo ', real-time')"
trap 'kill $(jobs -p) 2>/dev/null' EXIT
trap 'exit 130' INT TERM HUP
running=0
for i in $ORDER; do
	if [ "$running" -ge "${JOBS:-4}" ]; then wait -n; running=$((running - 1)); fi
	( run_line "${LINES[$i]}" "${JOBLOGS[$i]}" > "$L/run/line_$i.out"; head -1 "$L/run/line_$i.out" | cut -c1-100 ) &
	running=$((running + 1))
done
wait

{
	echo "${#LINES[@]} lines, ${JOBS:-4} at once, $(date '+%F %T'), $(( $(date +%s) - T0 ))s in all"
	for i in "${!LINES[@]}"; do cat "$L/run/line_$i.out"; done
} > "$SUM"
rm -f "$L"/run/line_*.out
# times kept: the new ones over the old
cat "$L/times.txt" "$L/run/times.new" 2>/dev/null | awk '{t[$1] = $2} END {for (n in t) print n, t[n]}' | sort > "$L/times.tmp"
mv "$L/times.tmp" "$L/times.txt"; rm -f "$L/run/times.new"

echo "-----"; grep -v '^===' "$SUM" | head -1; grep -c '^=== .*exit 0 ' "$SUM" | sed 's/$/ tests exit 0/'
grep '^=== ' "$SUM" | grep -v 'exit 0 ' | sed 's/^/FAILED /'
grep -vE '^(===|[0-9]+ lines)' "$SUM" | grep -E '^(ERROR|SCRIPT ERROR|WARNING| *FAIL\b)' | sort | uniq -c
[ "$(sums)" = "$BEFORE" ] || echo "WARNING: the player's game data in $U changed during the run"
echo "ALLDONE ($SUM)"
