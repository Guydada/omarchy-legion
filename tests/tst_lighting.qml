// Run in Qt Quick Test with an isolated model and a simulated slow USB writer.
// No desktop or controller access is needed.
import QtQuick
import QtTest
import ".."

TestCase {
    name: "Lighting"
    Component { id: picker; ColorField { width: 300 } }
    function test_picker() {
        let field = createTemporaryObject(picker, this)
        let edits = []
        field.picked.connect(color => edits.push(color))
        field.load("#18b5a6")
        compare(field.hex, "#18b5a6")
        compare(edits.length, 0)
        field.adjust(true, 1/3, 0)
        field.adjust(false, 2, -1)
        compare(edits[1], "#00ff00")
        field.adjust(false, 0, 1)
        compare(field.hex, "#000000")
        field.adjust(false, 1, 0)
        compare(field.hex, "#00ff00")
    }
    Component { id: model; Lighting {} }
    property var lights
    property var jobs
    function init() {
        jobs = []
        lights = createTemporaryObject(model, this)
        lights.connection = "ready"
        lights.request.connect(job => jobs = jobs.concat([job]))
    }
    function test_library_while_dragging() {
        lights.brightness(33)
        tryCompare(this, "count", 1)
        lights.store("Moonrise", false)
        lights.brightness(41)
        lights.finish({status:"sent", last:jobs[0]})
        tryCompare(this, "count", 2)
        compare(jobs[1].level, 33)
        compare(jobs[1].name, "Moonrise")
        lights.finish({status:"saved", library:[jobs[1]]})
        tryCompare(this, "count", 3)
        compare(jobs[2].level, 41)
        lights.finish({status:"sent", last:jobs[2]})
        lights.recall(lights.library[0])
        tryCompare(this, "count", 4)
        compare(jobs[3].level, 33)
    }
    function test_no_write_on_restore() {
        lights.restore({colors: lights.presets.ocean, level: 40, sync: false})
        compare(lights.mode, "ocean")
        compare(jobs.length, 0)
    }
    function test_latest_drag_wins() {
        lights.preset("spectrum")
        tryCompare(this, "count", 1)
        lights.colorAt(2, "#111111")
        lights.colorAt(2, "#123456")
        lights.brightness(41)
        wait(80)
        compare(jobs.length, 1)
        lights.finish({status:"sent", last:jobs[0]})
        tryCompare(this, "count", 2)
        compare(jobs[1].colors[2], "#123456")
        compare(jobs[1].colors[1], "#ff901f")
        compare(jobs[1].level, 41)
    }
    readonly property int count: jobs ? jobs.length : 0
    function test_zone_and_solid() {
        lights.colorAt(-1, "#123456")
        compare(lights.colors, Array(6).fill("#123456"))
        lights.colorAt(4, "#abcdef")
        compare(lights.colors[4], "#abcdef")
        compare(lights.colors[3], "#123456")
        compare(lights.mode, "custom")
    }
    function test_off_preserves_brightness() {
        lights.brightness(40)
        lights.togglePower()
        compare(lights.level, 0)
        lights.togglePower()
        compare(lights.level, 40)
    }
    function test_theme() {
        lights.palette = lights.presets.ocean
        lights.preset("theme")
        lights.brightness(32)
        tryCompare(this, "count", 1)
        compare(jobs[0].action, "theme")
        lights.colorAt(1, "#123456")
        lights.finish({status:"sent", last:jobs[0]})
        tryCompare(this, "count", 2)
        compare(jobs[1].action, "apply")
    }
    function test_cancel_on_error() {
        lights.brightness(12)
        tryCompare(this, "count", 1)
        lights.brightness(14)
        lights.finish({status:"usb"})
        wait(100)
        compare(jobs.length, 1)
        compare(lights.connection, "usb")
    }
}
