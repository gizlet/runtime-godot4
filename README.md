# gizlet/runtime-godot4

Shared Godot 4.4.1 ARM64 Linux export template runtime (`io.gizlet.runtime-godot4`) for Gizlet OS. Games use it as a direct Schema 3 `runner` through `bin/launch`, which runs under `runtime-westonpack`. It is a Schema 3 `kind = "runtime"` package sharing Gizlet OS `Runtime 1` (`runtime = 1`). It is built with **Bazel + `@gizlet_os`** inside a Debian `forky` arm64 sysroot whose snapshot follows gizlet/os [`runtime/packages.json`](https://github.com/gizlet/os/blob/main/runtime/packages.json).

Invariants for contributors: [AGENTS.md](AGENTS.md). Cross-repo runner contract: [runtimes.md](https://github.com/gizlet/skill/blob/main/skills/gizlet-dev/references/runtimes.md); porting rules: [porting.md](https://github.com/gizlet/skill/blob/main/skills/gizlet-dev/references/porting.md).

## Direct Runner Usage

A Godot 4 game targets the runner in its `gizlet.toml` and points `entry` at its exported `.pck`:

```toml
[[packages]]
target = "aarch64-unknown-linux-gnu"
tier = "lite"
runner = "github.com/gizlet/runtime-godot4" # pulls runtime-westonpack
entry = "game.pck"
args = ["--gptk=controls.gptk"] # omit for native gamepad games
```

- **Entry binary**: `bin/launch`, a static `aarch64-unknown-linux-musl` binary placed alongside `runtime.sqfs` inside the `.gzl`. The package declares `runtimes = ["github.com/gizlet/runtime-westonpack"]`.
- **Runner CLI**: `bin/launch run --dir=<dir> --entry=<relpath> --save=<save_dir> [--gptk=<relpath>] [--no-weston] [-- [--gptk=<relpath>] [--no-weston] <godot_args...>]`. It runs `godot_4.4 --main-pack <entry> <godot_args...>`. Runner options can also be leading options after `--`; parsing stops at a second `--` or the first unrecognized argument, and the rest goes to Godot unchanged.
- **`--gptk=<relpath>`**: starts Runtime 1's `gptokeyb2` with that mapping file (resolved inside `--dir`, falling back to `GIZLET_APP_DIR`), forwards `SIGTERM`/`SIGINT`/`SIGHUP`, and stops `gptokeyb2` when Godot exits.
- **`--no-weston`**, or `--headless` among the Godot args: runs `godot_4.4` directly through Runtime 1. Otherwise Godot runs under `westonwrap.sh drm gl kiosk system`, with `WESTON_DISABLE_XWAYLAND=1` set unless it is already set or `--display-driver x11` is passed.
- `HOME`, `TMPDIR`, the XDG directories and the Mesa shader cache are redirected under `--save`. The full environment and Runtime 1 lookup are described in [AGENTS.md](AGENTS.md#runner-contract).
- **Legacy compatibility**: `mount_names` (`godot_4.3.squashfs`, `godot_4.2.squashfs`, `godot_4.4.squashfs`) and the PortMaster alias symlinks keep existing `io.gizlet.runtime-pm` ports working. `runtime-pm` is frozen, and new ports must not depend on it ([porting.md](https://github.com/gizlet/skill/blob/main/skills/gizlet-dev/references/porting.md)).

## Features & Layout

- **Engine**: Godot `4.4.1-stable` ARM64 `template_release` with OpenGL ES 3 (`opengl3=yes`, `vulkan=no`), Wayland (`wayland=yes`), X11 (`x11=yes`), ALSA + PulseAudio sowrap (`alsa=yes`, `pulseaudio=yes`), udev joypad hotplug (`udev=yes`), 3D enabled, and the lean fallback text server (`module_text_server_fb_enabled=yes`, `module_text_server_adv_enabled=no`). Uses PCK format v2 / GDScript tokenizer v100 and accepts Godot 4.2, 4.3, and 4.4 exported `.pck` packages. The runtime package revision is independent of the upstream engine version.
- **System fonts**: Godot loads `libfontconfig.so.1` dynamically through sowrap; `runtime.sqfs` does not bundle it. Ports running under `runtime-westonpack` inherit its library path and Fontconfig configuration, which includes the Runtime 1 fonts. This enables system font lookup and fallback for missing glyphs, including Chinese. Headless ports can still start without Fontconfig.
- **Wayland startup**: The template includes the [upstream initialization fix](https://github.com/godotengine/godot/commit/ab205a78ce4e93689e96ab5f67c5e89ec59f6ac2) (`engine/wayland-startup.patch`). The event thread starts after the initial registry and seat roundtrips. To test on hardware, launch a Wayland port through Weston repeatedly, verify the menu responds to input on each run and exit back to the launcher. The headless PCK test does not exercise the Wayland event loop.
- **Contents of `runtime.sqfs`**:
  - Canonical binary: `godot_4.4`, with `DT_RUNPATH=$ORIGIN/lib`.
  - PortMaster alias symlinks to it at the root, in `bin/` and in `usr/bin/` (`godot44.aarch64`, `godot43.aarch64`, `godot_4.3`, `godot4`, `godot`, …; full list in `engine/package_godot4.sh`).
  - `lib/`: only small Wayland/X11 client helper libraries that Runtime 1 does not provide (`libwayland-cursor0`, `libwayland-egl1`, `libxkbcommon0`, `libxcursor1`, `libxext6`, `libxfixes3`, `libxi6`, `libxinerama1`, `libxrandr2`, `libxrender1`).
  - Copyright notices under `usr/share/doc/`.
- **Runtime 1 alignment**: glibc, `libstdc++`, Mesa/GLVND, ALSA, SDL, udev, `libwayland-client`, X11/xcb and the other system libraries come from Runtime 1; the build fails if `runtime.sqfs` bundles any of them (list in [AGENTS.md](AGENTS.md#invariants)).
- **Non-root verified**: The smoke test runs Godot 4.2, 4.3, and 4.4 `.pck` headless GDScript scenes as UID/GID `20001` with `PR_SET_NO_NEW_PRIVS=1`.

## Development

```sh
./scripts/dev.sh build     # Build bin/launch and the Godot 4.4.1 ARM64 payload in the forky sysroot
./scripts/dev.sh test      # Packaging unit tests, launch unit tests and krun VM smoke test
./scripts/dev.sh package   # Build runtime.sqfs and package the Schema 3 .gzl into dist/
./scripts/dev.sh smoke     # Verify the packaged .gzl checksums and manifest, then rerun the VM smoke test
./scripts/dev.sh sources   # Generate NOTICE.md and the corresponding -source.tar in dist/sources/
./scripts/ci.sh            # Full CI pipeline (test, package, smoke, sources)
```
