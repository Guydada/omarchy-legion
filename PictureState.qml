// Serialize DDC commands for the lifetime of the bar widget, across popup closes.
// Keep only the last unsent edit per control. Reconcile after a quiet interval,
// never replacing a user's newer edit with an older monitor reply.
import QtQuick

QtObject {
    id: state
    property var values: ({})
    property var options: ({})
    property string status: "reading"
    property var pending: []
    property var expected: ({})
    property var current: null
    property bool fullRead: false
    readonly property bool busy: current !== null || pending.length > 0 || settle.running
    signal request(var args)
    property Timer settle: Timer { interval: 240; onTriggered: state.pump() }

    function refresh() {
        fullRead = true
        pump()
    }
    function edit(key, value) {
        if (values[key] === undefined || values[key] === value) return
        let next = Object.assign({}, values)
        next[key] = value
        values = next
        pending = pending.filter(k => k !== key).concat([key])
        expected[key] = value
        status = "checking"
        settle.restart()
        pump()
    }
    function pump() {
        if (current) return
        if (pending.length) {
            let key = pending[0]
            pending = pending.slice(1)
            current = ["--live", key, String(values[key])]
        } else {
            if (settle.running) return
            let keys = Object.keys(expected)
            if (!fullRead && !keys.length) return
            // Mode changes may alter other settings. Plain sliders only need
            // the touched registers checked, not the entire monitor.
            current = fullRead || keys.some(k => options[k]) ? [] : ["--read"].concat(keys)
            fullRead = false
            if (!keys.length) status = "reading"
        }
        request(current)
    }
    function finish(data) {
        if (data.status === "ok") {
            let actual = data.values || {}
            let next = current.length ? Object.assign({}, values) : {}
            Object.assign(next, actual)
            let mismatch = false
            for (let key of Object.keys(expected)) {
                if (pending.includes(key)) next[key] = expected[key]
                else if (actual[key] !== expected[key]) {
                    mismatch = true
                    if (actual[key] === undefined) delete next[key]
                }
            }
            for (let key of Object.keys(expected))
                if (!pending.includes(key)) delete expected[key]
            if (data.options) options = data.options
            values = next
            status = pending.length ? "checking" : mismatch ? "mismatch" : "ok"
        } else if (data.status !== "sent") {
            settle.stop()
            fullRead = false
            pending = []
            expected = {}
            values = {}
            status = data.status || "ddcError"
        }
        current = null
        Qt.callLater(pump)
    }
}
