// Inline HSV controls. Preserve hue when the pointer crosses gray or black.
// Loading a color never emits a user edit.
import QtQuick

Column {
    id: field
    property real hue: 0
    property real saturation: 0
    property real value: 1
    property real unit: 1
    property color accent: "white"
    property string fieldLabel
    property string hueLabel
    readonly property string hex: Qt.hsva(hue, saturation, value, 1).toString()
    signal picked(string rgb)
    spacing: 9 * unit
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    function load(rgb) {
        if (!/^#[a-f0-9]{6}$/i.test(rgb)) return
        let c = Qt.color(rgb)
        if (c.hsvHue >= 0) hue = c.hsvHue
        saturation = c.hsvSaturation
        value = c.hsvValue
    }
    function clamp(x) { return Math.min(1, Math.max(0, x)) }
    function adjust(isHue, x, y) {
        if (isHue) hue = clamp(x)
        else { saturation = clamp(x); value = 1 - clamp(y) }
        picked(hex)
    }
    component Handle: Rectangle {
        width: 14 * field.unit
        height: width
        radius: width / 2
        border.width: 2
        border.color: "white"
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            radius: width / 2
            color: "transparent"
            border.color: "#66000000"
        }
    }
    component Pad: Item {
        property bool isHue: false
        width: field.width
        activeFocusOnTab: true
        Accessible.name: isHue ? field.hueLabel : field.fieldLabel
        Accessible.role: Accessible.Slider
        Keys.onPressed: event => {
            let dx = (event.key === Qt.Key_Right) - (event.key === Qt.Key_Left)
            let dy = (event.key === Qt.Key_Down) - (event.key === Qt.Key_Up)
            if (!dx && !dy) return
            field.adjust(isHue, isHue ? field.hue + (dx - dy) / 360 : field.saturation + dx / 100,
                         1 - field.value + dy / 100)
            event.accepted = true
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            color: "transparent"
            border.color: field.accent
            visible: parent.activeFocus
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.CrossCursor
            z: 2
            function move(mouse) {
                field.adjust(parent.isHue, mouse.x / width, mouse.y / height)
            }
            onPressed: mouse => { parent.forceActiveFocus(); move(mouse) }
            onPositionChanged: mouse => { if (pressed) move(mouse) }
        }
    }
    Pad {
        height: 118 * field.unit
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "white" }
                GradientStop { position: 1; color: Qt.hsva(field.hue, 1, 1, 1) }
            }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#00000000" }
                GradientStop { position: 1; color: "black" }
            }
        }
        Handle {
            x: field.saturation * parent.width - width / 2
            y: (1 - field.value) * parent.height - height / 2
            color: field.hex
        }
    }
    Pad {
        isHue: true
        height: 24 * field.unit
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 10 * field.unit
            radius: height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#ff0000" }
                GradientStop { position: 1/6; color: "#ffff00" }
                GradientStop { position: 2/6; color: "#00ff00" }
                GradientStop { position: 3/6; color: "#00ffff" }
                GradientStop { position: 4/6; color: "#0000ff" }
                GradientStop { position: 5/6; color: "#ff00ff" }
                GradientStop { position: 1; color: "#ff0000" }
            }
        }
        Handle {
            anchors.verticalCenter: parent.verticalCenter
            x: field.hue * parent.width - width / 2
            color: Qt.hsva(field.hue, 1, 1, 1)
        }
    }
}
