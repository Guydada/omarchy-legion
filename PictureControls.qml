// Monitor controls stay interactive while PictureState sends edits.
// PanelSlider emits moved for pointer motion and wheel ticks.
// Release also fires for wheel ticks, so never submit twice.
import QtQuick
import qs.Ui
import qs.Commons
import qs.Commons as Commons

Column {
  id: view
  required property string page
  required property var bar
  required property var strings
  required property var monitor
  readonly property var values: monitor.values
  readonly property var options: monitor.options
  readonly property bool colorPage: page === "color"
  spacing: Style.space(12)

  function title(key) { return strings.t(key === "brightness" ? "screenBrightness" : key) }
  component Label: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    color: Commons.Color.popups.text
  }
  component Setting: Row {
    required property string modelData
    id: setting
    property var choices: view.options[modelData] || {}
    visible: choices[view.values[modelData]] !== undefined
    width: view.width
    Label {
      width: parent.width - dropdown.width
      anchors.verticalCenter: parent.verticalCenter
      text: view.title(parent.modelData)
    }
    Dropdown {
      id: dropdown
      width: Style.space(156)
      showLabel: false
      label: view.title(parent.modelData)
      // Dropdown assigns its own value on selection. Rebind after readback,
      // including when the monitor refuses a mode and returns the old value.
      Binding on value {
        value: String(view.values[setting.modelData] ?? "")
      }
      options: Object.keys(parent.choices).map(v => ({value:v, label:view.title(parent.choices[v])}))
      onChanged: value => view.monitor.edit(parent.modelData, Number(value))
    }
  }
  component Level: Column {
    id: group
    required property string modelData
    width: view.width
    visible: view.values[modelData] !== undefined
    spacing: Style.space(4)
    Row {
      width: parent.width
      Label {
        width: parent.width - amount.width
        text: view.title(group.modelData)
      }
      Label {
        id: amount
        text: Commons.I18n.formatNumber(Math.round(adjust.liveValue)) + "%"
        opacity: 0.8
      }
    }
    PanelSlider {
      id: adjust
      width: parent.width
      bar: view.bar
      activeFocusOnTab: true
      Accessible.name: view.title(group.modelData)
      maximum: 100
      integer: true
      step: 1
      value: view.values[group.modelData] ?? 0
      knobColor: activeFocus ? Commons.Color.accent : Commons.Color.foreground
      onMoved: v => { if (v !== value) view.monitor.edit(group.modelData, Math.round(v)) }
      Keys.onPressed: event => {
        let key = Util.readingKey(event)
        if (key !== Qt.Key_Left && key !== Qt.Key_Right) return
        let next = Math.min(100, Math.max(0, value + (key === Qt.Key_Right ? 1 : -1)))
        if (next !== value) view.monitor.edit(group.modelData, next)
        event.accepted = true
      }
    }
  }

  Repeater {
    model: view.colorPage ? ["temperature"] : ["game","hdr","dynamic","scaling"]
    Setting {}
  }
  PanelSeparator { visible: Object.keys(view.values).length > 0 }
  Repeater {
    model: view.colorPage ? ["red","green","blue"] : ["brightness","contrast","volume"]
    Level {}
  }
  Label {
    visible: view.colorPage && view.values.temperature !== undefined
    width: parent.width
    wrapMode: Text.Wrap
    opacity: 0.75
    text: view.title("gainNote")
  }
  Label {
    visible: !view.colorPage && view.values.overdrive >= 3 && view.values.overdrive <= 7
    width: parent.width
    opacity: 0.75
    text: view.title("overdrive").arg(Math.max(0, (view.values.overdrive || 0) - 2))
  }
  PanelSeparator {}
  Row {
    width: parent.width
    Label {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - retry.width
      wrapMode: Text.Wrap
      font.pixelSize: Style.font.caption
      opacity: 0.85
      text: view.title(view.monitor.status)
    }
    Button {
      id: retry
      focusable: true
      iconText: "󰑐"
      tooltipText: view.title("refresh")
      enabled: !view.monitor.busy
      onClicked: view.monitor.refresh()
    }
  }
}
