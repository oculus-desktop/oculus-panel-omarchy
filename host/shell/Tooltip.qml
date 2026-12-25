// SPDX-License-Identifier: GPL-3.0-or-later
// The bar's tooltip, which Omarchy's bar draws for a widget that asks: under it, after a moment over it. It looks
// like the panel's own tooltips (oculus-stylesheet and Granite's Tooltip.scss), the same in the light and dark styles.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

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
    id: tip
    // Room around the box for its shadow, the stylesheet's tooltip margin
    readonly property int edge: 3

    visible: root.shown && root.target !== null && root.target.visible
    screen: root.host ? root.host.screen : null
    anchors { top: true; left: true }
    margins.top: root.host && root.target ? root.host.margins.top + root.target.height + 2 - edge : 0
    margins.left: root.target && root.host
      ? Math.max(0, Math.min(root.host.width - implicitWidth,
                             Math.round(root.target.mapToItem(null, 0, 0).x + (root.target.width - implicitWidth) / 2)))
      : 0
    implicitWidth: Math.ceil(label.width) + 12 + 2 * edge
    implicitHeight: Math.ceil(label.height) + 10 + 2 * edge
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "oculus-panel-plugin-tooltip"
    mask: Region {} // the pointer goes through to whatever is under it

    // The stylesheet's shadow(1), without effects that need the graphics card
    Rectangle {
      anchors.fill: box
      anchors.margins: -2
      anchors.topMargin: 0
      radius: 5
      color: Qt.rgba(0, 0, 0, 0.12)
    }

    Rectangle {
      anchors.fill: box
      anchors.topMargin: 1
      anchors.bottomMargin: -1
      radius: 3
      color: Qt.rgba(0, 0, 0, 0.18)
    }

    Rectangle {
      id: box
      anchors.fill: parent
      anchors.margins: tip.edge
      radius: 3
      color: Commons.Color.tooltip.background

      Text {
        id: label
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.text
        width: Math.ceil(Math.min(implicitWidth, 320))
        wrapMode: Text.Wrap
        color: Commons.Color.tooltip.text
        style: Text.Raised
        styleColor: Qt.rgba(0, 0, 0, 0.6)
        // The panel's font, whatever the theme gives plugins for their own text
        font.family: "Inter"
        font.pixelSize: 12
      }
    }
  }
}
