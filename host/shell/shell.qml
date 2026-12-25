//@ pragma OmarchyLoadPatch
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
  readonly property string panelPath: Quickshell.env("OCULUS_PLUGIN_PANEL")
  readonly property var settings: JSON.parse(Quickshell.env("OCULUS_PLUGIN_SETTINGS") || "{}")

  property var slot: null
  property var widget: null
  property var panel: null
  readonly property bool popupOpen: (widget !== null && widget.opened === true) || (panel !== null && panel.opened === true)
  onPopupOpenChanged: send({ type: "popup", open: popupOpen })

  QtObject {
    id: shellApi
    property var service: null
    function serviceFor(id) { return id === root.pluginId ? service : null }
    // Its own entry only, whatever name it asks under
    function updateEntryInline(id, settings) {
      if (!settings || typeof settings !== "object") return false
      root.send({ type: "settings", settings: settings })
      return true
    }
    function summon(id, payload) { return id === "omarchy.menu" ? root.menu("summon", payload) : id === root.pluginId && root.open(payload) }
    function hide(id) { return id === root.pluginId && root.hide() }
    function toggle(id, payload) { return id === "omarchy.menu" ? root.menu("toggle", payload) : id === root.pluginId && root.toggle(payload) }
  }

  // The kit reads the theme once, since Omarchy's shell pushes later ones to it; here the manager rewrites the files
  readonly property string themeDir: Quickshell.env("OCULUS_THEME_DIR") || Commons.Color.currentThemePath

  // The kit's own watcher: it reads afresh after each change, which a FileView on its own does not reliably
  Commons.WatchedFile {
    path: root.themeDir + "/colors.toml"
    onTextChanged: Commons.Color.loadColors(text)
  }

  Commons.WatchedFile {
    path: root.themeDir + "/shell.toml"
    onTextChanged: Commons.Color.loadShell(text)
  }

  PluginBarApi {
    id: barApi
    pluginId: root.pluginId
    moduleName: root.pluginId
    shell: shellApi
    foreground: Commons.Color.foreground
    // The panel's text color suits the wallpaper, not a popup, and many plugins color their popups with it: while one
    // is open they get the theme's, and the widget with them
    barForeground: root.slot && !root.popupOpen ? root.slot.foreground : Commons.Color.foreground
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
    _showTooltip: (target, text) => tooltip.show(target, text)
    _hideTooltip: target => tooltip.hide(target)
    _run: command => Quickshell.execDetached(["sh", "-c", command])
  }

  function send(message) {
    if (!link.connected) return
    link.write(JSON.stringify(message) + "\n")
    link.flush()
  }

  function sendState() {
    send({ type: "width", width: widget ? Math.ceil(widget.implicitWidth) : 0 })
    send({ type: "popup", open: popupOpen })
    sentTargets = ""
    sendTargets()
  }

  // Which omarchy-shell targets to send this way
  property string sentTargets: ""
  function sendTargets() {
    var names = ipc.targets()
    if (!link.connected || JSON.stringify(names) === sentTargets) return
    sentTargets = JSON.stringify(names)
    send({ type: "targets", targets: names })
  }

  PanelIpc { id: ipc }

  Timer {
    interval: 2000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.sendTargets()
  }

  Tooltip { id: tooltip; host: window }

  // Omarchy's menu is not a plugin here; the stand-in command takes the request to the manager
  function menu(method, payload) {
    Quickshell.execDetached(["omarchy-shell", "shell", method, "omarchy.menu", String(payload || "{}")])
    return true
  }

  function open(payload) {
    if (!panel || !panel.open) return false
    panel.open(payload || "")
    return true
  }

  function hide() {
    if (!panel || !panel.close) return false
    panel.close()
    return true
  }

  function toggle(payload) {
    return panel && panel.opened === true ? hide() : open(payload)
  }

  function receive(line) {
    var message
    try { message = JSON.parse(line) } catch (e) { return }

    if (message.type === "ipc") {
      var result = ipc.call(message.target, message.function, message.args)
      send({ type: "ipc-result", seq: message.seq, ok: result.ok, value: String(result.value) })
    } else if (message.type === "slot") {
      slot = message
    } else if (message.type === "close") {
      if (widget && widget.close) widget.close()
      if (panel && panel.opened === true) hide()
    } else if (message.type === "select") {
      selectMenu.show(message.payload)
    } else if (message.type === "summon") {
      open(message.payload)
    } else if (message.type === "hide") {
      hide()
    } else if (message.type === "toggle") {
      toggle(message.payload)
    } else if (message.type === "call") {
      var target = panel && panel[message.function] ? panel : widget
      if (target && typeof target[message.function] === "function") target[message.function](message.payload)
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

  SelectMenu {
    id: selectMenu
    pluginId: root.pluginId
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

  // Omarchy sets these on the panels it makes; a panel need not declare all of them
  function createPanel(component) {
    var made = component.createObject(root)
    if (!made) return null
    var given = { shell: shellApi, service: shellApi.service, omarchyPath: Quickshell.env("OMARCHY_PATH"),
                  manifest: { id: pluginId }, pluginId: pluginId }
    // Some declare them read-only, to set for themselves; one of those must not stop the rest of the plugin loading
    for (var name in given) {
      try { if (name in made) made[name] = given[name] } catch (e) { console.debug(name, e) }
    }
    return made
  }

  // The desktop's interface font and a popover's corners, in place of Omarchy's monospace and square ones
  function applyStyle() {
    Commons.Style.fontFamily = "Inter"
    Commons.Style.resolvedFontFamily = "Inter"
    Commons.Style.cornerRadius = 6
  }

  function load() {
    applyStyle()
    if (servicePath !== "") {
      var service = Qt.createComponent("file://" + servicePath)
      if (service.status === Component.Ready) shellApi.service = service.createObject(root, { shell: shellApi })
      else console.warn("service:", service.errorString())
    }

    if (panelPath !== "") {
      var view = Qt.createComponent("file://" + panelPath)
      if (view.status === Component.Ready) panel = createPanel(view)
      else console.warn("panel:", view.errorString())
    }

    if (widgetPath === "") return
    var component = Qt.createComponent("file://" + widgetPath)
    if (component.status !== Component.Ready) {
      console.warn("widget:", component.errorString())
      return
    }

    widget = component.createObject(holder, { bar: barApi, moduleName: pluginId, settings: settings })
    if (!widget) return
    widget.height = Qt.binding(() => holder.height)
    widget.implicitWidthChanged.connect(sendState)
    sendState()
  }

  Component.onCompleted: load()
}
