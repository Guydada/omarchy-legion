// A single in-flight helper owns the USB handle. Drag events replace the queued
// frame, never the running one. Only explicit edits enqueue lighting changes.
import QtQuick

QtObject {
    id: lights
    readonly property var presets: ({
        spectrum: ["#ff294b","#ff901f","#ffdf36","#22d57f","#2288ff","#aa48ff"],
        aurora:   ["#21765f","#28da89","#81f7ad","#37c6d7","#5164ff","#a74bed"],
        sunset:   ["#ffcc55","#ffa039","#fb643a","#eb3871","#b3339b","#6b47ab"],
        ocean:    ["#153b98","#205de5","#0098df","#00bdca","#24ddc1","#9af3dd"]
    })
    property string connection: "absent"
    property bool initialized: false
    property var palette: []
    property var colors: presets.ocean.slice()
    property string mode: "ocean"
    property int level: 65
    property int previousLevel: 65
    property var library: []
    readonly property bool saving: !!favorite || !!(current && current.name)
    property var current: null
    property var pending: null
    property var favorite: null
    property bool check: false
    property bool refresh: false
    signal request(var job)

    function identify() {
        if (colors.every(c => c === colors[0])) return "solid"
        for (let key in presets)
            if (presets[key].join() === colors.join()) return key
        return "custom"
    }
    function restore(item) {
        colors = item.colors.map(c => c.toLowerCase())
        level = item.level
        if (level > 0) previousLevel = level
        mode = item.sync ? "theme" : identify()
    }
    function preset(name) {
        if (name === "theme" && palette.length !== 6) return
        colors = (name === "theme" ? palette : presets[name]).slice()
        mode = name
        if (!level) level = previousLevel
        changed()
    }
    function colorAt(zone, hex) {
        if (!/^#[0-9a-f]{6}$/i.test(hex) || zone < -1 || zone > 5) return
        let next = colors.slice()
        if (zone === -1) next.fill(hex.toLowerCase())
        else next[zone] = hex.toLowerCase()
        colors = next
        mode = identify()
        if (!level) level = previousLevel
        changed()
    }
    function brightness(value) {
        level = Math.max(0, Math.min(100, Math.round(value)))
        if (level) previousLevel = level
        changed()
    }
    function togglePower() { brightness(level ? 0 : previousLevel) }
    function snapshot(action) { return {action:action, colors:colors.slice(), level:level} }
    function changed() {
        if (connection !== "ready") return
        pending = snapshot(mode === "theme" ? "theme" : "apply")
        if (!throttle.running) throttle.start()
    }
    property Timer throttle: Timer { interval: 40; onTriggered: lights.pump() }
    function store(name, remove) {
        if (saving) return
        let job = remove ? {action:"delete"} : snapshot("save")
        job.name = name
        favorite = job
        pump()
    }
    function recall(item) { restore(item); changed() }
    function scan() { check = true; pump() }
    function themeChanged() { refresh = true; pump() }
    function pump() {
        if (current) return
        if (favorite) { current = favorite; favorite = null }
        else if (pending) {
            if (throttle.running) return
            current = pending
            pending = null
        } else if (check) { current = {action:"status"}; check = false }
        else if (refresh) { current = {action:"refresh"}; refresh = false }
        else return
        request(current)
    }
    function finish(data) {
        if (data.theme) {
            palette = data.theme
            connection = data.status
            initialized = true
        }
        if (data.library) library = data.library
        if (data.status === "sent" && data.last.sync) palette = data.last.colors
        if (!pending && data.last && (data.theme || data.status === "sent")) restore(data.last)
        if (!["ready","sent","saved","idle"].includes(data.status)) {
            connection = data.status
            pending = null
            refresh = false
            throttle.stop()
        }
        current = null
        Qt.callLater(pump)
    }
}
