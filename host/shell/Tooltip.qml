// SPDX-License-Identifier: GPL-3.0-or-later
// The bar's tooltip, which Omarchy's bar draws for a widget that asks: under it, after a moment over it.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  /** The widget's own window, to stand beside */
  property var host: null
  property Item target: null
  property string text: ""
  property bool shown: false

  function show(item, words) {
    if (!item || words === "") return
    target = item
    text = words
    shown = false
    delay.restart()
  }

  function hide(item) {
    if (item && item !== target) return
    delay.stop()
    shown = false
    target = null
  }

  Timer {
    id: delay
    interval: 500
    onTriggered: root.shown = root.target !== null
  }

  // A layer surface like the widget's own: a popup of it does not show in our compositor
  PanelWindow {
    visible: root.shown && root.target !== null && root.target.visible
    screen: root.host ? root.host.screen : null
    anchors { top: true; left: true }
    margins.top: root.host && root.target ? root.host.margins.top + root.target.height + 4 : 0
    margins.left: root.target && root.host
      ? Math.max(4, Math.min(root.host.width - implicitWidth - 4,
                             root.target.mapToItem(null, 0, 0).x + (root.target.width - implicitWidth) / 2))
      : 0
    implicitWidth: Math.ceil(Math.min(label.implicitWidth, 320)) + 16
    implicitHeight: Math.ceil(label.height) + 10
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "oculus-panel-plugin-tooltip"
    mask: Region {} // the pointer goes through to whatever is under it

    Rectangle {
      anchors.fill: parent
      radius: 6
      color: Commons.Color.tooltip.background
      border.width: 1
      border.color: Elementary.border

      Text {
        id: label
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.text
        width: Math.min(implicitWidth, 320)
        wrapMode: Text.Wrap
        color: Commons.Color.tooltip.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }
  }
}
