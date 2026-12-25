import QtQuick
import qs.Commons

// The depth the elementary stylesheet gives a control, laid over its fill and border: a raised one is lit from above,
// a sunken one (an entry, a pressed button, a trough) is shaded inside its top edge. Put it first among the control's
// children, so that the content draws over it.
Item {
  id: root

  property bool sunken: false
  property real radius: Elementary.controlRadius
  // The straight part of an edge, which the one-pixel lines keep to
  readonly property real inset: Math.max(1, Math.min(radius, height / 2))

  anchors.fill: parent

  Rectangle {
    visible: !root.sunken
    anchors.fill: parent
    anchors.margins: 1
    radius: Math.max(0, root.radius - 1)
    gradient: Gradient {
      GradientStop { position: 0; color: Elementary.highlight(0.2) }
      GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
    }
  }

  Rectangle {
    x: root.inset; y: 1
    width: Math.max(0, root.width - 2 * root.inset); height: 1
    color: root.sunken ? Elementary.black(0.08) : Elementary.highlight(0.3)
  }

  Rectangle {
    visible: !root.sunken
    x: root.inset; y: root.height - 2
    width: Math.max(0, root.width - 2 * root.inset); height: 1
    color: Elementary.highlight(0.2)
  }

  Rectangle {
    visible: root.sunken
    anchors.fill: parent
    anchors.margins: 1
    radius: Math.max(0, root.radius - 1)
    color: "transparent"
    border.width: 1
    border.color: Elementary.black(0.05)
  }
}
