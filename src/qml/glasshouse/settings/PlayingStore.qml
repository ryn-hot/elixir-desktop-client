import QtQuick
import Elixir 1.0
import ".."
import "../Plain.js" as Plain

// What "Your videos playing now" shows: the signed-in person's own videos that are playing, or
// that failed, to help fix playback problems. The server lists only the caller's own videos,
// whoever asks, and says nothing it was not asked: there is no polling here.
//
// `load()` asks for the list in the background. "Check again" is a person's action, so it
// belongs to the row's own Ask:
//     checking.run(function() { store.checkAgain() })
// "Stop" takes two requests, so the store owns its Ask, `stopping`, and the line of the video
// being stopped (`stoppingId`) shows it. Ask the person first, then call
//     store.stop(video.id, askAgain)
//
// The server's answer names no title, no picture size and no start time (see `name` and
// `whenWords` below for what is shown instead, and why).
Item {
    id: root
    visible: false

    // The page sets this while the part is in sight. Times ("12 minutes ago") are worked out
    // again each time it turns true, so they are fresh without a timer that runs for ever.
    property bool active: false

    property bool loaded: false                 // the first answer is in
    property bool failed: false                 // the first answer was a failure
    property string failure: ""                 // the server's own words about that failure
    property double loadTicket: 0
    readonly property bool loading: loadTicket !== 0 && !loaded
    // How long a request for the list is waited for, and a stop; a test shortens them.
    property int loadLimit: 60000
    property int stopLimit: 600000
    // True while any request for the list is out, ours or a row's: "Check again" waits for it.
    // The client's own "loading" is believed only for as long as a list is waited for: a request
    // that never ends must not keep "Check again" off for good.
    readonly property bool checking: loadTicket !== 0 || (apiClient.playbackAdminDiagnosticsLoading === true && !clientGaveUp) || stopAsk.busy
    property bool clientGaveUp: false
    Timer {
        id: clientWatch
        interval: Math.max(1, root.loadLimit)
        repeat: false
        onTriggered: root.clientGaveUp = true
    }
    function watchClient() {
        if (apiClient.playbackAdminDiagnosticsLoading === true) {
            if (!clientWatch.running && !clientGaveUp) {
                clientWatch.restart()
            }
        } else {
            clientWatch.stop()
            clientGaveUp = false
        }
    }
    Component.onCompleted: watchClient()
    Connections {
        target: apiClient
        ignoreUnknownSignals: true          // a stand-in client may not have it
        function onPlaybackAdminDiagnosticsLoadingChanged() { root.watchClient() }
    }

    readonly property string loadingWords: "Checking which videos are playing…"
    readonly property string failedWords: "Could not check which videos are playing."
    readonly property string emptyWords: "Nothing is playing."
    readonly property string checkFailWords: "Could not check again."
    readonly property string stopFailWords: "Could not stop this video."
    readonly property string endedWords: "That video had already ended."
    // No answer to the look a stop takes first: nothing was sent to stop it.
    readonly property string lookGaveUpWords: "Could not stop this video. The server did not answer, so nothing was stopped."
    // No answer to the stop itself: it may have worked.
    readonly property string stopGaveUpWords: "No answer came, so it is not known whether this worked. Check again to see how it stands."
    // A video not heard from for this long is not said to be playing.
    property double idleAfter: 5 * 60000

    // One row per video, playing ones first, each kind newest first. Every row's fields are
    // ready to show; see `rowFor()` for what each one says.
    KeyedListModel {
        id: list
        keyFields: ["id"]
        fields: ["id", "fileId", "name", "playing", "idle", "failed", "stateWords", "howWords", "converted",
            "graphicsWords", "whereWords", "qualityWords", "subtitlesWords", "whenWords",
            "hasProblem", "problemWords", "problemDetail", "canStop", "stopQuestion"]
    }
    readonly property alias videos: list
    property int count: 0
    property int playingCount: 0
    property int idleCount: 0
    property int failedCount: 0
    readonly property bool isEmpty: loaded && count === 0
    property string summaryWords: ""            // "1 playing, 1 idle, 1 failed", or emptyWords

    // Swapped by tests; the time now, in milliseconds.
    property var clock: function() { return Date.now() }

    property var sessions: []                   // what the server last said, as it said it
    property double serverNow: NaN              // the answer's own time, by the server's clock
    property double answeredAt: 0               // when it reached us, by this computer's clock

    // ---- asking ----

    // Asks for the list: the first time, and again whenever the part comes back into sight.
    // One request at a time, and nothing when signed out.
    function load() {
        if (loadTicket !== 0 || apiClient.authToken === "") {
            return
        }
        endedNote = ""
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        apiClient.fetchPlaybackAdminDiagnostics()
        apiClient.endRequestTicket(opened)
    }

    // The row's "Check again". Keep its button off while `checking`, so two do not cross.
    function checkAgain() {
        endedNote = ""
        apiClient.fetchPlaybackAdminDiagnostics()
    }

    // ---- stopping one video ----

    // Ends one video on the server: its conversion stops and its temporary files are deleted.
    // Two requests, both for the one press, and `stopping` is busy from the first to the last:
    // first the list is asked for again, and the stop is sent only if the video is still in it.
    // The server answers a stop of a video it has already cleared away as if the sign-in had
    // run out, and the app then signs the person out; looking first makes that much rarer.
    // (The cure is in the client's handling of that answer, not here.)
    // The stop's answer is a bare "ok", so the client asks for the list again by itself once it
    // is in, under the same ticket: when `stopping` is done the list already shows the truth.
    // `askAgain` is what "Try again" does: ask the person again, never stop without asking.
    // Gives false, and sends nothing, while another stop is under way.
    property string stoppingId: ""              // the video the last stop was for
    property string stopStep: ""                // "looking", "stopping", or "" between stops
    // Said on the row when a video's line has gone after a press on it: the video had gone
    // before the stop was sent, or the stop worked and the server no longer lists it.
    property string endedNote: ""
    property string stoppingWords: ""           // what to say once the stop has worked
    function stoppedWords(session) {
        var row = rowFor(session)
        return row.name + (row.playing ? " was stopped." : " was cleared.")
    }
    readonly property alias stopping: stopAsk
    function stop(id, askAgain) {
        var which = String(id || "")
        if (which === "" || stopAsk.busy || apiClient.authToken === "") {
            return false
        }
        endedNote = ""
        stoppingId = which
        stopAsk.retryVia = typeof askAgain === "function" ? askAgain : null
        stopAsk.canRetry = typeof askAgain === "function"
        stopStep = "looking"
        stopAsk.limit = loadLimit
        stopAsk.gaveUpWords = lookGaveUpWords
        if (!stopAsk.run(function() { apiClient.fetchPlaybackAdminDiagnostics() })) {
            stopStep = ""
            return false
        }
        return true
    }
    function sessionOf(id) {
        for (var i = 0; i < sessions.length; ++i) {
            if (String(sessions[i].id || "") === id) {
                return sessions[i]
            }
        }
        return ({})
    }
    function listed(id) {
        for (var i = 0; i < sessions.length; ++i) {
            if (String(sessions[i].id || "") === id) {
                return true
            }
        }
        return false
    }
    function stepDone(ok, result) {
        var step = stopStep
        stopStep = ""
        if (step === "looking" && ok) {
            if (listed(stoppingId)) {
                var which = stoppingId
                stoppingWords = stoppedWords(sessionOf(which))
                stopStep = "stopping"
                stopAsk.limit = stopLimit
                stopAsk.gaveUpWords = stopGaveUpWords
                stopAsk.run(function() { apiClient.stopPlaybackAdminSession(which) })
            } else {
                stopAsk.clear()
                endedNote = endedWords
            }
        } else if (step === "stopping" && ok) {
            if (stopAsk.stale) {
                // The stop worked but the list after it did not come. The server has ended the
                // video, so it is not left showing as playing; the list is asked for again in
                // the background to catch up.
                var gone = stoppingId
                sessions = sessions.filter(function(one) { return String(one.id || "") !== gone })
                rebuild()
                load()
            }
            // Its line has gone with it, and "Stopped" with the line: the row says it instead.
            if (!listed(stoppingId)) {
                endedNote = stoppingWords
            }
        } else if (step === "stopping" && !ok && result.cancelled !== true && result.gaveUp !== true) {
            load()                              // the list may be out of date after a stop that did not work
        }
        // A stop that got no answer may still have worked: the row says so in its words, and
        // "Check again" shows how it stands. Nothing stays busy.
    }

    // What to say when a stop did not work, in place of the Ask's own words. The server's reply
    // to a stop of a video that is gone is a bare "invalid session", which means nothing to a
    // person. A reason the app can put in its own words is given; anything else is not shown.
    function stopProblem(result) {
        if (result && result.cancelled === true) {
            return ""
        }
        var said = Plain.firstMessage(result)
        if (stopStep !== "looking" && said.toLowerCase().indexOf("invalid session") >= 0) {
            return stopFailWords + " It may have ended already."
        }
        var why = Plain.reason(said)
        if (why !== "" && why.indexOf("The server said") !== 0) {
            return stopFailWords + " " + why
        }
        return stopFailWords + " Check again in a moment."
    }
    // The look a stop takes first is a request for the list, and is let go as soon as one is;
    // the stop itself has the longer wait of a change.
    Ask {
        id: stopAsk
        failWords: root.stopFailWords
        explain: function(result) { return root.stopProblem(result) }
        onFinished: function(ok, result) { root.stepDone(ok, result) }
    }

    // ---- working out the words, once per change ----

    function take() {
        var answer = apiClient.playbackAdminDiagnostics || ({})
        sessions = answer.sessions || []
        serverNow = parseTime(answer.generated_at || answer.generatedAt)
        answeredAt = clock()
        rebuild()
    }

    // Works the rows out again from the last answer, with the time now. Called when an answer
    // arrives and when the part comes back into sight.
    function rebuild() {
        var playing = []
        var idle = []
        var broken = []
        for (var i = 0; i < sessions.length; ++i) {
            var row = rowFor(sessions[i])
            if (row.failed) {
                broken.push(row)
            } else if (row.idle) {
                idle.push(row)
            } else {
                playing.push(row)
            }
        }
        var rows = playing.concat(idle, broken)
        list.setItems(rows)
        count = rows.length
        playingCount = playing.length
        idleCount = idle.length
        failedCount = broken.length
        var parts = []
        if (playing.length > 0) {
            parts.push(playing.length + " playing")
        }
        if (idle.length > 0) {
            parts.push(idle.length + " idle")
        }
        if (broken.length > 0) {
            parts.push(broken.length + " failed")
        }
        summaryWords = parts.length > 0 ? parts.join(", ") : emptyWords
    }

    function field(item, snake, camel) {
        var found = item[snake]
        if (found === undefined || found === null) {
            found = item[camel]
        }
        return found === undefined ? null : found
    }

    function rowFor(session) {
        var id = String(session.id || "")
        var fileId = String(field(session, "media_file_id", "mediaFileId") || "")
        var state = String(session.state || "").toLowerCase()
        var failedNow = state === "error"
        var mode = String(session.mode || "").toLowerCase()
        var converted = mode !== "" && mode !== "direct_play" && mode !== "direct_stream"
        var hardware = session.hardware || ({})
        var taxonomy = String(field(session, "error_taxonomy", "errorTaxonomy") || "")
        var lastError = String(field(session, "last_error", "lastError") || "").trim()
        var name = nameFor(fileId)
        // The server keeps listing a video whose player went away without saying so, until it
        // clears it out hours later. One not heard from for a while is not called playing.
        var updated = field(session, "updated_at", "updatedAt")
        var quiet = sinceMs(updated)
        var idleNow = !failedNow && !isNaN(quiet) && quiet >= idleAfter
        var row = {
            id: id,
            fileId: fileId,
            name: name,
            playing: !failedNow && !idleNow,
            idle: idleNow,
            failed: failedNow,
            stateWords: failedNow ? "Failed" : idleNow ? "Idle" : "Playing",
            howWords: howWords(mode),
            converted: converted,
            graphicsWords: graphicsWords(mode, hardware),
            whereWords: whereWords(String(field(session, "network_type", "networkType") || "")),
            qualityWords: qualityWords(session, converted),
            subtitlesWords: subtitlesWords(field(session, "selected_tracks", "selectedTracks")),
            whenWords: idleNow ? "Open, but idle for " + spanWords(quiet) : whenWords(updated, failedNow),
            hasProblem: failedNow || taxonomy !== "" || lastError !== "",
            problemWords: (failedNow || taxonomy !== "" || lastError !== "") ? problemWords(taxonomy, failedNow) : "",
            // The server's own words about the problem, as it wrote them: technical, so at most
            // a small grey line for the people who may change settings, never the main words.
            problemDetail: lastError,
            canStop: id !== "",
            stopQuestion: failedNow
                ? "Clear " + name + "? It has already failed. This frees the space it used on the server."
                : idleNow
                ? "Clear " + name + "? It has not been heard from for a while. This frees the space it used on the server."
                : "Stop " + name + "? If it is playing on a screen now, it stops there."
        }
        return row
    }

    // The server names no title, only the file. Numbering by place ("Video 1") would rename
    // a video whenever the order changes, so a video is named by the start of its file's number:
    // it stays the same on every check, and two tries at the same file share it.
    function nameFor(fileId) {
        var digits = fileId.replace(/[^0-9a-fA-F]/g, "")
        if (digits === "") {
            return "A video"
        }
        return "Video file " + digits.slice(0, 6).toUpperCase()
    }

    function howWords(mode) {
        if (mode === "direct_play") {
            return "Playing the file as it is"
        }
        if (mode === "direct_stream") {
            return "Playing the file as it is, repacked for streaming"
        }
        if (mode === "audio_transcode") {
            return "Sound being converted to fit this device"
        }
        if (mode === "subtitle_transcode") {
            return "Being converted to show its subtitles"
        }
        if (mode === "adaptive_transcode") {
            return "Being converted, with the quality following the connection"
        }
        if (mode === "video_transcode") {
            return "Being converted to fit this device"
        }
        return "Being played"
    }

    // Only a conversion uses the graphics card or the processor; a file played as it is uses
    // neither, so nothing is said.
    function graphicsWords(mode, hardware) {
        if (mode === "" || mode === "direct_play" || mode === "direct_stream") {
            return ""
        }
        return hardware && hardware.enabled === true ? "Using the server's graphics card" : "Using the server's processor"
    }

    function whereWords(network) {
        var kind = network.toLowerCase()
        if (kind === "lan") {
            return "On your home network"
        }
        if (kind === "wan") {
            return "Over the internet"
        }
        return ""
    }

    // The answer holds the stream's speed and how fast it is converted; it has no picture size.
    function qualityWords(session, converted) {
        var parts = []
        var bits = Number(field(session, "bandwidth_estimate_bps", "bandwidthEstimateBps"))
        if (isFinite(bits) && bits > 0) {
            parts.push("About " + speedWords(bits))
        }
        var pace = Number(field(session, "transcode_speed", "transcodeSpeed"))
        if (converted && isFinite(pace) && pace > 0) {
            var rounded = Math.round(pace * 10) / 10
            parts.push(pace < 1
                ? "Converting slower than it plays (" + rounded + " times), so it may stop to catch up"
                : "Converting " + rounded + " times as fast as it plays")
        }
        return parts.length > 0 ? parts.join(" · ") : "Speed not known yet"
    }
    function speedWords(bits) {
        var mbps = bits / 1000000
        if (mbps >= 1) {
            return (mbps >= 10 ? Math.round(mbps) : Math.round(mbps * 10) / 10) + " Mbps"
        }
        return Math.max(1, Math.round(bits / 1000)) + " kbps"
    }

    function subtitlesWords(tracks) {
        if (!tracks || typeof tracks !== "object") {
            return ""
        }
        var subtitle = tracks.subtitle
        return subtitle === undefined || subtitle === null ? "No subtitles" : "With subtitles"
    }

    // The answer has no start time: only when the video was last heard from (updated_at, moved
    // on by the player's regular check-ins) or, for a failed one, about when it failed. Saying
    // "Started" would not be true, so this says what is known.
    function whenWords(updated, failedNow) {
        var ms = sinceMs(updated)
        if (isNaN(ms)) {
            return ""
        }
        var ago = agoWords(ms)
        return failedNow ? "Failed " + ago : "Last active " + ago
    }
    // How long ago a time of the server's was. Counted by the server's clock up to its answer,
    // then by ours since, so a computer whose clock is wrong still says the right thing.
    function sinceMs(updated) {
        var then = parseTime(updated)
        if (isNaN(then)) {
            return NaN
        }
        var now = isNaN(serverNow) ? clock() : serverNow + Math.max(0, clock() - answeredAt)
        return Math.max(0, now - then)
    }
    function agoWords(ms) {
        return Math.floor(ms / 60000) < 1 ? "just now" : spanWords(ms) + " ago"
    }
    function spanWords(ms) {
        var minutes = Math.floor(ms / 60000)
        if (minutes < 60) {
            return minutes === 1 ? "1 minute" : minutes + " minutes"
        }
        var hours = Math.floor(minutes / 60)
        if (hours < 24) {
            return hours === 1 ? "1 hour" : hours + " hours"
        }
        var days = Math.floor(hours / 24)
        return days === 1 ? "1 day" : days + " days"
    }

    // The server's times come as "2026-11-20T18:00:00.611+00:00", or as the database writes
    // them, "2026-11-20 17:59:40" (no zone: it is UTC) or "... 17:59:40+00".
    function parseTime(text) {
        var raw = String(text === undefined || text === null ? "" : text).trim()
        if (raw === "") {
            return NaN
        }
        raw = raw.replace(" ", "T")
        if (/[+-]\d\d$/.test(raw)) {
            raw += ":00"
        } else if (!/(Z|[+-]\d\d:?\d\d)$/i.test(raw)) {
            raw += "Z"
        }
        return Date.parse(raw)
    }

    function problemWords(taxonomy, failedNow) {
        var words = ({
            unsupported_codec: "This device cannot play this kind of video, and it could not be converted.",
            unsupported_subtitle: "The chosen subtitles could not be shown.",
            hdr_unsupported: "This device cannot show the file's HDR picture.",
            transcode_disabled: "It needed converting, and converting is turned off on the server.",
            capacity_exhausted: "The server was too busy to play it.",
            hardware_unavailable: "The server's graphics card could not be used.",
            source_unreadable: "The server could not read the file.",
            ffmpeg_startup_failed: "The server could not start converting it.",
            hls_artifact_missing: "Parts of the converted video went missing on the server.",
            session_expired: "It stopped after a long time with nothing playing.",
            auth_denied: "It was turned away because the sign-in was not accepted."
        })
        if (taxonomy !== "" && words[taxonomy] !== undefined) {
            return words[taxonomy]
        }
        return failedNow ? "Something went wrong while playing it." : "There was a problem while playing it."
    }

    // Forgets the last person's videos: after a sign-out or a change of profile they must not
    // be shown, and an answer still on its way for them is let go.
    property string owner: ""                   // the profile the list belongs to
    function forgetAll() {
        loadTicket = 0
        clientGaveUp = false
        loaded = false
        failed = false
        failure = ""
        owner = ""
        stopStep = ""                           // a stop under way for them is not carried on
        if (stopAsk.busy) {
            // ...and its answer is not waited for: the next person's buttons are not kept off
            // by it. An answer that still comes is no longer the Ask's.
            stopAsk.ticket = 0
            stopAsk.slow = false
            stopAsk.waiting = false
        }
        stopAsk.clear()
        stoppingId = ""
        endedNote = ""
        stoppingWords = ""
        sessions = []
        serverNow = NaN
        rebuild()
    }
    function settle() {
        root.loaded = true
        root.failed = false
        root.failure = ""
        root.owner = String(apiClient.activeProfileId || "")
    }

    onActiveChanged: if (active && loaded) rebuild()

    // A request for the list that never answers is let go: the next look can be sent, and
    // "Check again" comes back. A first look says the server did not answer; a list already
    // shown stays as it is. An answer that still comes is no longer this request's (see
    // onRequestFinished), and its list is taken like any other the client brings. Letting go
    // sets `failed`, never `loaded`, so the part's askAgain() does not ask again by itself.
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (!root.loaded) {
                root.failed = true
                root.failure = loadWatch.said
            }
        }
    }

    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (apiClient.authToken === "") {
                root.forgetAll()
            }
        }
        function onSessionStateChanged() {
            if (root.loaded && String(apiClient.activeProfileId || "") !== root.owner) {
                root.forgetAll()
            }
        }
        // A good answer from the server, under any ticket: ours, a row's "Check again", or the
        // fresh list a stop asks for. What apiClient held before this store was made may be an
        // earlier person's, so nothing is taken until one of these arrives.
        function onPlaybackAdminDiagnosticsChanged() {
            root.take()
            root.settle()
        }
    function onRequestFinished(ticket, ok, result) {
            if (root.loadTicket === 0 || ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (ok) {
                root.take()
                root.settle()
            } else if (!root.loaded && result.cancelled !== true) {
                root.failed = true
                var failures = result.failures || []
                root.failure = failures.length > 0 ? String(failures[0].message || "") : ""
            }
        }
    }
}
