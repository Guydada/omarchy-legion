// Native bar panel for the Y34wz-30 light strip.
// Lighting serializes edits. Only its helper process touches the USB device.
// Opening the panel queries status without reapplying the last color.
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
  manageIpc: false
  property string page: "lighting"
  function showPage(name) {
    page = name
    if (!opened) open()
    else if (name !== "lighting" && panel.loadedContent) panel.loadedContent.readSettings()
  }
  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function picture(): void { root.showPage("picture") }
    function color(): void { root.showPage("color") }
    function lighting(): void { root.showPage("lighting") }
  }
  readonly property string helper: decodeURIComponent(Qt.resolvedUrl("legion.py").toString().replace(/^file:\/\//, ""))
  visible: lights.connection !== "absent" || opened || moduleName === "preview"
  implicitWidth: visible ? icon.implicitWidth : 0
  implicitHeight: visible ? icon.implicitHeight : 0
  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  PictureState {
    id: picture
    onRequest: args => {
      let script = decodeURIComponent(Qt.resolvedUrl("picture.py").toString().replace(/^file:\/\//, ""))
      ddc.command = ["timeout", "-k", "1", "15", "python3", "-B", script].concat(args)
      ddc.running = true
    }
  }
  Process {
    id: ddc
    stdout: StdioCollector { id: response }
    onExited: {
      let data
      try { data = JSON.parse(response.text) }
      catch (err) { data = {status:"ddcError"} }
      picture.finish(data)
    }
  }
  Lighting {
    id: lights
    onRequest: job => {
      let args = ["timeout", "-k", "1", "5", "python3", "-B", root.helper, job.action]
      if (job.colors) args = args.concat([String(job.level)], job.colors)
      if (job.name) args.push("--name=" + job.name)
      worker.command = args
      worker.running = true
    }
  }
  Process {
    id: worker
    stdout: StdioCollector { id: result }
    onExited: {
      let response
      try { response = JSON.parse(result.text) }
      catch (err) { response = {status:"error"} }
      lights.finish(response)
    }
  }
  Component.onCompleted: lights.scan()
  onOpenedChanged: {
    if (opened) {
      lights.scan()
      Qt.callLater(function() {
        if (root.opened && root.page !== "lighting" && panel.loadedContent) panel.loadedContent.readSettings()
      })
    }
    else if (panel.loadedContent) panel.loadedContent.editing = -2
  }
  Connections {
    target: Quickshell
    function onScreensChanged() { rescan.restart() }
  }
  Timer { id: rescan; interval: 450; onTriggered: lights.scan() }
  Connections {
    target: Commons.Color
    function onThemeShellValuesChanged() { if (lights.initialized && root.moduleName !== "preview") refresh.restart() }
  }
  Timer { id: refresh; interval: 400; onTriggered: lights.themeChanged() }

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
      readonly property int gap: Style.space(6)
      readonly property var catalog: strings
      readonly property bool lighting: root.page === "lighting"
      function readSettings() { picture.refresh() }
      readonly property bool ready: lights.connection === "ready"
      property bool expanded: true
      property bool libraryOpen: false
      property int page: 0
      property string deleting: ""
      function library(show) {
        libraryOpen = show
        editing = -2
        deleting = ""
        page = 0
        entry.clear()
      }
      // -2 closes the picker, -1 edits the entire strip, 0..5 edit one zone.
      property int editing: -2
      readonly property string chosen: lights.colors[Math.max(0, editing)]
      function pick(zone) {
        libraryOpen = false
        editing = editing === zone ? -2 : zone
        if (editing !== -2) picker.load(chosen)
      }
      onChosenChanged: if (editing !== -2 && picker.hex !== chosen) picker.load(chosen)
      Keys.onEscapePressed: {
        if (libraryOpen) library(false)
        else if (editing !== -2) editing = -2
        else root.close()
      }
      component Label: Text {
        textFormat: Text.PlainText
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        color: Commons.Color.popups.text
      }
      component Action: Button {
        focusable: true
        enabled: body.ready
        opacity: enabled ? 1 : 0.45
        horizontalPadding: Style.space(4)
        width: Style.space(30)
        height: Style.space(32)
        Accessible.name: tooltipText || text
      }
      component Ribbon: Row {
        property var stops: []
        Repeater {
          model: parent.stops
          Rectangle {
            required property string modelData
            width: parent.width / 6
            height: parent.height
            color: modelData
          }
        }
      }

      Row {
        width: parent.width
        spacing: body.gap
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: "󰍹  Y34wz-30"
          font.pixelSize: Style.font.subtitle
          font.bold: true
          width: parent.width - source.width - (power.visible ? power.width : 0) - 2 * body.gap
        }
        Label {
          id: source
          anchors.verticalCenter: parent.verticalCenter
          text: body.lighting ? (body.ready ? strings.t(lights.level ? lights.mode : "off") : "")
                              : ({15:"DisplayPort",17:"HDMI 1",18:"HDMI 2",49:"USB-C"})[settingsPanel.values.input] || "DDC/CI"
          opacity: 0.8
        }
        Action {
          id: power
          visible: body.lighting
          iconText: "󰐥"
          tooltipText: strings.t(lights.level ? "turnOff" : "turnOn")
          foreground: lights.level ? Commons.Color.accent : Commons.Color.foreground
          onClicked: lights.togglePower()
        }
      }
      Row {
        width: body.width
        spacing: body.gap
        Repeater {
          model: ["lighting", "picture", "color"]
          Action {
            required property string modelData
            width: (body.width - 2 * body.gap) / 3
            enabled: true
            selected: root.page === modelData
            text: strings.t(modelData)
            onClicked: root.showPage(modelData)
          }
        }
      }
      PanelSeparator {}
      PictureControls {
        id: settingsPanel
        monitor: picture
        width: body.width
        visible: !body.lighting
        page: root.page
        bar: root.bar
        strings: body.catalog
      }
      Column {
        visible: body.lighting
        width: body.width
        spacing: body.spacing
        Label {
          visible: !body.ready
          width: parent.width
          wrapMode: Text.Wrap
          text: strings.t(lights.connection)
        }
        Action {
          visible: !body.ready
          enabled: true
          width: parent.width
          text: strings.t("retry")
          bordered: true
          onClicked: lights.scan()
        }

        Row {
          width: parent.width
          spacing: body.gap
          Action {
            id: swatch
            width: Style.space(42)
            selected: body.editing === -1
            tooltipText: strings.t("choose")
            onClicked: body.pick(-1)
            Ribbon {
              anchors.centerIn: parent
              width: Style.space(32)
              height: Style.space(20)
              stops: lights.colors
            }
          }
          PanelSlider {
            anchors.verticalCenter: parent.verticalCenter
            bar: root.bar
            width: parent.width - swatch.width - palettes.width - percent.width - 3 * body.gap
            maximum: 100
            integer: true
            step: 1
            value: lights.level
            enabled: body.ready
            activeFocusOnTab: true
            Accessible.name: strings.t("brightness")
            knobColor: activeFocus ? Commons.Color.accent : Commons.Color.foreground
            onMoved: v => lights.brightness(v)
            Keys.onPressed: event => {
              let key = Util.readingKey(event)
              if (key !== Qt.Key_Left && key !== Qt.Key_Right) return
              lights.brightness(value + (key === Qt.Key_Left ? -1 : 1))
              event.accepted = true
            }
          }
          Action {
            id: palettes
            iconText: "󰏘"
            selected: body.expanded
            tooltipText: strings.t("palettes")
            onClicked: {
              body.library(false)
              body.expanded = !body.expanded
              body.editing = -2
            }
          }
          Label {
            id: percent
            width: Style.space(40)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: Commons.I18n.formatNumber(lights.level) + "%"
          }
        }
        PanelSeparator { visible: body.expanded }
        Row {
          visible: body.expanded
          width: parent.width
          spacing: body.gap
          Repeater {
            model: ["spectrum","aurora","sunset","ocean"]
            Action {
              required property string modelData
              width: (body.width - 3 * body.gap) / 4
              height: Style.space(48)
              selected: lights.mode === modelData
              tooltipText: strings.t(modelData)
              onClicked: { body.library(false); lights.preset(modelData) }
              Column {
                anchors.centerIn: parent
                width: parent.width - Style.space(8)
                spacing: body.gap
                Ribbon {
                  width: parent.width
                  height: Style.space(8)
                  stops: lights.presets[parent.parent.modelData]
                }
                Label {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: strings.t(parent.parent.modelData)
                  font.bold: parent.parent.selected
                  font.pixelSize: Style.font.caption
                }
              }
            }
          }
        }
        Row {
          visible: body.expanded
          width: parent.width
          spacing: body.gap
          Repeater {
            model: 6
            Action {
              required property int index
              width: (body.width - 5 * body.gap) / 6
              height: Style.space(50)
              selected: body.editing === index
              tooltipText: strings.t("zone").arg(Commons.I18n.formatNumber(index + 1))
              onClicked: body.pick(index)
              Column {
                anchors.centerIn: parent
                spacing: Style.space(5)
                Rectangle {
                  width: (body.width - 5 * body.gap) / 6 - Style.space(8)
                  height: Style.space(22)
                  radius: height / 2
                  color: lights.colors[parent.parent.index]
                  border.width: parent.parent.selected ? 2 : 1
                  border.color: parent.parent.selected ? Commons.Color.foreground : "#40000000"
                }
                Label {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: parent.parent.tooltipText
                  font.pixelSize: Style.font.caption
                }
              }
            }
          }
        }

        Column {
          visible: body.editing !== -2 && body.ready
          width: body.width
          spacing: Style.space(8)
          Row {
            width: parent.width
            spacing: body.gap
            Label {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - hex.width - closePicker.width - 2 * body.gap
              text: body.editing < 0 ? strings.t("all") : strings.t("zone").arg(Commons.I18n.formatNumber(body.editing + 1))
            }
            TextField {
              id: hex
              width: Style.space(96)
              Accessible.name: strings.t("hex")
              maximumLength: 7
              validator: RegularExpressionValidator { regularExpression: /#?[a-fA-F0-9]{6}/ }
              text: body.chosen.toUpperCase()
              selectByMouse: true
              onActiveFocusChanged: {
                if (activeFocus) selectAll()
                else text = Qt.binding(() => body.chosen.toUpperCase())
              }
              onTextEdited: {
                if (!acceptableInput) return
                let color = "#" + text.replace("#", "").toLowerCase()
                picker.load(color)
                lights.colorAt(body.editing, color)
              }
            }
            Action {
              id: closePicker
              iconText: "󰅖"
              tooltipText: strings.t("close")
              onClicked: body.editing = -2
            }
          }
          ColorField {
            id: picker
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - Style.space(18)
            unit: Style.space(100) / 100
            accent: Commons.Color.accent
            fieldLabel: strings.t("sv")
            hueLabel: strings.t("hue")
            onPicked: rgb => lights.colorAt(body.editing, rgb)
          }
        }
        PanelSeparator { visible: body.expanded }
        Row {
          width: parent.width
          visible: body.expanded
          spacing: body.gap
          Action {
            width: (body.width - body.gap) / 2
            iconText: "󰔎"
            text: strings.t("theme")
            selected: lights.mode === "theme"
            enabled: body.ready && lights.palette.length === 6
            tooltipText: strings.t("sync")
            onClicked: { body.library(false); lights.preset("theme") }
          }
          Action {
            width: (body.width - body.gap) / 2
            iconText: "󰆓"
            selected: body.libraryOpen
            text: strings.t("library")
            onClicked: body.library(!body.libraryOpen)
          }
        }
        Column {
          visible: body.expanded && body.libraryOpen
          width: body.width
          spacing: body.gap
          Row {
            width: parent.width
            spacing: body.gap
            TextField {
              id: entry
              width: parent.width - save.width - body.gap
              placeholderText: strings.t("name")
              maximumLength: 24
              readonly property bool exists: lights.library.some(p => p.name === text.trim())
              onAccepted: if (save.enabled) save.clicked()
            }
            Action {
              id: save
              text: strings.t(entry.exists ? "replace" : "save")
              width: Style.space(84)
              enabled: body.ready && !lights.saving && entry.text.trim().length > 0
                       && !/[<>\x00-\x1f\x7f]/.test(entry.text) && (entry.exists || lights.library.length < 32)
              bordered: true
              onClicked: {
                lights.store(entry.text.trim(), false)
                body.deleting = ""
                body.page = 0
                entry.clear()
              }
            }
          }
          Repeater {
            model: lights.library.slice(body.page, body.page + 3)
            Row {
              required property var modelData
              id: itemRow
              width: body.width
              spacing: body.gap
              Action {
                width: parent.width - remove.width - body.gap
                tooltipText: strings.t("recall")
                onClicked: {
                  lights.recall(itemRow.modelData)
                  entry.text = itemRow.modelData.name
                  body.deleting = ""
                }
                Row {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width
                  spacing: body.gap
                  Ribbon {
                    width: Style.space(60)
                    height: Style.space(12)
                    anchors.verticalCenter: parent.verticalCenter
                    stops: itemRow.modelData.colors
                  }
                  Label {
                    width: parent.width - Style.space(60) - body.gap
                    text: itemRow.modelData.name
                    elide: Text.ElideRight
                  }
                }
              }
              Action {
                id: remove
                readonly property bool confirm: body.deleting === itemRow.modelData.name
                width: confirm ? Style.space(84) : Style.space(32)
                text: confirm ? strings.t("confirm") : ""
                iconText: confirm ? "" : "󰆴"
                tooltipText: strings.t("delete")
                enabled: body.ready && !lights.saving
                onClicked: {
                  if (!confirm) { body.deleting = itemRow.modelData.name; return }
                  lights.store(itemRow.modelData.name, true)
                  body.deleting = ""
                  entry.clear()
                  if (body.page && body.page + 1 >= lights.library.length) body.page -= 3
                }
              }
            }
          }
          Row {
            visible: lights.library.length > 3
            anchors.horizontalCenter: parent.horizontalCenter
            Action {
              text: strings.t("prev")
              enabled: body.page > 0
              width: Style.space(95)
              onClicked: { body.page -= 3; body.deleting = "" }
            }
            Action {
              text: strings.t("next")
              enabled: body.page + 3 < lights.library.length
              width: Style.space(95)
              onClicked: { body.page += 3; body.deleting = "" }
            }
          }
        }
      }
    }
  }
}
