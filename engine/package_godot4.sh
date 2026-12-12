#!/bin/sh
# Packs the compiled Godot 4.4.1 binary, PortMaster compatibility symlinks
# (for godot_4.2 / godot_4.3 / godot_4.4 mount_names), non-Runtime-1 Wayland/X11
# client helper libraries, and copyright notices into a deterministic
# runtime.sqfs with zero duplicate Runtime 1 libraries.
set -eu

out=$1
root=/tmp/runtime-root
stage=/tmp/payload
deb_unpack=/tmp/deb-unpack
mkdir -p \
    "$root/bin" \
    "$root/lib" \
    "$root/usr/bin" \
    "$root/usr/share/doc/godot" \
    "$root/usr/share/doc/runtime-godot4" \
    "$stage" \
    "$deb_unpack"

tar -xzf /in/payload.tar.gz -C "$stage"
install -m 0755 "$stage/bin/godot_4.4" "$root/godot_4.4"

# Unpack standalone non-Runtime-1 Wayland/X11 client helper packages (e.g.
# libwayland-cursor, libwayland-egl, libxkbcommon, libXcursor/Xext/Xfixes/Xi/
# Xinerama/Xrandr/Xrender) plus their Debian copyright files.
for deb in /in/debs/*.deb; do
    [ -f "$deb" ] || continue
    dpkg-deb -x "$deb" "$deb_unpack"
done

if [ -d "$deb_unpack/usr/lib/aarch64-linux-gnu" ]; then
    for entry in "$deb_unpack"/usr/lib/aarch64-linux-gnu/*.so*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        cp -a "$entry" "$root/lib/"
    done
fi

for doc in "$deb_unpack"/usr/share/doc/*; do
    [ -f "$doc/copyright" ] || continue
    pkg=${doc##*/}
    mkdir -p "$root/usr/share/doc/$pkg"
    install -m 0644 "$doc/copyright" "$root/usr/share/doc/$pkg/copyright"
done

# Configure DT_RUNPATH (never legacy DT_RPATH) so LD_LIBRARY_PATH (Runtime 1)
# always takes precedence while dlopen() and helper libs still resolve sibling
# non-Runtime-1 libraries in $ORIGIN/lib when run standalone or via westonpack.
patchelf --set-rpath '$ORIGIN/lib' "$root/godot_4.4"
for so in "$root"/lib/*.so*; do
    [ -f "$so" ] && [ ! -L "$so" ] || continue
    patchelf --set-rpath '$ORIGIN' "$so"
done

# Verify DT_RUNPATH (and zero DT_RPATH) on the binary and all helper libraries.
verify_runpath() {
    elf=$1
    expected=$2
    dyn=$(readelf -dW "$elf")
    if printf '%s\n' "$dyn" | grep -q '(RPATH)'; then
        echo "ERROR: legacy DT_RPATH found in $elf" >&2
        exit 1
    fi
    got=$(printf '%s\n' "$dyn" | sed -n 's/.*(RUNPATH).*\[\(.*\)\]/\1/p')
    if [ "$got" != "$expected" ]; then
        echo "ERROR: expected DT_RUNPATH [$expected] in $elf, got [$got]" >&2
        exit 1
    fi
}

verify_runpath "$root/godot_4.4" '$ORIGIN/lib'
for so in "$root"/lib/*.so*; do
    [ -f "$so" ] && [ ! -L "$so" ] || continue
    verify_runpath "$so" '$ORIGIN'
done

# PortMaster Godot 4 launch scripts mount godot_4.2.squashfs / godot_4.3.squashfs /
# godot_4.4.squashfs at /tmp/godot (or $HOME/godot) and invoke godot44.aarch64,
# godot441.aarch64, godot43.aarch64, godot42.aarch64, godot422.aarch64,
# godot_4.4, godot_4.3, bin/godot4, bin/godot_4.3, bin/godot_4.4, etc.
for name in \
    godot44.aarch64 \
    godot441.aarch64 \
    godot43.aarch64 \
    godot42.aarch64 \
    godot422.aarch64 \
    godot_4.4.1 \
    godot_4.3 \
    godot_4.2 \
    godot_4.2.2 \
    godot_4.4.aarch64 \
    godot_4.3.aarch64 \
    godot_4.3_aarch64.elf \
    godot4 \
    godot4.aarch64 \
    godot; do
    ln -s godot_4.4 "$root/$name"
done

for name in \
    godot4 \
    godot_4.4 \
    godot_4.3 \
    godot_4.2 \
    godot44.aarch64 \
    godot441.aarch64 \
    godot43.aarch64 \
    godot42.aarch64 \
    godot422.aarch64 \
    godot4.aarch64 \
    godot; do
    ln -s ../godot_4.4 "$root/bin/$name"
done
ln -s ../../godot_4.4 "$root/usr/bin/godot4"
ln -s ../../godot_4.4 "$root/usr/bin/godot_4.4"
ln -s ../../godot_4.4 "$root/usr/bin/godot_4.3"
ln -s ../../godot_4.4 "$root/usr/bin/godot44.aarch64"
ln -s ../../godot_4.4 "$root/usr/bin/godot43.aarch64"

install -m 0644 "$stage/doc/godot.copyright" "$root/usr/share/doc/godot/copyright"
install -m 0644 "$stage/doc/godot-COPYRIGHT.txt" "$root/usr/share/doc/godot/COPYRIGHT.txt"
for notice in /in/notices/*; do
    [ -f "$notice" ] || continue
    pkg=${notice##*/}
    mkdir -p "$root/usr/share/doc/$pkg"
    install -m 0644 "$notice" "$root/usr/share/doc/$pkg/copyright"
done

# Assert zero forbidden Runtime 1 system libraries are bundled in runtime.sqfs.
forbidden=$(find "$root" \( \( -type f -o -type l \) \( \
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
if [ -n "$forbidden" ]; then
    echo "ERROR: forbidden Runtime 1 system libraries present in runtime.sqfs:" >&2
    echo "$forbidden" >&2
    exit 1
fi

abs_links=$(find "$root" -type l -lname '/*')
[ -z "$abs_links" ] || { echo "ERROR: absolute symlinks in runtime.sqfs: $abs_links" >&2; exit 1; }

broken_links=$(find "$root" -type l ! -exec test -e {} \; -print)
[ -z "$broken_links" ] || { echo "ERROR: broken symlinks in runtime.sqfs: $broken_links" >&2; exit 1; }

epoch=$SOURCE_DATE_EPOCH
find "$root" -exec touch -h -d "@$epoch" {} +
unset SOURCE_DATE_EPOCH
mkdir -p "$(dirname "/out/$out")"
mksquashfs "$root" "/out/$out" -comp zstd -noappend -no-xattrs -all-root \
    -all-time "$epoch" -mkfs-time "$epoch" -no-progress -quiet
