# oculus-panel-omarchy

Omarchy bar plugins in Wingpanel. **Not ready to ship: plugins run with no sandbox** (Phase 2), so nothing
packages or enables this yet.

## Parts
- `src/indicator`: a Wingpanel module with an empty slot per widget.
- `src/manager`: `com.oculusdesktop.PanelPlugins`, started over D-Bus. Reads `~/.config/omarchy/shell.json` and
  `plugins/<id>/manifest.json`, runs one host per widget and talks to it over a socket in
  `$XDG_RUNTIME_DIR/oculus-panel-plugins/`.
- `host`: Quickshell at Omarchy's pinned commit plus the `Oculus.Panel` QML module, and `shell/shell.qml`.
  The host draws the widget over its slot; gala keeps that surface with the panel (`attach_to_panel`).
- `third_party`: Quickshell `2b4501a` with the patches beside it applied (LGPL-3.0), and Omarchy 4.6.3's
  `shell/Ui` and `shell/Commons` (MIT). One change to the latter: `KeyboardPanel.qml` leaves the bar strip to
  the windows beneath.

## Build
    meson setup build --prefix=/usr && meson test -C build && meson install -C build
    cmake -G Ninja -S host -B build-host -DCMAKE_BUILD_TYPE=RelWithDebInfo && cmake --build build-host
    install -Dm755 build-host/quickshell/src/oculus-panel-host /usr/libexec/oculus-panel-host

Needs a gala with `oculus_desktop_shell_v1` version 3.
