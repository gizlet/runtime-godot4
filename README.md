# gizlet/runtime-godot4

Shared Godot 4.4.1 ARM64 Linux export template runtime (`io.gizlet.runtime-godot4`) for Gizlet OS — usable directly as a Schema 3 `runner` (via `bin/launch` and `runtime-westonpack`) or mounted as a shared runtime for legacy PortMaster ports.

Built reproducibly with **Bazel + `@gizlet_os`** inside a Debian `forky` (`20261208T000000Z`) arm64 sysroot as a Gizlet Schema 3 `kind = "runtime"` package sharing Gizlet OS `Runtime 1` (`runtime = 1`).

## Direct Runner Usage

Godot 4 games can target `io.gizlet.runtime-godot4` directly in `gizlet.toml` without `runtime-pm`:

```toml
[[packages]]
runner = "github.com/gizlet/runtime-godot4"
entry = "game.pck"
args = ["--gptk=controls.gptk"]
```

- **Entry binary**: `bin/launch` (static `aarch64-unknown-linux-musl` binary placed alongside `runtime.sqfs` inside the `.gzl`), declaring `runtimes = ["github.com/gizlet/runtime-westonpack"]`.
- **Runner protocol**: `bin/launch run --dir=<dir> --entry=<relpath> --save=<save_dir> [-- [--gptk=<relpath>] [--no-weston] <godot_args...>]`. Runner options are accepted before `--` and as leading options after `--` (stopping at a second `--` or the first unrecognized flag).
- **`--gptk=<relpath>`**: optionally spawns Runtime 1's `bin/gptokeyb2 godot_4.4 -c <file>` (resolving `<relpath>` inside `--dir`, or `GIZLET_APP_DIR` if separate, and preloading `lib/libinterpose.aarch64.so` on `gptokeyb2` only), forwarding `SIGTERM`/`SIGINT`/`SIGHUP` and cleanly terminating `gptokeyb2` when Godot exits.
- **`--no-weston` / `--headless`**: skips `westonwrap.sh` and launches `godot_4.4` directly via Runtime 1. Otherwise `westonwrap.sh drm gl kiosk system` is used, with `WESTON_DISABLE_XWAYLAND=1` set automatically unless already configured or `--display-driver x11` is passed.
- **Legacy PortMaster compatibility**: `mount_names` (`godot_4.3.squashfs`, `godot_4.2.squashfs`, `godot_4.4.squashfs`) and `runtime.sqfs` contents remain unchanged for `io.gizlet.runtime-pm` ports.

## Features & Layout

- **Engine**: Godot `4.4.1-stable` ARM64 `template_release` with OpenGL ES 3 (`opengl3=yes`, `vulkan=no`), Wayland (`wayland=yes`), X11 (`x11=yes`), ALSA + PulseAudio sowrap (`alsa=yes`, `pulseaudio=yes`), udev joypad hotplug (`udev=yes`), 3D enabled, and lean fallback text server (`module_text_server_fb_enabled=yes`, `module_text_server_adv_enabled=no`). Uses PCK format v2 / GDScript tokenizer v100 and natively accepts Godot 4.2, 4.3, and 4.4 exported `.pck` packages.
- **System fonts**: Godot loads `libfontconfig.so.1` dynamically through sowrap. Ports using `runtime-westonpack` inherit its library path and Fontconfig configuration, which includes the Runtime 1 fonts in `/data/device/runtime/1/share/fonts`. This enables system font lookup and fallback for missing glyphs, including Chinese. Headless ports can still start without Fontconfig. The runtime package revision is independent of the upstream engine version.
- **Wayland startup**: The template includes the [upstream initialization fix](https://github.com/godotengine/godot/commit/ab205a78ce4e93689e96ab5f67c5e89ec59f6ac2). The event thread starts after the initial registry and seat roundtrips. To test on hardware, launch a Wayland port through Weston repeatedly, verify the menu responds to input on each run and exit back to the launcher. The headless PCK test does not exercise the Wayland event loop.
- **PortMaster mount aliases**: `godot_4.3.squashfs`, `godot_4.2.squashfs`, `godot_4.4.squashfs`.
- **Executable layout inside `runtime.sqfs`**:
  - Canonical binary: `godot_4.4`
  - PortMaster compatibility symlinks: `godot44.aarch64`, `godot441.aarch64`, `godot43.aarch64`, `godot42.aarch64`, `godot422.aarch64`, `godot_4.4.1`, `godot_4.3`, `godot_4.2`, `godot_4.2.2`, `godot4`, `godot`, `bin/godot4`, `bin/godot_4.4`, `bin/godot_4.3`, `bin/godot_4.2`, `bin/godot44.aarch64`, `bin/godot43.aarch64`, `usr/bin/godot4`, `usr/bin/godot_4.4`, `usr/bin/godot_4.3`.
- **Runtime 1 alignment**: Zero duplicate `libc6`, `ld-linux-aarch64.so.1`, `libstdc++6`, `libgcc_s`, Mesa (`libEGL*`, `libGLES*`, `libgbm*`, `libdrm*`, `dri/*`), ALSA (`libasound*`), `libudev*`, `libwayland-client*`, `libX11*`, or `libSDL2*`. Ships only tiny non-Runtime-1 Wayland/X11 client helper libraries (`libwayland-cursor0`, `libwayland-egl1`, `libxkbcommon0`, `libxcursor1`, `libxext6`, `libxfixes3`, `libxi6`, `libxinerama1`, `libxrandr2`, `libxrender1`) resolved via `DT_RUNPATH=$ORIGIN/lib` after `LD_LIBRARY_PATH` (Runtime 1).
- **Non-root verified**: Smoke-tested under UID `20001` / GID `20001` with `PR_SET_NO_NEW_PRIVS=1` running Godot 4.2, 4.3, and 4.4 `.pck` headless GDScript scenes.

## Development

```sh
./scripts/dev.sh build     # Build Godot 4.4.1 ARM64 payload in forky sysroot
./scripts/dev.sh test      # Run packaging unit tests + krun VM smoke test
./scripts/dev.sh package   # Build runtime.sqfs and package Schema 3 .gzl
./scripts/dev.sh smoke     # Verify packaged .gzl checksums, manifest, and VM smoke test
./scripts/dev.sh sources   # Generate NOTICE.md and corresponding -source.tar in dist/sources/
./scripts/ci.sh            # Full CI pipeline
```
