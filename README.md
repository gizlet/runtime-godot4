# gizlet/runtime-godot4

Shared Godot 4.3 ARM64 Linux export template runtime (`io.gizlet.runtime-godot4`) for Gizlet OS PortMaster ports.

Built reproducibly with **Bazel + `@gizlet_os`** inside a Debian `forky` (`20261208T000000Z`) arm64 sysroot as a Gizlet Schema 3 `kind = "runtime"` package sharing Gizlet OS `Runtime 1` (`runtime = 1`).

## Features & Layout

- **Engine**: Godot `4.3-stable` ARM64 `template_release` with OpenGL ES 3 (`opengl3=yes`, `vulkan=no`), Wayland (`wayland=yes`), X11 (`x11=yes`), ALSA + PulseAudio sowrap (`alsa=yes`, `pulseaudio=yes`), udev joypad hotplug (`udev=yes`), 3D enabled, and lean fallback text server (`module_text_server_fb_enabled=yes`, `module_text_server_adv_enabled=no`).
- **PortMaster mount aliases**: `godot_4.3.squashfs`, `godot_4.2.squashfs`, `godot_4.4.squashfs`.
- **Executable layout inside `runtime.sqfs`**:
  - Canonical binary: `godot_4.3`
  - PortMaster compatibility symlinks: `godot43.aarch64`, `godot42.aarch64`, `godot422.aarch64`, `godot44.aarch64`, `godot441.aarch64`, `godot_4.2`, `godot_4.4`, `godot4`, `godot`, `bin/godot4`, `bin/godot_4.3`, `bin/godot43.aarch64`, `usr/bin/godot4`, `usr/bin/godot_4.3`.
- **Runtime 1 alignment**: Zero duplicate `libc6`, `ld-linux-aarch64.so.1`, `libstdc++6`, `libgcc_s`, Mesa (`libEGL*`, `libGLES*`, `libgbm*`, `libdrm*`, `dri/*`), ALSA (`libasound*`), `libudev*`, `libwayland-client*`, `libX11*`, or `libSDL2*`. Ships only tiny non-Runtime-1 Wayland/X11 client helper libraries (`libwayland-cursor0`, `libwayland-egl1`, `libxkbcommon0`, `libxcursor1`, `libxext6`, `libxfixes3`, `libxi6`, `libxinerama1`, `libxrandr2`, `libxrender1`) resolved via `DT_RUNPATH=$ORIGIN/lib` after `LD_LIBRARY_PATH` (Runtime 1).
- **Non-root verified**: Smoke-tested under UID `20001` / GID `20001` with `PR_SET_NO_NEW_PRIVS=1` running a Godot 4.3 `.pck` headless GDScript scene.

## Development

```sh
./scripts/dev.sh build     # Build Godot 4.3 ARM64 payload in forky sysroot
./scripts/dev.sh test      # Run packaging unit tests + krun VM smoke test
./scripts/dev.sh package   # Build runtime.sqfs and package Schema 3 .gzl
./scripts/dev.sh smoke     # Verify packaged .gzl checksums, manifest, and VM smoke test
./scripts/dev.sh sources   # Generate NOTICE.md and corresponding -source.tar in dist/sources/
./scripts/ci.sh            # Full CI pipeline
```
