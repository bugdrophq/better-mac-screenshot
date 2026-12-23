"""Finder layout consumed by dmgbuild without driving Finder via Apple Events."""

import os

files = [os.environ["BUGDROP_APP"]]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(files[0], "Contents/Resources/BugDrop.icns")
window_rect = ((200, 120), (580, 340))
icon_locations = {os.path.basename(files[0]): (148, 163), "Applications": (432, 163)}
icon_size = 108
text_size = 14
background = os.environ["BUGDROP_BACKGROUND"]
default_view = "icon-view"
format = "UDZO"
