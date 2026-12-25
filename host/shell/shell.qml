// SPDX-License-Identifier: GPL-3.0-or-later
// One Omarchy bar widget, drawn over its slot in Wingpanel. The manager says where the slot is, over a socket;
// this says how wide the widget is and whether it has a panel open.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Oculus.Panel
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ShellRoot {
  id: root

  readonly property string pluginId: Quickshell.env("OCULUS_PLUGIN_ID")
  readonly property string widgetPath: Quickshell.env("OCULUS_PLUGIN_WIDGET")
  readonly property string servicePath: Quickshell.env("OCULUS_PLUGIN_SERVICE")
  readonly property var settings: JSON.parse(Quickshell.env("OCULUS_PLUGIN_SETTINGS") || "{}")

  property var slot: null
  property var widget: null

  QtObject {
    id: shellApi
    property var service: null
    function serviceFor(id) { return id === root.pluginId ? service : null }
  }

  PluginBarApi {
    id: barApi
    pluginId: root.pluginId
    moduleName: root.pluginId
    shell: shellApi
    foreground: Commons.Color.foreground
    barForeground: root.slot ? root.slot.foreground : "white"
    background: Commons.Color.background
    urgent: Commons.Color.urgent
    fontFamily: Style.font.family
    barSize: root.slot ? root.slot.height : 30
    _requestPopout: owner => {
      if (activePopout && activePopout !== owner && activePopout.close) activePopout.close()
      activePopout = owner
    }
    _releasePopout: owner => { if (activePopout === owner) activePopout = null }
    _moduleWidgets: id => root.widget ? [root.widget] : []
    _run: command => Quickshell.execDetached(["sh", "-c", command])
  }

  function send(message) {
    if (!link.connected) return
    link.write(JSON.stringify(message) + "\n")
    link.flush()
  }

  function sendState() {
    send({ type: "width", width: widget ? Math.ceil(widget.implicitWidth) : 0 })
    send({ type: "popup", open: widget ? widget.opened === true : false })
  }

  function receive(line) {
    var message
    try { message = JSON.parse(line) } catch (e) { return }

    if (message.type === "slot") {
      slot = message
    } else if (message.type === "close") {
      if (widget && widget.close) widget.close()
    }
  }

  Socket {
    id: link
    path: Quickshell.env("OCULUS_PLUGIN_SOCKET")
    connected: true
    parser: SplitParser { onRead: line => root.receive(line) }
    onConnectionStateChanged: {
      if (connected) root.sendState()
      else Qt.quit() // the manager is gone, and Wingpanel's slot with it
    }
  }

  PanelWindow {
    id: window

    // Full width, because Omarchy's panels place themselves as if the bar spans the screen. Only the widget's slot
    // takes clicks.
    anchors { top: true; left: true; right: true }
    margins.top: root.slot ? root.slot.y : 0
    implicitHeight: root.slot ? root.slot.height : 30
    screen: Quickshell.screens.find(s => root.slot && s.name === root.slot.output) ?? Quickshell.screens[0]
    visible: root.slot !== null && root.slot.visible
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "oculus-panel-plugin"
    mask: Region { item: holder }

    Item {
      id: holder
      x: root.slot ? root.slot.x : 0
      width: childrenRect.width
      height: parent.height
    }

    PanelAttach { item: holder }
  }

  function load() {
    if (servicePath !== "") {
      var service = Qt.createComponent("file://" + servicePath)
      if (service.status === Component.Ready) shellApi.service = service.createObject(root, { shell: shellApi })
      else console.warn("service:", service.errorString())
    }

    var component = Qt.createComponent("file://" + widgetPath)
    if (component.status !== Component.Ready) {
      console.warn("widget:", component.errorString())
      return
    }

    widget = component.createObject(holder, { bar: barApi, moduleName: pluginId, settings: settings })
    if (!widget) return
    widget.height = Qt.binding(() => holder.height)
    widget.implicitWidthChanged.connect(sendState)
    if (widget.openedChanged) widget.openedChanged.connect(sendState)
    sendState()
  }

  Component.onCompleted: load()
}
