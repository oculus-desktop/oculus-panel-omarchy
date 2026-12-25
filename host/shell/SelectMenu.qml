// SPDX-License-Identifier: GPL-3.0-or-later
// The list behind omarchy-menu-select: asked for by the plugin, answered through the two files it names, as Omarchy's
// menu does.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string pluginId: ""
  property var request: null
  property var rows: []
  property var chosen: []
  property string filter: ""

  readonly property bool multiple: request !== null && request.multiple === true
  readonly property var shown: {
    var wanted = filter.toLowerCase()
    return rows.filter(row => (row.label + " " + row.subtext).toLowerCase().indexOf(wanted) >= 0)
  }

  function show(payload) {
    var asked
    try { asked = JSON.parse(payload) } catch (e) { return }
    if (!asked || !Array.isArray(asked.options)) return

    finish(null) // one list at a time; whoever waits for the last one gets no answer
    rows = asked.options.map(option => {
      var parts = String(option).split("\t")
      var icon = parts.length > 1 ? parts.shift() : ""
      var label = parts.shift()
      var subtext = parts.join("\t")
      return { icon: icon, label: label, subtext: subtext, value: subtext === "" ? label : label + "\t" + subtext }
    })
    chosen = Array.isArray(asked.selected) ? asked.selected.map(String) : []
    filter = ""
    request = asked
    search.text = ""
    list.currentIndex = 0
    search.forceActiveFocus()
  }

  function finish(answer) {
    if (request === null) return
    var selection = String(request.selectionFile || "")
    var done = String(request.doneFile || "")
    request = null
    if (done === "") return
    Quickshell.execDetached(answer === null
      ? ["sh", "-c", ': > "$1"', "sh", done]
      : ["sh", "-c", 'printf "%s\\n" "$1" > "$2"; : > "$3"', "sh", answer, selection, done])
  }

  function pick(row) {
    if (!row) return
    if (!multiple) {
      finish(row.value)
      return
    }
    chosen = chosen.indexOf(row.value) >= 0 ? chosen.filter(value => value !== row.value) : chosen.concat([row.value])
  }

  PanelWindow {
    visible: root.request !== null
    anchors { top: true; left: true; right: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "oculus-panel-plugin-select"
    WlrLayershell.keyboardFocus: root.request !== null ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
      anchors.fill: parent
      onClicked: root.finish(null)
    }

    Rectangle {
      id: card
      anchors.centerIn: parent
      width: 420
      height: column.implicitHeight + 24
      radius: 6
      color: Commons.Color.popups.background
      border.width: 1
      border.color: Elementary.border

      MouseArea { anchors.fill: parent } // a click on the card is not one outside it

      Column {
        id: column
        x: 12; y: 12
        width: card.width - 24
        spacing: 8

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: root.request ? String(root.request.prompt || "") : ""
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }

        // Which plugin is asking, whatever it wrote as its question
        Text {
          textFormat: Text.PlainText
          text: root.pluginId
          color: Qt.alpha(Commons.Color.popups.text, 0.6)
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        TextField {
          id: search
          width: parent.width
          placeholderText: "Search"
          onTextChanged: { root.filter = text; list.currentIndex = 0 }
          Keys.onEscapePressed: root.finish(null)
          Keys.onUpPressed: list.decrementCurrentIndex()
          Keys.onDownPressed: list.incrementCurrentIndex()
          Keys.onReturnPressed: root.pick(root.shown[list.currentIndex])
          Keys.onEnterPressed: root.pick(root.shown[list.currentIndex])
        }

        ListView {
          id: list
          width: parent.width
          height: Math.min(contentHeight, 360)
          clip: true
          model: root.shown
          boundsBehavior: Flickable.StopAtBounds

          delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: index === list.currentIndex
            readonly property color ink: current ? Elementary.textOn(Commons.Color.accent) : Commons.Color.popups.text

            width: list.width
            height: modelData.subtext === "" ? 32 : 48
            radius: 3
            color: current ? Commons.Color.accent : "transparent"

            Column {
              anchors.verticalCenter: parent.verticalCenter
              x: 8
              width: parent.width - 16

              Text {
                textFormat: Text.PlainText
                width: parent.width
                elide: Text.ElideRight
                text: (root.multiple ? (root.chosen.indexOf(row.modelData.value) >= 0 ? "✓ " : "    ") : "")
                  + (row.modelData.icon === "" ? "" : row.modelData.icon + "  ") + row.modelData.label
                color: row.ink
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }

              Text {
                textFormat: Text.PlainText
                visible: row.modelData.subtext !== ""
                width: parent.width
                elide: Text.ElideRight
                text: row.modelData.subtext
                color: Qt.alpha(row.ink, 0.7)
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              onPositionChanged: list.currentIndex = row.index
              onClicked: root.pick(row.modelData)
            }
          }
        }

        Button {
          visible: root.multiple
          text: "Apply"
          bordered: true
          selected: true
          onClicked: root.finish(JSON.stringify(root.chosen))
        }
      }
    }
  }
}
