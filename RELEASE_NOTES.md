# R4GE 1.0.0: release notes

R4GE is a port of *Ridge Racer Type 4* in the Godot engine. The cars, courses, physics,
rival AI and Grand Prix rules are the game's own.

## Display and rendering

- **High res.** 1280×720 up to 3840×2160, windowed or full screen, in 16:9.
- **High frame rate.** Uncapped or limited frame rate (a separate limit for the menus), vertical sync Off / On /
  Adaptive, and an FPS counter. The physics keeps the original tick, and the display is interpolated in between.
- **Light trails and HUD bloom.** Tail-light trails with adjustable intensity and length, and a soft glow on the lit
  HUD gauges.

## Racing

- **Hood view**, a new camera. It is placed on each car from its shape, and can be
  adjusted with Numpad, 4-6 : back/forward, 2-8 : up/down, 7 : save position, 9 : load saved position, 5 : reset to default.
- **Rear view** L1/Circle by default.
- **Camera orbit** around the car with the right stick.
- **HUD choice** Classic, Modern (PRC) or Modern (DRT). The HUD can be hidden during a race with Select button.
- **Front wheels** New 3D model with original textures, that follow the car's path instead of the raw steering input.
- **Smooth front wheel** in Options > Games. Follow the car's path instead of the raw steering input 
  (only visual, no handling change)

## Controls

- **Gamepads**: a classic layout (buttons) or a modern one (triggers), with per-player settings. 
  An option sends the left stick as a neGcon (+20% steering).
  On first launch, the first pad connected is assigned to player 1.
- **Steering wheels**, with axis and button detection and force feedback (Logitech, Thrustmaster, Fanatec,
  Moza…), neGcon mode always on with steering Wheels.

## Modes

- **VS BATTLE**: up to 4 players on one screen, a split screen either top/bottom or left/right, and up to 8 cars.
- **LINK BATTLE**: two players over a local network or the Internet. It replaces the link cable.
- **Benchmark**: a scripted race that measures performance with the current settings.
- **Garage**: a progress dashboard showing Grand Prix won, the cars collected, the trophies, records and Extra Trials.
- **PAC-MAN** unlocked in Time Attack once all 16 Extra Trials are won (new rule, can be change).

## Menus, music and sound

- **Redesigned menus** with light-trail outlines, a main menu with a live lounge background.
- **Music player**: menu and race playlists, with the game's 15 songs plus **your own music** (`.mp3`, `.ogg`,
  `.wav`). You can order and shuffle them, and skip to the next song during a race (R1, short press: next song, long press: random track).
- **Your own stickers** (`.png`, `.jpg`) for the car decals.
- **Announcer**: each call can be turned on or off.
- **Volumes**: separate settings for the race (engines, effects, announcer), the music and the menu sounds.

## Installation

- The game's data is built once from your disc image (`R4.bin`, about 1 to 2 minutes) into `R4.pck`. After that,
  the disc image is no longer needed.
- Windows and Linux builds are provided. A GPU with Vulkan support is required.
