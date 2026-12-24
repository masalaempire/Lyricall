# Finder layout for dmgbuild. Keep Finder metadata off the signed .app.
format = "UDZO"
filesystem = "HFS+"
size = "32m"
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
icon = "Resources/Lyricall.icns"
background = ".build/installer.tiff"
window_rect = ((210, 175), (560, 250))
icon_locations = {"Lyricall.app": (139, 108), "Applications": (421, 108)}
icon_size = 112
text_size = 14
show_sidebar = False
show_status_bar = False
show_toolbar = False
show_pathbar = False
