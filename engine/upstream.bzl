"""Pinned upstream source archives for io.gizlet.runtime-godot4 (SHA-256 verified)."""

load("@gizlet_os//third_party:pinned_files.bzl", "pinned_files_extension")

GODOT_VERSION = "4.3-stable"
GODOT_ARCHIVE = "godot-4.3-stable.tar.xz"
GODOT_URL = "https://github.com/godotengine/godot/releases/download/4.3-stable/" + GODOT_ARCHIVE
GODOT_SHA256 = "751e55bfad8e04b846f9cf7b6eb80e058986a2cb1b103fc0fe6a4d8526a20e56"

upstream = pinned_files_extension(
    name = "upstream",
    files = {
        GODOT_ARCHIVE: [GODOT_URL, GODOT_SHA256],
    },
    doc = "Provides SHA-256 pinned Godot 4.3-stable source archive.",
)
