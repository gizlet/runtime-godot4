"""Pinned upstream source archives for io.gizlet.runtime-godot4 (SHA-256 verified)."""

load("@gizlet_os//third_party:pinned_files.bzl", "pinned_files_extension")

GODOT_VERSION = "4.4.1-stable"
GODOT_ARCHIVE = "godot-4.4.1-stable.tar.xz"
GODOT_URL = "https://github.com/godotengine/godot/releases/download/4.4.1-stable/" + GODOT_ARCHIVE
GODOT_SHA256 = "ddbd6527cdb3ddb02910b383301a5c9117b1c33c777ef1c86d1b1eea43dcb651"

upstream = pinned_files_extension(
    name = "upstream",
    files = {
        GODOT_ARCHIVE: [GODOT_URL, GODOT_SHA256],
    },
    doc = "Provides SHA-256 pinned Godot 4.4.1-stable source archive.",
)
