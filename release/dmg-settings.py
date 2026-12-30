# dmgbuild settings. Paths from release/dmg.sh may be relative to the signing folder.
files = [(defines["app"], "FullBleed.app")]
symlinks = {"Applications": "/Applications"}
icon = defines["root"] + "/.build/icon-output/FullBleed.icns"
background = defines["root"] + "/release/FullBleed.tiff"
window_rect = ((220, 140), (660, 420))
icon_locations = {"FullBleed.app": (160, 225), "Applications": (500, 225)}
icon_size = 108
text_size = 13
format = "UDZO"
