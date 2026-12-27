import QtQuick
import qs.Commons

// The accent ring around whatever has the keyboard
Rectangle {
  property real targetRadius: Elementary.controlRadius

  anchors.fill: parent
  // Under Tokyo the control's own line shows the focus, as in Omarchy
  opacity: Elementary.square ? 0 : 1
  anchors.margins: -2
  radius: Elementary.corner(targetRadius + 2)
  color: "transparent"
  border.width: 2
  border.color: Elementary.accent(0.3)
}
