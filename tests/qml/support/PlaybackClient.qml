import QtQuick

// A stand-in for apiClient in the tests of the rebuilt player: the playback calls only.
//
// Every call is only NOTED, in order, in `calls` ({ id, name, args, body, subtitles, answered });
// nothing is answered until the test says so, so that late, crossed and missing answers can be
// played out:
//     client.answerPlay({ session_id: "s2", stream_url: "/stream/…", … })   the oldest play out
//     client.failPlay({ code: "…", message: "…" }, client.last("startPlayback").id)
//     client.answerSeek()            client.failSeek("Seek failed.")
//     client.answerPoll({ state: "ended", error: null })
//     client.sessionGone("s1")       the server no longer holds the playback (401 "invalid session")
// Each answers the oldest call of its kind still out, or the call whose id is given.
// With `refuseSeeksAtOnce` set, a seek is refused inside seekPlayback itself.
//
// What it imitates of the real client (src/backend/ApiClient.cpp):
//   - startPlayback and startEpisodePlayback (1620-1642) keep the body for the retries; the
//     three retries (1644-1701) build from the kept body and write it back, each with the
//     current capabilities in client_capabilities (the lower quality's limit goes inside them,
//     so a later plain retry drops it):
//     start_position_seconds goes in only above 0 and stays for later retries, and a retry with
//     no kept body fails at once, inside the call, with "No playback request is available to
//     retry." (playbackFailed, then requestFailed). Each play request carries the subtitle
//     choice as it is in sessionManager at that moment (applyCurrentPlaybackContext 1799-1813,
//     fed by main.cpp:355-360): `subtitles` of the noted call.
//   - pollSession, heartbeatSession, endSession send nothing for an empty session id (1715,
//     1729, 1775); reportPlaybackProgress sends nothing for an empty id or a place that is not
//     finite or below 0 (1746).
//   - A play answer is a signal argument (playbackStarted), a fresh map that fails nothing a
//     page may ask of it but is not plain JavaScript (lists fail Array.isArray). The frame
//     acts on it inside Qt.callLater (glasshouse/Frame.qml:669-675): with `actsAsFrame` this
//     stand-in calls controller.beginPlayback(info) one turn after the signal, as the frame does.
//   - playbackFailed reaches PlayerController before any QML handler: the C++ connects it
//     directly, before QML loads (PlayerController.cpp:447-451, main.cpp:405). Here the failure
//     is given to `controller` first, then the signal goes. The same holds for seekCompleted,
//     seekFailed and playbackSessionGone, which the
//     controller hears first through its own connections.
//   - seekCompleted(sessionId, seconds) carries the target that was asked for (1706-1708);
//     seekFailed carries (sessionId, error, seconds).
//   - A poll's answer goes out through sessionPolled; its error is null unless the test gives
//     one, as the server's is (so it empties sessionError).
//   - playbackSessionGone(sessionId): the server answered 401 "invalid session" to a heartbeat,
//     a progress report or a seek of a playback it no longer holds, and a renewed sign-in was
//     refused again. For a seek, seekFailed comes as well.
//     No authExpired, no sign-out.
// What it does NOT imitate:
//   - No request goes anywhere and nothing has a ticket. The requests' bodies are kept only
//     for the play calls.
//   - requestFailedDetailed, authExpired, sign-out and the change of server, which drops every
//     answer still out (m_requestGeneration): a test plays that by not answering.
//   - The real failure of a play request also goes to requestFailedDetailed; here only
//     playbackFailed and requestFailed.
QtObject {
    id: root
    property string authToken: "test-token-0123456789abcdef"
    property string baseUrl: "http://192.168.1.20:44301"
    property var controller: null           // the PlayerDouble, heard first as the C++ is
    property var session: null              // the PlaybackSession, read at each play request
    property bool actsAsFrame: true
    // When not empty, every seek is refused inside the call with these words, before anything is
    // sent, as the real client does during a sign-out or with no server address
    // (submitRequest, ApiClient.cpp 6307-6326: seekFailed, then requestFailed).
    property string refuseSeeksAtOnce: ""

    signal playbackStarted(var info)
    signal playbackFailed(var error)
    signal sessionPolled(var info)
    signal seekCompleted(string sessionId, double seconds)
    signal seekFailed(string sessionId, string error, double seconds)
    signal bitmapSeekPreparationRequired(string sessionId, double seconds)
    signal playbackSessionGone(string sessionId)
    signal requestFailed(string endpoint, string error)
    signal playbackExtrasReceived(string sessionId, string operation, var data)
    signal playbackExtrasFailed(string sessionId, string operation, string message)

    property var calls: []
    property int lastId: 0
    property var lastPlaybackBody: ({})

    // ---- the calls ----
    function startPlayback(mediaItemId, preferredFileId) {
        var body = { media_item_id: mediaItemId }
        body.preferred_file_id = String(preferredFileId || "").trim() !== "" ? preferredFileId : null
        play("startPlayback", [mediaItemId, preferredFileId], body)
    }
    function startEpisodePlayback(mediaItemId, episodeId) {
        var body = { media_item_id: mediaItemId }
        body.preferred_episode_id = String(episodeId || "").trim() !== "" ? episodeId : null
        play("startEpisodePlayback", [mediaItemId, episodeId], body)
    }
    function retryLastPlayback() {
        if (Object.keys(lastPlaybackBody).length === 0) {
            note("retryLastPlayback", [], null, true)
            failLocally("No playback request is available to retry.")
            return
        }
        play("retryLastPlayback", [], withCurrentCapabilities(copy(lastPlaybackBody)))
    }
    function retryLastPlaybackFrom(seconds) {
        if (Object.keys(lastPlaybackBody).length === 0) {
            retryLastPlayback()
            return
        }
        var body = copy(lastPlaybackBody)
        if (isFinite(seconds) && seconds > 0) {
            body.start_position_seconds = seconds
        }
        play("retryLastPlaybackFrom", [seconds], withCurrentCapabilities(body))
    }
    function retryLastPlaybackWithLowerQuality(seconds, maxBitrateBps) {
        if (Object.keys(lastPlaybackBody).length === 0) {
            retryLastPlayback()
            return
        }
        var body = copy(lastPlaybackBody)
        if (isFinite(seconds) && seconds > 0) {
            body.start_position_seconds = seconds
        }
        // As ApiClient (1683-1701): the limit goes inside client_capabilities, on top of the
        // current capabilities.
        withCurrentCapabilities(body)
        var caps = body.client_capabilities || ({})
        if (maxBitrateBps > 0) {
            caps.max_bitrate_bps = maxBitrateBps
        }
        caps.quality_mode = "fixed"
        body.client_capabilities = caps
        play("retryLastPlaybackWithLowerQuality", [seconds, maxBitrateBps], body)
    }
    // applyCurrentPlaybackContext (ApiClient.cpp 1799-1806) for the retries: the current
    // capabilities replace the kept ones, so a plain retry after a lower-quality one drops the
    // limit, as the real client does. Here the capabilities are only the session's subtitle choice.
    function withCurrentCapabilities(body) {
        if (session) {
            body.client_capabilities = session.subtitleChoice()
        }
        return body
    }
    function seekPlayback(sessionId, seconds, prepareBitmap) {
        const args = prepareBitmap ? [sessionId, seconds, true] : [sessionId, seconds]
        var call = note("seekPlayback", args, null, false)
        if (refuseSeeksAtOnce !== "") {
            failSeek(refuseSeeksAtOnce, call.id)
        }
    }
    function preparePlaybackBitmapSeek(sessionId, seconds) {
        note("preparePlaybackBitmapSeek", [sessionId, seconds], null, false)
    }
    function pollSession(sessionId) {
        if (String(sessionId || "").trim() === "") return
        note("pollSession", [sessionId], null, false)
    }
    function heartbeatSession(sessionId) {
        if (String(sessionId || "").trim() === "") return
        note("heartbeatSession", [sessionId], null, true)
    }
    function reportPlaybackProgress(sessionId, positionSeconds, durationSeconds, paused, eventType, metadata) {
        if (String(sessionId || "").trim() === "" || !isFinite(positionSeconds) || positionSeconds < 0) return
        note("reportPlaybackProgress", [sessionId, positionSeconds, durationSeconds, paused,
                                        eventType === undefined ? "" : eventType, copy(metadata || ({}))], null, true)
    }
    function endSession(sessionId, positionSeconds, durationSeconds, eventType) {
        if (String(sessionId || "").trim() === "") return
        note("endSession", [sessionId, positionSeconds, durationSeconds, eventType === undefined ? "" : eventType], null, true)
    }

    // ---- the server's answers, played by the test ----
    // A play answer: the signal now, the frame's beginPlayback one turn later.
    function answerPlay(info, which) {
        var call = pick(playNames, which)
        if (call !== null) call.answered = true
        var argument = foreign(info || ({}))
        playbackStarted(argument)
        if (actsAsFrame && controller) {
            Qt.callLater(function() { root.controller.beginPlayback(argument) })
        }
        return call
    }
    function failPlay(error, which) {
        var call = pick(playNames, which)
        if (call !== null) call.answered = true
        var given = Object.assign({ endpoint: "/api/v1/play" }, error || ({}))
        if (controller) controller.applyPlaybackFailure(foreign(given))
        playbackFailed(foreign(given))
        requestFailed("/api/v1/play", String(given.message || given.rawText || ""))
        return call
    }
    function answerSeek(which) {
        var call = pick(["seekPlayback"], which)
        if (call === null) return null
        call.answered = true
        if (controller) controller.handleSeekCompleted(call.args[0], call.args[1])
        seekCompleted(call.args[0], call.args[1])
        return call
    }
    function failSeek(error, which, quietly) {
        var call = pick(["seekPlayback"], which)
        if (call === null) return null
        call.answered = true
        var words = error === undefined ? "Seek failed." : String(error)
        if (controller) controller.handleSeekFailed(call.args[0], words, call.args[1])
        seekFailed(call.args[0], words, call.args[1])
        if (quietly !== true) {
            requestFailed("/api/v1/sessions/" + call.args[0] + "/seek", words)
        }
        return call
    }
    function answerPoll(info, which) {
        var call = pick(["pollSession"], which)
        if (call !== null) call.answered = true
        var given = Object.assign({ state: "active", error: null }, info || ({}))
        if (given.id === undefined && call !== null) {
            given.id = call.args[0]
        }
        sessionPolled(foreign(given))
        return call
    }
    // The server no longer holds the playback: its 401 "invalid session" to a heartbeat, a
    // progress report or a seek, refused again after a renewed sign-in
    // (sendPlaybackSessionRequest, ApiClient.cpp 6847-6872): playbackSessionGone first, then, for
    // a seek of that playback still out, its seekFailed with the client's own words (and no
    // requestFailed).
    function sessionGone(sessionId) {
        if (controller) controller.handlePlaybackSessionGone(sessionId)
        playbackSessionGone(sessionId)
        for (var i = 0; i < calls.length; ++i) {
            if (calls[i].name === "seekPlayback" && !calls[i].answered && calls[i].args[0] === sessionId) {
                failSeek("The server ended this playback.", calls[i].id, true)
            }
        }
    }

    // ---- what a test reads ----
    readonly property var playNames: ["startPlayback", "startEpisodePlayback", "retryLastPlayback",
                                      "retryLastPlaybackFrom", "retryLastPlaybackWithLowerQuality"]
    function named(name) { return calls.filter(function(call) { return call.name === name }) }
    function sent(name) { return named(name).length }
    function last(name) {
        var all = named(name)
        return all.length > 0 ? all[all.length - 1] : null
    }
    function plays() { return calls.filter(function(call) { return root.playNames.indexOf(call.name) >= 0 }) }
    function out(names) { return calls.filter(function(call) { return names.indexOf(call.name) >= 0 && !call.answered }) }
    // Every call to the server about one playback, in order (the names of the calls).
    function sentFor(sessionId) {
        return calls.filter(function(call) { return call.args.length > 0 && call.args[0] === sessionId })
                    .map(function(call) { return call.name })
    }
    function clearCalls() { calls = [] }

    // ---- inside ----
    function play(name, args, body) {
        lastPlaybackBody = copy(body)
        note(name, args, body, false)
    }
    function note(name, args, body, answered) {
        lastId += 1
        var call = { id: lastId, name: name, args: copy(args), body: body === null ? null : copy(body),
                     subtitles: session ? session.subtitleChoice() : null, answered: answered === true }
        calls = calls.concat([call])
        return call
    }
    function failLocally(message) {
        var error = { endpoint: "/api/v1/play", message: message }
        if (controller) controller.applyPlaybackFailure(foreign(error))
        playbackFailed(foreign(error))
        requestFailed("/api/v1/play", message)
    }
    function pick(names, which) {
        for (var i = 0; i < calls.length; ++i) {
            var call = calls[i]
            if (names.indexOf(call.name) < 0) continue
            if (which !== undefined && which !== null ? call.id === which : !call.answered) {
                return call
            }
        }
        return null
    }
    function copy(value) {
        return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
    }
    // As MpvDouble's: a value as the C++ hands one to QML.
    function foreign(value) {
        if (value === null || value === undefined || typeof value !== "object") {
            return value
        }
        var kept = copy(value)
        return view(function() { return kept }, [])
    }
    function view(source, path) {
        var now = reach(source, path)
        var out
        if (now instanceof Array) {
            out = Object.create(Array.prototype)
            for (var i = 0; i < now.length; ++i) {
                lend(out, source, path, String(i))
            }
            Object.defineProperty(out, "length", { enumerable: false, get: function() {
                var list = root.reach(source, path)
                return list instanceof Array ? list.length : undefined
            } })
            Object.defineProperty(out, "toJSON", { enumerable: false, value: function() { return root.copy(root.reach(source, path)) } })
            Object.defineProperty(out, Symbol.isConcatSpreadable, { value: true })
        } else {
            out = ({})
            for (var key in now) {
                lend(out, source, path, key)
            }
        }
        return Object.preventExtensions(out)
    }
    function lend(to, source, path, name) {
        var where = path.concat([name])
        Object.defineProperty(to, name, { enumerable: true, configurable: false, get: function() {
            var value = root.reach(source, where)
            return value !== null && typeof value === "object" ? root.view(source, where) : value
        } })
    }
    function reach(source, path) {
        var value = source()
        for (var i = 0; i < path.length; ++i) {
            if (value === null || typeof value !== "object" || !Object.prototype.hasOwnProperty.call(value, path[i])) {
                return undefined
            }
            value = value[path[i]]
        }
        return value
    }
}
