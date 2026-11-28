# DMG penceresinin düzeni (dmgbuild). Tools/release.sh tarafından şöyle çağrılır:
#   dmgbuild -s Tools/dmg/settings.py -D app=<.app yolu> -D icon=<.icns yolu> TheRightMac <çıktı.dmg>
# Simge konumları Tools/make_dmg_background.swift'teki kutularla aynı olmalı.
import os.path

app = defines["app"]
app_name = os.path.basename(app)

format = "ULFO"          # lzfse sıkıştırma (macOS 10.11+)
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines.get("icon")  # Bağlanan diskin simgesi: uygulamanın simgesi

# dmgbuild bu dosyayı __file__ olmadan çalıştırır; yol release.sh'den gelir (depo kökünden göreli).
background = defines.get("background", "Tools/dmg/background.tiff")
# Arka plan 640×400; pencere başlığı için yükseklik biraz fazla.
window_rect = ((200, 140), (640, 428))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False

icon_size = 128
text_size = 13
arrange_by = None
icon_locations = {
    app_name: (160, 190),
    "Applications": (480, 190),
}
hide_extensions = [app_name]
