// One bar instance per output. USB discovery runs only on open or topology changes.
// Explicit Apply commits a preview. Theme refreshes consult persisted opt-in.
// No polling, and no writes on startup.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons

Panel {
  id: root
  moduleName: "guydada.legion"
  ipcTarget: "guydada.legion"
  property string connection: "absent"
  property string message: ""
  property var palette: []
  property var saved: null
  property var colors: ocean.slice()
  property int level: 65
  property int zone: 0
  property string mode: "ocean"
  property bool initialized: false
  property bool pendingStatus: false
  property bool pendingTheme: false
  readonly property var ocean: ["#3545ba","#3467ed","#149eff","#25cdda","#49eacb","#93f7de"]
  readonly property var spectrum: ["#fa5364","#ffa64b","#fae675","#62d496","#5398ef","#bc7bff"]
  readonly property string helper: decodeURIComponent(Qt.resolvedUrl("legion.py").toString().replace(/^file:\/\//, ""))
  visible: connection !== "absent" || opened || moduleName === "preview"
  implicitWidth: visible ? icon.implicitWidth : 0
  implicitHeight: visible ? icon.implicitHeight : 0
  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function run(action) {
    if (worker.running) {
      if (action === "status") pendingStatus = true
      if (action === "refresh") pendingTheme = true
      return
    }
    let args = ["timeout", "-k", "1", "5", "python3", "-B", helper, action]
    if (action === "apply" || action === "save" || action === "theme")
      args = args.concat([String(level)], colors)
    worker.command = args
    worker.running = true
  }
  function restore(item) {
    colors = item.colors
    level = item.level
    mode = item.sync ? "theme" : colors.every(c => c === colors[0]) ? "solid" : ""
  }
  function preset(name) {
    mode = name
    if (name === "solid") colors = Array(6).fill(colors[zone])
    else if (name === "theme") colors = palette.slice()
    else colors = (name === "ocean" ? ocean : spectrum).slice()
    message = "edited"
  }
  function edit(channel, value) {
    let rgb = colors[zone].slice(1).match(/../g)
    rgb[channel] = Math.round(value).toString(16).padStart(2, "0")
    let next = colors.slice()
    next[zone] = "#" + rgb.join("")
    if (mode === "solid") next.fill(next[zone])
    else mode = ""
    colors = next
    message = "edited"
  }
  Process {
    id: worker
    stdout: StdioCollector { id: result }
    onExited: {
      try {
        let data = JSON.parse(result.text)
        if (data.theme) {
          root.palette = data.theme
          root.connection = data.status
          root.saved = data.saved || null
          if (root.message !== "edited" && data.last) {
            root.restore(data.last)
            root.message = data.last.sync ? "following" : "last"
          }
          root.initialized = true
        } else if (data.status !== "idle") {
          root.message = data.status
          if (data.saved) root.saved = data.saved
          if (data.status === "sent") {
            if (data.last.sync) root.palette = data.last.colors
            root.restore(data.last)
            if (data.last.sync) root.message = "following"
          } else if (data.status !== "saved" && data.status !== "noTheme") {
            root.connection = data.status
          }
        }
      } catch (err) { root.connection = "error" }
      Qt.callLater(function() {
        if (root.pendingTheme) { root.pendingTheme = false; root.run("refresh") }
        else if (root.pendingStatus) { root.pendingStatus = false; root.run("status") }
      })
    }
  }
  Component.onCompleted: run("status")
  onOpenedChanged: if (opened) run("status")
  Connections {
    target: Quickshell
    function onScreensChanged() { rescan.restart() }
  }
  Timer { id: rescan; interval: 450; onTriggered: root.run("status") }
  Connections {
    target: Commons.Color
    function onThemeShellValuesChanged() { if (root.initialized && root.moduleName !== "preview") refresh.restart() }
  }
  Timer { id: refresh; interval: 400; onTriggered: root.run("refresh") }

  BarIconButton {
    id: icon
    anchors.fill: parent
    bar: root.bar
    text: "󰏘"
    tooltipText: "Legion Y34wz-30"
    onPressed: root.toggle()
  }
  KeyboardPanel {
    id: panel
    anchorItem: icon
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(412))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
    content: Column {
      id: body
      width: parent.width
      spacing: Style.space(12)
      Keys.onEscapePressed: root.close()
      component Label: Text {
        width: parent.width
        textFormat: Text.PlainText
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        color: Commons.Color.popups.text
        wrapMode: Text.Wrap
      }
      component Action: Button {
        focusable: true
        bordered: true
        enabled: !worker.running
        opacity: enabled ? 1 : 0.45
        horizontalPadding: Style.space(3)
        width: (body.width - 3 * Style.space(5)) / 4
      }
      component Adjust: PanelSlider {
        bar: root.bar
        integer: true
        step: 1
        activeFocusOnTab: true
        width: parent.width
        knobColor: activeFocus ? Commons.Color.accent : Commons.Color.foreground
        Keys.onPressed: event => {
          let key = Util.readingKey(event)
          if (key !== Qt.Key_Left && key !== Qt.Key_Right) return
          moved(Math.max(0, Math.min(maximum, value + (key === Qt.Key_Left ? -1 : 1))))
          event.accepted = true
        }
      }
      Label { text: "Legion Y34wz-30"; font.bold: true; font.pixelSize: Style.font.subtitle }
      Label { text: strings.t(root.connection); opacity: 0.85 }
      Action {
        visible: root.connection !== "ready"
        width: parent.width
        text: strings.t("retry")
        onClicked: root.run("status")
      }
      PanelSeparator {}
      Label { text: strings.t("lighting"); opacity: 0.75 }
      Row {
        spacing: Style.space(5)
        Repeater {
          model: ["solid", "ocean", "spectrum", "theme"]
          Action {
            required property string modelData
            text: strings.t(modelData)
            selected: root.mode === modelData
            enabled: !worker.running && (modelData !== "theme" || root.palette.length === 6)
            onClicked: root.preset(modelData)
          }
        }
      }
      Label { text: strings.t("brightness") + "   " + Commons.I18n.formatNumber(root.level) + "%"; opacity: 0.8 }
      Adjust {
        maximum: 100
        value: root.level
        onMoved: v => { root.level = Math.round(v); root.message = "edited" }
      }
      PanelSeparator {}
      Label { text: strings.t("zones") + "   " + root.colors[root.zone].toUpperCase(); opacity: 0.85 }
      Row {
        spacing: Style.space(5)
        Repeater {
          model: 6
          Action {
            required property int index
            width: (body.width - 5 * Style.space(5)) / 6
            height: Style.space(36)
            onClicked: root.zone = index
            Rectangle {
              anchors.fill: parent
              anchors.margins: Style.space(4)
              color: root.colors[parent.index]
              border.width: root.zone === parent.index || parent.activeFocus ? 2 : 0
              border.color: Commons.Color.foreground
            }
          }
        }
      }
      Repeater {
        model: 3
        Row {
          required property int index
          width: body.width
          spacing: Style.space(8)
          Label { width: Style.space(16); text: "RGB"[parent.index]; anchors.verticalCenter: parent.verticalCenter }
          Adjust {
            width: body.width - Style.space(24)
            maximum: 255
            value: parseInt(root.colors[root.zone].slice(1 + parent.index*2, 3 + parent.index*2),16)
            onMoved: v => root.edit(parent.index, v)
          }
        }
      }
      PanelSeparator {}
      Row {
        spacing: Style.space(5)
        Action { text: strings.t("save"); onClicked: root.run("save") }
        Action {
          text: strings.t("recall")
          enabled: !worker.running && !!root.saved
          onClicked: { root.restore(root.saved); root.message = "edited" }
        }
        Action {
          text: strings.t("off")
          onClicked: { root.level = 0; root.mode = ""; root.message = "edited" }
        }
        Action {
          text: strings.t(root.mode === "theme" ? "sync" : "apply")
          enabled: !worker.running && root.connection === "ready"
          onClicked: root.run(root.mode === "theme" ? "theme" : "apply")
        }
      }
      Label { text: strings.t(root.message || "edited"); opacity: 0.8 }
    }
  }
}
