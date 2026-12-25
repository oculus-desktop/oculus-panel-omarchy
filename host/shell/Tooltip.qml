// SPDX-License-Identifier: GPL-3.0-or-later
// The bar's tooltip, which Omarchy's bar draws for a widget that asks: under it, after a moment over it.
import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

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

  PopupWindow {
    visible: root.shown && root.target !== null && root.target.visible
    anchor.item: root.target
    anchor.rect.x: root.target ? (root.target.width - width) / 2 : 0
    anchor.rect.y: root.target ? root.target.height + 4 : 0
    implicitWidth: Math.ceil(label.implicitWidth) + 16
    implicitHeight: Math.ceil(label.implicitHeight) + 10
    color: "transparent"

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
