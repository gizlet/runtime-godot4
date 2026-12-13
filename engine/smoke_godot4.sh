#!/bin/bash
# Smoke verification for runtime.sqfs inside the forky VM/namespace:
#   1. Unpacks runtime.sqfs and asserts zero duplicate Runtime 1 libraries,
#      zero absolute/broken symlinks, and expected PortMaster layout + notices.
#   2. Unpacks Runtime 1 fixture and verifies 0 unresolved dynamic symbols AND
#      strict resolution solely from Runtime 1 + runtime.sqfs/lib (zero sysroot
#      fallback) for godot_4.4 and every bundled helper shared library.
#   3. Verifies non-root execution under UID 20001 / GID 20001 with
#      PR_SET_NO_NEW_PRIVS=1 (--version, --help feature flags, PortMaster
#      symlinks).
#   4. Generates Godot 4.2, 4.3, and 4.4 exported .pck files (format v2) and
#      verifies headless GDScript execution across all three version aliases as
#      UID 20001 + NoNewPrivileges, with zero orphan processes left on exit.
set -eu

sqfs=$1
rt1_tar=$2

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

rootfs="$work/rootfs"
rt1="$work/rt1"
mkdir -p "$rt1"

unsquashfs -q -d "$rootfs" "$sqfs"
tar -xzf "$rt1_tar" -C "$rt1"

echo "=== [1/4] Verify runtime.sqfs layout, notices, and zero duplicate Runtime 1 libs ==="
forbidden=$(find "$rootfs" \( \( -type f -o -type l \) \( \
    -name 'libc.so*' -o -name 'ld-linux-aarch64.so*' -o \
    -name 'libm.so*' -o -name 'libmvec.so*' -o -name 'libpthread.so*' -o \
    -name 'libdl.so*' -o -name 'librt.so*' -o -name 'libresolv.so*' -o \
    -name 'libstdc++*' -o -name 'libgcc_s*' -o \
    -name 'libEGL*' -o -name 'libGLES*' -o -name 'libGLX*' -o \
    -name 'libOpenGL*' -o -name 'libGLdispatch*' -o -name 'libglvnd*' -o \
    -name 'libgbm*' -o -name 'libdrm*' -o -name 'libgallium*' -o \
    -name 'libglapi*' -o -name 'libLLVM*' -o \
    -name 'libasound*' -o -name 'libSDL2*' -o -name 'libSDL3*' -o -name 'libSDL*' -o \
    -name 'libudev*' -o -name 'libwayland-client*' -o \
    -name 'libX11*' -o -name 'libxcb*' -o -name 'libXau*' -o -name 'libXdmcp*' -o \
    -name 'libz.so*' -o -name 'libzstd*' -o -name 'libffi*' -o -name 'libexpat*' \
\) \) -o -type d -name 'dri' -o -type d -name 'gconv' -o -type d -name 'alsa-lib')
[ -z "$forbidden" ] || { echo "FAIL: forbidden system libraries in runtime.sqfs: $forbidden" >&2; exit 1; }

abs_links=$(find "$rootfs" -type l -lname '/*')
[ -z "$abs_links" ] || { echo "FAIL: absolute symlinks in runtime.sqfs: $abs_links" >&2; exit 1; }

broken_links=$(find "$rootfs" -type l ! -exec test -e {} \; -print)
[ -z "$broken_links" ] || { echo "FAIL: broken symlinks in runtime.sqfs: $broken_links" >&2; exit 1; }

for req in \
    godot_4.4 \
    godot_4.4.1 \
    godot_4.3 \
    godot_4.2 \
    godot44.aarch64 \
    godot441.aarch64 \
    godot43.aarch64 \
    godot42.aarch64 \
    godot422.aarch64 \
    godot4 \
    godot \
    bin/godot4 \
    bin/godot_4.4 \
    bin/godot_4.3 \
    bin/godot_4.2 \
    bin/godot44.aarch64 \
    bin/godot441.aarch64 \
    bin/godot43.aarch64 \
    bin/godot42.aarch64 \
    usr/bin/godot4 \
    usr/bin/godot_4.4 \
    usr/bin/godot_4.3 \
    lib/libwayland-cursor.so.0 \
    lib/libwayland-egl.so.1 \
    lib/libxkbcommon.so.0 \
    lib/libXcursor.so.1 \
    lib/libXext.so.6 \
    lib/libXfixes.so.3 \
    lib/libXi.so.6 \
    lib/libXinerama.so.1 \
    lib/libXrandr.so.2 \
    lib/libXrender.so.1 \
    usr/share/doc/godot/copyright \
    usr/share/doc/godot/COPYRIGHT.txt \
    usr/share/doc/runtime-godot4/copyright \
    usr/share/doc/libwayland-cursor0/copyright \
    usr/share/doc/libwayland-egl1/copyright \
    usr/share/doc/libxkbcommon0/copyright \
    usr/share/doc/libxcursor1/copyright \
    usr/share/doc/libxext6/copyright \
    usr/share/doc/libxfixes3/copyright \
    usr/share/doc/libxi6/copyright \
    usr/share/doc/libxinerama1/copyright \
    usr/share/doc/libxrandr2/copyright \
    usr/share/doc/libxrender1/copyright; do
    [ -e "$rootfs/$req" ] || { echo "FAIL: missing $req in runtime.sqfs" >&2; exit 1; }
done

echo "=== [2/4] Verify strict Runtime 1 dynamic resolution (zero unresolved & zero sysroot fallback) ==="
check_ld_strict() {
    elf=$1
    ld_out=$(LD_TRACE_LOADED_OBJECTS=1 LD_WARN=yes LD_BIND_NOW=yes \
        "$rt1/lib/ld-linux-aarch64.so.1" --inhibit-cache --library-path "$rt1/lib" "$elf" 2>&1) || {
        echo "FAIL: ld-linux failed on $elf:" >&2
        echo "$ld_out" >&2
        exit 1
    }
    if printf '%s\n' "$ld_out" | grep -qE 'not found|undefined symbol:'; then
        echo "FAIL: unresolved dynamic dependencies or symbols in $elf:" >&2
        echo "$ld_out" >&2
        exit 1
    fi
    # Assert every resolved shared library comes strictly from Runtime 1 or runtime.sqfs/lib.
    bad_paths=$(printf '%s\n' "$ld_out" | awk -v rt1="$rt1/lib/" -v rlib="$rootfs/lib/" '
        /=>/ {
            path = $3
            if (path == "" || path ~ /^\(/) next
            if (index(path, rt1) != 1 && index(path, rlib) != 1) print $0
        }
    ')
    if [ -n "$bad_paths" ]; then
        echo "FAIL: $elf resolved libraries outside Runtime 1 and runtime.sqfs/lib:" >&2
        echo "$bad_paths" >&2
        exit 1
    fi
}

check_ld_strict "$rootfs/godot_4.4"
if ! grep -aFq 'libfontconfig.so.1' "$rootfs/godot_4.4"; then
    echo "FAIL: missing optional Fontconfig loader in Godot export template" >&2
    exit 1
fi
if [ -e "$rootfs/lib/libfontconfig.so.1" ]; then
    echo "FAIL: Fontconfig is provided by the port environment" >&2
    exit 1
fi
echo "godot_4.4 dynamic deps:"
"$rt1/lib/ld-linux-aarch64.so.1" --inhibit-cache --library-path "$rt1/lib" --list "$rootfs/godot_4.4"

for so in "$rootfs"/lib/*.so*; do
    [ -f "$so" ] && [ ! -L "$so" ] || continue
    check_ld_strict "$so"
done
echo "PASS: godot_4.4 and all bundled helper libraries resolve strictly from Runtime 1 + runtime.sqfs/lib"

# Also check all sowrap-loaded SONAMEs exist across Runtime 1 + runtime.sqfs/lib.
for soname in \
    libEGL.so.1 \
    libGLESv2.so.2 \
    libasound.so.2 \
    libudev.so.1 \
    libwayland-client.so.0 \
    libwayland-cursor.so.0 \
    libwayland-egl.so.1 \
    libxkbcommon.so.0 \
    libX11.so.6 \
    libXcursor.so.1 \
    libXext.so.6 \
    libXfixes.so.3 \
    libXi.so.6 \
    libXinerama.so.1 \
    libXrandr.so.2 \
    libXrender.so.1; do
    if [ ! -e "$rt1/lib/$soname" ] && [ ! -e "$rootfs/lib/$soname" ]; then
        echo "FAIL: expected runtime/sowrap library $soname missing from Runtime 1 and runtime.sqfs/lib" >&2
        exit 1
    fi
done

echo "=== [3/4] Verify non-root execution (UID 20001 + NoNewPrivileges) ==="
mkdir -p "$work/home/.config" "$work/home/.local/share" "$work/cache/mesa"
chmod 0755 "$work"
chmod -R a+rX "$rootfs" "$rt1"
chown -R 20001:20001 "$work/home" "$work/cache"

cat > "$work/run_unpriv.py" <<'PY'
import ctypes
import os
import sys

PR_SET_NO_NEW_PRIVS = 38
os.setgroups([])
os.setgid(20001)
os.setuid(20001)

libc = ctypes.CDLL(None, use_errno=True)
if libc.prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0:
    err = ctypes.get_errno()
    raise SystemExit(f"prctl(PR_SET_NO_NEW_PRIVS) failed: errno={err}")

assert os.getuid() == 20001 and os.geteuid() == 20001, (os.getuid(), os.geteuid())
assert os.getgid() == 20001 and os.getegid() == 20001, (os.getgid(), os.getegid())
with open("/proc/self/status", "r", encoding="utf-8") as fh:
    status = fh.read()
assert "NoNewPrivs:\t1\n" in status, status

os.execv(sys.argv[1], sys.argv[1:])
PY
chmod 0755 "$work/run_unpriv.py"

run_rt1_unpriv() {
    env -i \
        PATH="/usr/bin:/bin" \
        HOME="$work/home" \
        XDG_CONFIG_HOME="$work/home/.config" \
        XDG_DATA_HOME="$work/home/.local/share" \
        XDG_CACHE_HOME="$work/cache" \
        MESA_SHADER_CACHE_DIR="$work/cache/mesa" \
        __EGL_VENDOR_LIBRARY_DIRS="$rt1/share/glvnd/egl_vendor.d" \
        LIBGL_DRIVERS_PATH="$rt1/lib/dri" \
        GBM_BACKENDS_PATH="$rt1/lib/gbm" \
        ALSA_CONFIG_DIR="$rt1/share/alsa" \
        ALSA_CONFIG_PATH="$rt1/share/alsa/alsa.conf" \
        python3 -I "$work/run_unpriv.py" \
        "$rt1/lib/ld-linux-aarch64.so.1" --inhibit-cache --library-path "$rt1/lib" "$@"
}

ver_out=$(run_rt1_unpriv "$rootfs/godot_4.4" --version)
echo "Godot 4 version: $ver_out"
printf '%s\n' "$ver_out" | grep -q '^4\.4\.1\.stable\.gizlet'

help_out=$(run_rt1_unpriv "$rootfs/godot_4.4" --help)
for flag in --main-pack --headless --rendering-driver --display-driver --audio-driver; do
    printf '%s\n' "$help_out" | grep -q -- "$flag" || {
        echo "FAIL: --help missing $flag" >&2
        exit 1
    }
done
for driver in wayland x11 headless opengl3 opengl3_es ALSA; do
    printf '%s\n' "$help_out" | grep -q "$driver" || {
        echo "FAIL: --help missing compiled driver $driver" >&2
        exit 1
    }
done

for alias_bin in \
    "$rootfs/bin/godot4" \
    "$rootfs/bin/godot_4.4" \
    "$rootfs/bin/godot_4.3" \
    "$rootfs/godot44.aarch64" \
    "$rootfs/godot441.aarch64" \
    "$rootfs/godot43.aarch64" \
    "$rootfs/godot42.aarch64"; do
    run_rt1_unpriv "$alias_bin" --version | grep -q '^4\.4\.1\.stable\.gizlet'
done

echo "=== [4/4] Run Godot 4.2, 4.3, and 4.4 .pck headless GDScript smoke tests as UID 20001 ==="
python3 - "$work" <<'PY'
import hashlib
import os
import struct
import sys

ALIGNMENT = 32

def pad_len(n: int, align: int) -> int:
    rem = n % align
    return 0 if rem == 0 else align - rem

def write_pck(out_path: str, major: int, minor: int, patch: int, label: str) -> None:
    files = [
        (
            "res://project.godot",
            (
                b"; Engine configuration file.\n"
                b"config_version=5\n\n"
                b"[application]\n"
                + f'config/name="godot-{label}-smoke"\n'.encode("utf-8")
                + f'config/features=PackedStringArray("{major}.{minor}", "GL Compatibility")\n'.encode("utf-8")
            ),
        ),
        (
            "res://main.gd",
            (
                b"extends SceneTree\n"
                b"func _init():\n"
                b"    var ver = Engine.get_version_info()\n"
                + f'    print("GODOT4_PCK_HEADLESS_OK pck={label} major=%d minor=%d patch=%d os=%s" % [ver.major, ver.minor, ver.patch, OS.get_name()])\n'.encode("utf-8")
                + b"    quit(0)\n"
            ),
        ),
    ]

    entries = []
    ofs = 0
    for rel, data in files:
        raw_path = rel.encode("utf-8")
        path_padded = raw_path + b"\x00" * pad_len(len(raw_path), 4)
        md5 = hashlib.md5(data).digest()
        entries.append((path_padded, ofs, data, md5))
        ofs += len(data) + pad_len(len(data), ALIGNMENT)

    header = bytearray()
    header += b"GDPC"
    header += struct.pack("<IIIII", 2, major, minor, patch, 0)  # format v2, version, flags=0
    file_base_pos = len(header)
    header += struct.pack("<Q", 0)  # placeholder for file_base
    header += b"\x00" * 64  # reserved (16 * uint32)
    header += struct.pack("<I", len(entries))
    for path_padded, rel_ofs, data, md5 in entries:
        header += struct.pack("<I", len(path_padded)) + path_padded
        header += struct.pack("<QQ", rel_ofs, len(data)) + md5
        header += struct.pack("<I", 0)  # file flags=0

    header += b"\x00" * pad_len(len(header), ALIGNMENT)
    file_base = len(header)
    struct.pack_into("<Q", header, file_base_pos, file_base)

    payload = bytearray()
    for _, _, data, _ in entries:
        payload += data
        payload += b"\x00" * pad_len(len(data), ALIGNMENT)

    with open(out_path, "wb") as fh:
        fh.write(header)
        fh.write(payload)

work = sys.argv[1]
for major, minor, patch, label in ((4, 2, 2, "4.2"), (4, 3, 0, "4.3"), (4, 4, 1, "4.4")):
    p = os.path.join(work, f"smoke_{label}.pck")
    write_pck(p, major, minor, patch, label)
    os.chmod(p, 0o644)
PY

run_pck_case() {
    runner=$1
    label=$2
    pck="$work/smoke_${label}.pck"
    pck_out=$(run_rt1_unpriv "$runner" --headless --audio-driver Dummy --main-pack "$pck" -s res://main.gd --quit 2>&1) || {
        echo "FAIL: headless .pck ($label) run failed for $runner:" >&2
        echo "$pck_out" >&2
        exit 1
    }
    echo "=== headless .pck ($label) run ($runner) ==="
    echo "$pck_out"
    printf '%s\n' "$pck_out" | grep -q "GODOT4_PCK_HEADLESS_OK pck=${label} major=4 minor=4 patch=1 os=Linux" || {
        echo "FAIL: missing sentinel output for pck=$label from $runner" >&2
        exit 1
    }
}

run_pck_case "$rootfs/godot42.aarch64" 4.2
run_pck_case "$rootfs/godot43.aarch64" 4.3
run_pck_case "$rootfs/bin/godot_4.3" 4.3
run_pck_case "$rootfs/godot44.aarch64" 4.4
run_pck_case "$rootfs/godot441.aarch64" 4.4
run_pck_case "$rootfs/bin/godot4" 4.4

# Assert zero orphan processes remain owned by UID 20001.
orphans=$(python3 - <<'PY'
import glob
found = []
for status_path in glob.glob("/proc/[0-9]*/status"):
    try:
        text = open(status_path, "r", encoding="utf-8").read()
    except OSError:
        continue
    for line in text.splitlines():
        if line.startswith("Uid:"):
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "20001":
                found.append(status_path)
            break
print("\n".join(found))
PY
)
if [ -n "$orphans" ]; then
    echo "FAIL: orphan UID 20001 processes left behind after exit:" >&2
    echo "$orphans" >&2
    exit 1
fi

echo "smoke_godot4.sh: all checks passed"
