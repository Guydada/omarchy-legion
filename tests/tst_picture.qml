// Slow monitor simulation. Every emitted request stays in flight until finish().
// Exercise drags, interleaved edits and late readbacks without monitor access.
import QtQuick
import QtTest
import ".."

TestCase {
    name: "Picture"
    Component { id: model; PictureState {} }
    property var panel
    property var jobs
    readonly property int count: jobs ? jobs.length : 0
    function init() {
        jobs = []
        panel = createTemporaryObject(model, this)
        panel.request.connect(args => jobs = jobs.concat([args]))
        panel.refresh()
        compare(jobs[0], [])
        panel.finish({status:"ok", values:{brightness:92, contrast:75, hdr:1}, options:{hdr:{0:"off",1:"automatic"}}})
    }
    function test_live_drag() {
        panel.edit("brightness", 91)
        compare(jobs[1], ["--live", "brightness", "91"])
        for (let v = 90; v >= 30; --v) panel.edit("brightness", v)
        compare(panel.values.brightness, 30)
        compare(count, 2)
        panel.finish({status:"sent"})
        tryCompare(this, "count", 3)
        compare(jobs[2], ["--live", "brightness", "30"])
        panel.finish({status:"sent"})
        tryCompare(this, "count", 4)
        compare(jobs[3], ["--read", "brightness"])
        panel.finish({status:"ok", values:{brightness:32}})
        compare(panel.status, "mismatch")
        compare(panel.values.brightness, 32)
        compare(panel.values.contrast, 75)
    }
    function test_mode_and_slider() {
        panel.edit("hdr", 0)
        panel.edit("brightness", 60)
        panel.edit("hdr", 1)
        panel.edit("brightness", 78)
        panel.finish({status:"sent"})
        tryCompare(this, "count", 3)
        compare(jobs[2], ["--live","hdr","1"])
        panel.finish({status:"sent"})
        tryCompare(this, "count", 4)
        compare(jobs[3], ["--live","brightness","78"])
        panel.finish({status:"sent"})
        tryCompare(this, "count", 5)
        compare(jobs[4], [])
    }
    function test_stale_read_and_failure() {
        panel.refresh()
        panel.edit("contrast", 66)
        panel.finish({status:"ok", values:{contrast:75}})
        compare(panel.values.contrast, 66)
        tryCompare(this, "count", 3)
        panel.edit("contrast", 67)
        panel.finish({status:"unbound"})
        wait(350)
        compare(count, 3)
        compare(panel.values, {})
        compare(panel.status, "unbound")
    }
}
