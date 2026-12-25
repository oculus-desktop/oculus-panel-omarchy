pragma Singleton
import QtQuick

// The elementary stylesheet's colors and corners, for the kit's controls. The values are those of oculus-stylesheet's
// src/gtk-4.0: _index.scss, _exported.scss and the widget files.
QtObject {
  readonly property bool dark: 0.299 * Color.background.r + 0.587 * Color.background.g + 0.114 * Color.background.b < 0.5

  readonly property int controlRadius: Style.cornerRadius > 0 ? 3 : 0

  readonly property color raisedFill: dark ? "#404040" : "#fafafa" // bg-color(0)
  readonly property color entryFill: dark ? "#3a3a3a" : "#ffffff" // bg-color(1)
  readonly property color sunkenFill: black(dark ? 0.15 : 0.05)
  readonly property color border: black(dark ? 0.3 : 0.2)

  // What reads on a fill of this color: white, but for the light accents
  function textOn(fill) { return 0.299 * fill.r + 0.587 * fill.g + 0.114 * fill.b > 0.62 ? "#333333" : "#ffffff" }

  function black(alpha) { return Qt.rgba(0, 0, 0, alpha) }
  // @highlight_color, which is itself faint in the dark style
  function highlight(alpha) { return Qt.rgba(1, 1, 1, dark ? 0.2 * alpha : alpha) }
  function accent(alpha) { return Qt.rgba(Color.accent.r, Color.accent.g, Color.accent.b, alpha) }
}
