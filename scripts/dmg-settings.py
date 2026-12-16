import os

# Provided via -D flags from scripts/package-dmg.sh
app_path = defines.get("app_path", "build/Reclaim.app")
background_path = defines.get("background_path", "dist/dmg-bg/background.png")
icon_path = defines.get("icon_path", "Sources/ReclaimApp/Resources/AppIcon.icns")
app_name = os.path.basename(app_path.rstrip("/"))

format = "UDZO"
filesystem = "HFS+"
shrink = True

files = [app_path]
symlinks = {"Applications": "/Applications"}

icon = icon_path if os.path.exists(icon_path) else None
background = background_path

show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

window_rect = ((240, 300), (660, 420))
default_view = "icon-view"
arrange_by = None
icon_size = 128
text_size = 13
label_pos = "bottom"
show_icon_preview = False
show_item_info = False

icon_locations = {
    app_name: (185, 225),
    "Applications": (475, 225),
}
