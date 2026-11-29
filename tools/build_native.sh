#!/bin/bash
# The native module (GDExtension, not in the game: an accelerator; without it the game runs its GDScript): native/src
# built against godot-cpp (pinned below, cloned into native/godot-cpp, not in git) and the running Godot's own API
# (godot --dump-extension-api), into godot_r4/bin/libr4native.<platform>.<config>.<arch>.so (.dll for Windows,
# cross-compiled with MinGW-w64: native/mingw-w64.cmake).
#   tools/build_native.sh [release|debug] [linux|windows]     (JOBS=N: N compile jobs, all the cores by default)
set -e
cd "$(dirname "$0")/.."
LAB=$PWD
CFG=${1:-release}
PLAT=${2:-linux}
GODOT_CPP_COMMIT=ed79ed472127e86f619d0ecc1274a943278d5257
if [ ! -d native/godot-cpp ]; then
	git clone --filter=blob:none https://github.com/godotengine/godot-cpp native/godot-cpp
fi
git -C native/godot-cpp checkout -q "$GODOT_CPP_COMMIT"
mkdir -p native/build
if [ ! -f native/build/extension_api.json ]; then
	tmp=$(mktemp -d)
	(cd native/build && XDG_DATA_HOME="$tmp" XDG_CONFIG_HOME="$tmp" godot --headless --dump-extension-api --quit >/dev/null 2>&1)
	rm -rf "$tmp"
fi
BT=Release
TGT=template_release
[ "$CFG" = debug ] && BT=Debug && TGT=template_debug
DIR="native/build/$CFG"
TC=()
if [ "$PLAT" = windows ]; then
	DIR="native/build/windows-$CFG"
	TC=(-DCMAKE_TOOLCHAIN_FILE="$LAB/native/mingw-w64.cmake")
fi
cmake -S native -B "$DIR" -G Ninja -DCMAKE_BUILD_TYPE=$BT -DGODOTCPP_TARGET=$TGT -DR4_CONFIG=$CFG "${TC[@]}" \
	-DGODOTCPP_CUSTOM_API_FILE="$LAB/native/build/extension_api.json"
cmake --build "$DIR" -j"${JOBS:-$(nproc)}"
