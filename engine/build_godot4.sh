#!/bin/sh
# Compiles Godot 4.4.1-stable ARM64 Linux export template (GLES3, Wayland, X11,
# ALSA/PulseAudio sowrap, udev) inside the Debian forky (20261208T000000Z)
# sysroot, linking Runtime 1 glibc/libstdc++/libgcc_s and dynamically loading
# Mesa EGL/GLES, Wayland, X11, ALSA, PulseAudio, and udev via sowrap.
# Godot 4.4.1 uses PCK format v2 / GDScript tokenizer v100 and accepts 4.2,
# 4.3, and 4.4 exported PCK packages.
set -eu

out=$1
mkdir -p /tmp/godot /tmp/stage/bin /tmp/stage/doc

tar -xJf /in/godot.tar.xz -C /tmp/godot --strip-components=1

wayland-scanner -v || {
    echo "ERROR: wayland-scanner missing in forky sysroot" >&2
    exit 1
}

export BUILD_NAME=gizlet

cd /tmp/godot
patch --batch --fuzz=0 -p1 < /in/wayland-startup.patch
cpus=$(nproc 2>/dev/null || echo 4)
echo "Building Godot 4.4.1-stable ARM64 template_release with $cpus jobs..."

scons -j"$cpus" \
    platform=linuxbsd \
    target=template_release \
    arch=arm64 \
    optimize=speed \
    lto=none \
    debug_symbols=no \
    tests=no \
    opengl3=yes \
    vulkan=no \
    openxr=no \
    wayland=yes \
    x11=yes \
    libdecor=no \
    use_sowrap=yes \
    alsa=yes \
    pulseaudio=yes \
    udev=yes \
    dbus=no \
    speechd=no \
    fontconfig=yes \
    use_static_cpp=no \
    disable_3d=no \
    module_text_server_adv_enabled=no \
    module_text_server_fb_enabled=yes \
    cflags='-std=gnu17' \
    cxxflags='-include cstdint' \
    ccflags='-ffile-prefix-map=/tmp/godot/=godot/' \
    linkflags='-Wl,--as-needed' \
    warnings=no \
    progress=no > /tmp/scons.log 2>&1 || {
    tail -n 160 /tmp/scons.log >&2
    exit 1
}

if grep -q 'Disabling Wayland support' /tmp/scons.log; then
    echo "ERROR: Wayland support was unexpectedly disabled during configure" >&2
    tail -n 60 /tmp/scons.log >&2
    exit 1
fi

bin=/tmp/godot/bin/godot.linuxbsd.template_release.arm64
if [ ! -f "$bin" ]; then
    bin=$(ls /tmp/godot/bin/godot.linuxbsd.template_release.* 2>/dev/null | head -n 1 || true)
fi
[ -f "$bin" ] || {
    echo "ERROR: compiled Godot 4 binary missing in /tmp/godot/bin" >&2
    ls -la /tmp/godot/bin >&2
    exit 1
}

strip --strip-unneeded -o /tmp/stage/bin/godot_4.4 "$bin"
chmod 0755 /tmp/stage/bin/godot_4.4

readelf -h /tmp/stage/bin/godot_4.4 | grep -q 'Machine:.*AArch64'
echo "Godot 4.4.1 DT_NEEDED:"
dynamic=$(readelf -dW /tmp/stage/bin/godot_4.4)
printf '%s\n' "$dynamic" | grep '(NEEDED)' || true

needed=$(printf '%s\n' "$dynamic" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
for dep in $needed; do
    case "$dep" in
    libc.so.6|libm.so.6|libstdc++.so.6|libgcc_s.so.1|libdl.so.2|libpthread.so.0|librt.so.1|ld-linux-aarch64.so.1) ;;
    *)
        echo "ERROR: unexpected DT_NEEDED $dep in godot_4.4" >&2
        exit 1
        ;;
    esac
done

install -m 0644 /tmp/godot/LICENSE.txt /tmp/stage/doc/godot.copyright
install -m 0644 /tmp/godot/COPYRIGHT.txt /tmp/stage/doc/godot-COPYRIGHT.txt

mkdir -p "$(dirname "/out/$out")"
tar --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$SOURCE_DATE_EPOCH" -I 'gzip -n' \
    -cf "/out/$out" -C /tmp/stage .
