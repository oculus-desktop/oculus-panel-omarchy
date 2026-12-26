import QtQuick
import qs.Commons

// What a control casts below itself, or (sunken) the lit lip under it, as the elementary stylesheet draws them. Built
// from plain rectangles so that it looks the same with and without a GPU. A child of the control: it draws behind it.
Item {
  id: root

  // 1 and 2 for buttons, 3 for a slider's knob, 4 for a popover
  property int level: 2
  property bool sunken: false
  // Under a see-through control: only the rim outside it, or the shadow would darken it from behind
  property bool hollow: false
  property real radius: Elementary.controlRadius

  anchors.fill: parent
  z: -1

  Rectangle {
    visible: root.sunken
    y: 1
    width: root.width; height: root.height
    radius: root.radius
    color: Elementary.highlight(0.3)
  }

  Repeater {
    // [how far down, how far out, how dark]
    model: root.sunken ? []
      : root.level === 1 ? [[1, 0, 0.05]]
      : root.level === 2 ? [[1, 0, 0.07], [2, 0.5, 0.05]]
      : root.level === 3 ? [[1, 0, 0.16], [2, 1, 0.08]]
      : [[1, 0, 0.08], [3, 1, 0.05], [4, 3, 0.04], [5, 5, 0.025], [6, 7, 0.015]]

    Rectangle {
      required property var modelData
      x: -modelData[1]
      y: (root.hollow ? 0 : modelData[0]) - modelData[1]
      width: root.width + 2 * modelData[1]
      height: root.height + 2 * modelData[1]
      radius: root.radius + modelData[1]
      color: root.hollow ? "transparent" : Elementary.black(modelData[2])
      border.width: root.hollow ? modelData[1] : 0
      border.color: Elementary.black(modelData[2])
    }
  }
}
