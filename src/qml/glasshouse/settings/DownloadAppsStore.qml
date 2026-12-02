import QtQuick
import Elixir 1.0
import "../Plain.js" as Plain

// Elixir's own download apps: how hard they work, and how each is doing. Asked for while the group
// is in sight, one request at a time, again every fifteen seconds.
//
// The page sets `active` while the group is in sight. A read is sent when it turns true, and again
// 15 seconds after the last read ended while the apps are shown. A refusal (the person is not the
// one who runs the server, or the server cannot tell yet who runs it) stops the reading; a server
// that cannot tell yet who runs it is asked again by checkAgain() alone. Nothing is asked from
// inside a change signal of the client. What the client holds before this visit's own first answer
// is not shown.
//
// The client keeps whichever answer came last, read or change. A read that was out when a change
// was sent may hold the speed from before it, so its answer is not taken: a fresh read follows.
//
// A change of speed belongs to the pressed control's Ask:
//     store.setSpeed(ask, store.options[i].id)
// It is one request under that Ask's ticket; its end is heard by the ticket. The client takes the
// answer itself; no read follows.
Item {
    id: root
    visible: false

    // In sight, set by the page.
    property bool active: false
    // How long a read and a change are waited for (milliseconds).
    property int readLimit: 20000
    property int writeLimit: 30000

    // "" before the start; then loading | shown | stale | failed | notOwner | ownerNotTold |
    // signedOut, as the add-on store's settings have them.
    property string phase: ""
    property string failure: ""              // the reason, in plain words, for "failed"

    // The speed. `options` are the server's own choices, as it sends them: { id, label,
    // description }. `labels` and `index` are for the choice control.
    property string profile: ""
    property var options: []
    readonly property var labels: options.map(function(one) { return one.label })
    readonly property int index: indexOf(profile)
    property int pending: 0                  // download apps not yet changed to the speed

    // One row per download app, by its id: { instanceId, name, word, tone, line }.
    KeyedListModel {
        id: list
        keyFields: ["instanceId"]
        fields: ["instanceId", "name", "word", "tone", "line"]
    }
    readonly property alias apps: list
    property int count: 0

    property double readTicket: 0
    property double writeTicket: 0
    readonly property bool writing: writeTicket !== 0
    readonly property bool showing: phase === "shown" || phase === "stale"

    // ---- the store's own words ----
    readonly property string loadingWords: "Checking the download apps…"
    readonly property string pendingLine: pending === 1 ? "1 download app is changing to it."
                                                        : pending + " download apps are changing to it."
    readonly property string emptyWords: "No download apps yet."
    readonly property string failedWords: "Could not check the download apps."
    readonly property string couldNotChange: "Could not change the speed."
    readonly property var healthWords: ({
        "healthy": { word: "Working", tone: "good" },
        "degraded": { word: "Having trouble", tone: "attention" },
        "unhealthy": { word: "Not working", tone: "bad" },
        "unknown": { word: "Not checked yet", tone: "quiet" },
        "": { word: "Not checked yet", tone: "quiet" },
        "disabled": { word: "Off", tone: "quiet" }
    })
    // What an app's sync state says: only a change of speed under way, or a speed never given.
    readonly property var syncWords: ({
        "pending_update": "Changing to the new speed",
        "pending_bootstrap": "Not given a speed yet"
    })

    // ---- bookkeeping ----
    property bool started: false
    property string who: ""
    property bool loadPending: false
    property var lostReads: []
    property var lostWrites: []
    // The read that was out when a change was sent: its answer may hold the speed from before.
    property double spoiledRead: 0

    // ---- words from what the server says ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function indexOf(id) {
        for (var i = 0; i < options.length; ++i) {
            if (options[i].id === id) {
                return i
            }
        }
        return -1
    }
    // The chosen speed's own description, as the server sends it; "" when there is none or it
    // holds a word the app never says.
    function speedLine(profileId) {
        var at = indexOf(profileId)
        var said = at < 0 ? "" : words(options[at].description).trim()
        return Plain.neverSaid.test(said) ? "" : said
    }
    // Bytes per second, counted by 1000: "640 B/s", "52.3 KB/s", "2.1 MB/s".
    function rateWords(bytes) {
        if (bytes < 1000) {
            return Math.round(bytes) + " B/s"
        }
        if (bytes < 1000000) {
            return (bytes / 1000).toFixed(1) + " KB/s"
        }
        return (bytes / 1000000).toFixed(1) + " MB/s"
    }
    function rowFor(app) {
        var health = words(app.healthState).trim().toLowerCase()
        var said = Object.prototype.hasOwnProperty.call(healthWords, health) ? healthWords[health]
                 : { word: "Not known", tone: "quiet" }
        var parts = []
        if (typeof app.downloadRateBps === "number" && isFinite(app.downloadRateBps)) {
            parts.push("↓ " + rateWords(Math.max(0, app.downloadRateBps)))
        }
        if (typeof app.activeItems === "number" && app.activeItems > 0) {
            parts.push(app.activeItems + " downloading")
        }
        var sync = words(app.syncState).trim().toLowerCase()
        if (Object.prototype.hasOwnProperty.call(syncWords, sync)) {
            parts.push(syncWords[sync])
        }
        if (words(app.telemetryError).trim() !== "") {
            parts.push("Could not read how it is doing")
        }
        return { instanceId: words(app.instanceId), name: words(app.name), word: said.word, tone: said.tone,
                 line: parts.join("  ·  ") }
    }
    // The reason a read or a change failed, in plain words; "" when the server's sentence holds
    // a word the app never says.
    function reason(message) {
        var plain = Plain.reason(message)
        return plain.indexOf("The server said:") === 0 && Plain.neverSaid.test(words(message)) ? "" : plain
    }

    // Copies what the client holds now. Lists from the client are read by length and index.
    function take() {
        profile = words(apiClient.extensionsDownloaderProfile)
        pending = Number(apiClient.extensionsDownloaderPendingUpdateCount) || 0
        var given = apiClient.extensionsDownloaderProfileOptions
        var choices = []
        var length = given && typeof given.length === "number" ? given.length : 0
        for (var i = 0; i < length; ++i) {
            var one = given[i]
            if (one && words(one.id) !== "") {
                choices.push({ id: words(one.id), label: words(one.label), description: words(one.description) })
            }
        }
        options = choices
        var told = apiClient.extensionsDownloaderTelemetry
        var rows = []
        var count = told && typeof told.length === "number" ? told.length : 0
        for (var j = 0; j < count; ++j) {
            if (told[j] && words(told[j].instanceId) !== "") {
                rows.push(rowFor(told[j]))
            }
        }
        list.setItems(rows)
        root.count = rows.length
    }

    // ---- reading ----

    function signedIn() {
        return apiClient ? String(apiClient.authToken || "") !== "" : false
    }
    function personNow() {
        return String(apiClient.activeProfileId || "") + "|" + String(apiClient.homeRole || "")
    }
    function refused() {
        return phase === "notOwner" || phase === "ownerNotTold"
    }
    function start() {
        if (started) {
            return
        }
        started = true
        who = personNow()
        phase = signedIn() ? "loading" : "signedOut"
        if (active) {
            later()
        }
    }
    // A read a turn later, checked at its own moment.
    function later() {
        if (!loadPending) {
            loadPending = true
            Qt.callLater(function() {
                root.loadPending = false
                root.load()
            })
        }
    }
    // One read. Returns whether it was sent.
    function load() {
        if (!started || !active || !signedIn() || refused() || phase === "signedOut" || readTicket !== 0 || writing) {
            return false
        }
        return send()
    }
    function send() {
        clock.stop()
        var opened = apiClient.beginRequestTicket()
        readTicket = opened
        apiClient.fetchDownloaderProfile()
        apiClient.endRequestTicket(opened)
        return true
    }
    // "Try again" after a failed first read, and "Check again" for a server that cannot tell yet
    // who runs it: the refusal stays said while that read is out. Nothing for someone who does not
    // run the server.
    function checkAgain() {
        if (phase === "ownerNotTold") {
            if (!started || !active || !signedIn() || readTicket !== 0 || writing) {
                return false
            }
            return send()
        }
        return load()
    }
    function readEnded(ticket, ok, result) {
        if (ticket !== readTicket) {
            return
        }
        readTicket = 0
        var spoiled = ticket === spoiledRead
        if (spoiled) {
            spoiledRead = 0
        }
        if (result && result.cancelled === true) {
            return
        }
        if (spoiled) {
            // Its answer may be older than the change: read again, once the change is over.
            later()
            return
        }
        if (ok) {
            take()
            phase = "shown"
        } else {
            failed(Plain.firstMessage(result))
        }
        restartClock()
    }
    function failed(message) {
        var kind = Plain.refusal(message)
        if (kind === "owner") {
            phase = "notOwner"
        } else if (kind === "set-up") {
            phase = "ownerNotTold"
        } else if (showing) {
            phase = "stale"
        } else {
            phase = "failed"
            failure = reason(message)
        }
    }
    function restartClock() {
        if (active && showing) {
            clock.restart()
        } else {
            clock.stop()
        }
    }

    // ---- a change of speed ----

    function changeWords(result) {
        if (result && result.notSent === true) {
            return couldNotChange
        }
        var why = reason(Plain.firstMessage(result))
        return why === "" ? couldNotChange : couldNotChange + " " + why
    }
    function setSpeed(ask, id) {
        var chosen = words(id).trim()
        if (!ask || writing || !showing || chosen === "" || chosen === profile || indexOf(chosen) < 0) {
            return false
        }
        ask.judge = null
        ask.explain = root.changeWords
        ask.retryVia = null
        return ask.run(function() {
            if (root.writeTicket !== 0) {
                return
            }
            root.writeTicket = ask.ticket
            root.spoiledRead = root.readTicket
            apiClient.updateDownloaderProfile(chosen)
        })
    }
    function writeEnded(ticket, ok, result) {
        if (ticket !== writeTicket) {
            return
        }
        writeTicket = 0
        finishWrite(ok, result)
    }
    function finishWrite(ok, result) {
        if (result && result.cancelled === true) {
            return
        }
        if (ok) {
            take()
        } else {
            var kind = Plain.refusal(Plain.firstMessage(result))
            if (kind === "owner") {
                phase = "notOwner"
            } else if (kind === "set-up") {
                phase = "ownerNotTold"
            }
        }
        restartClock()
    }

    // ---- a sign-out, a new sign-in, another person ----

    function forget() {
        phase = "signedOut"
        failure = ""
        profile = ""
        options = []
        pending = 0
        list.clear()
        count = 0
        readTicket = 0
        writeTicket = 0
        spoiledRead = 0
        lostReads = []
        lostWrites = []
        clock.stop()
    }
    function startAnew() {
        if (phase !== "signedOut" || !signedIn()) {
            return
        }
        started = false
        phase = ""
        start()
    }
    function restart() {
        who = personNow()
        if (phase === "signedOut" || !signedIn()) {
            return
        }
        failure = ""
        profile = ""
        options = []
        pending = 0
        list.clear()
        count = 0
        // What is out was asked for the earlier person: its end is no longer heard.
        readTicket = 0
        writeTicket = 0
        spoiledRead = 0
        lostReads = []
        lostWrites = []
        clock.stop()
        phase = "loading"
        if (active) {
            later()
        }
    }

    onActiveChanged: {
        if (!active) {
            clock.stop()
        } else if (started) {
            later()
        }
    }

    // Every handler only copies, sets state and schedules.
    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onExtensionsDownloaderSettingsChanged() {
            if (root.showing && (root.spoiledRead === 0 || root.readTicket !== root.spoiledRead)) {
                root.take()
            }
        }
        function onAuthTokenChanged() {
            if (!root.started) {
                return
            }
            if (String(apiClient.authToken || "") === "") {
                if (root.phase !== "signedOut") {
                    root.forget()
                }
            } else if (root.phase === "signedOut") {
                root.startAnew()
            }
        }
        function onSessionStateChanged() {
            if (root.started && root.personNow() !== root.who && String(apiClient.homeRole || "") !== "") {
                root.restart()
            }
        }
        // A turn later, so that the pressed control's own Ask has run first.
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) {
                return
            }
            if (ticket === root.readTicket) {
                Qt.callLater(function() { root.readEnded(ticket, ok, result) })
            } else if (ticket === root.writeTicket) {
                Qt.callLater(function() { root.writeEnded(ticket, ok, result) })
            } else if (root.lostReads.indexOf(ticket) >= 0) {
                root.lostReads = root.lostReads.filter(function(one) { return one !== ticket })
                if (ok && root.started && root.phase !== "signedOut" && !root.refused()) {
                    Qt.callLater(function() {
                        root.take()
                        root.phase = "shown"
                        root.restartClock()
                    })
                }
            } else if (root.lostWrites.indexOf(ticket) >= 0) {
                root.lostWrites = root.lostWrites.filter(function(one) { return one !== ticket })
                Qt.callLater(function() { root.finishWrite(ok, result) })
            }
        }
    }

    Timer {
        id: clock
        objectName: "downloadAppsTimer"
        interval: 15000
        repeat: false
        onTriggered: root.load()
    }
    LoadWatch {
        id: readWatch
        objectName: "downloadAppsReadWatch"
        ticket: root.readTicket
        limit: root.readLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.readTicket) {
                return
            }
            if (ticket !== root.spoiledRead) {
                root.lostReads = root.lostReads.concat([ticket])
            }
            root.readEnded(ticket, false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                            failures: [{ message: readWatch.said, followUp: false }] })
        }
    }
    LoadWatch {
        id: writeWatch
        objectName: "downloadAppsWriteWatch"
        ticket: root.writeTicket
        limit: root.writeLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.writeTicket) {
                return
            }
            root.lostWrites = root.lostWrites.concat([ticket])
            root.writeTicket = 0
            root.restartClock()
        }
    }

    Component.onCompleted: start()
}
