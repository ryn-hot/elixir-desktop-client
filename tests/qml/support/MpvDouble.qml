import QtQuick

// A stand-in for the player's surface (MpvItem) in the tests of the rebuilt player.
//
// What it imitates of the real surface:
//   - getProperty(name) answers what mpv holds now, read on the spot (MpvAbstractItem's get).
//     Here what mpv holds is what the test set with set() or play(), on top of mpv's own
//     defaults for the options the player reads (pause false, aid, sid and vid "auto",
//     sub-visibility true, volume 100, mute false, keep-open "no", keep-open-pause "yes"), which
//     mpv answers with no file at all, and track-list, an empty list with no file. What mpv
//     cannot say without a file (time-pos, playback-time, percent-pos, eof-reached,
//     video-params…) answers MpvQt's error value (mpvcontroller.h: a QVariant holding an
//     ErrorReturn), as does a name mpv does not know: in QML an object, not undefined, not
//     null, not a number, not true. A test that wants undefined says so with
//     set(name, undefined); drop(name) takes a property away.
//   - A list or a map comes out as the C++ hands one to QML (as measured in the real app on
//     Qt 6.9): track-list fails Array.isArray, each item read is a fresh
//     object, a write into one is lost, and each getProperty gives a new one.
//   - setPropertyAsync and commandAsync only send (MpvAbstractItem): mpv answers nothing and
//     tells of nothing. On-demand playback gets NO events: the file signals of MpvItem.cpp:12-27
//     are sent only for the live profile, so this stand-in has none.
//   - A set of pause, sid, aid, vid, sub-visibility, volume or mute is held by mpv at once, as
//     those are; a set of time-pos (a seek) and a "start" are only noted: where the picture
//     goes is the test's to play with play() and advance(), so a test can play mpv honouring a
//     seek or not.
//   - A set of time-pos while mpv holds no file is refused, as real mpv refuses it (the property
//     is unavailable): before any loadfile, after a stop, and while a file opens (from loadfile
//     until the test gives it a time with play()). It is noted with `refused: true`; sets() and
//     lastSet() leave it out, and refusedSets() lists it, so a test cannot honour such a seek.
//   - "loadfile" and "stop" leave mpv with no time, an empty track list and no eof-reached (the
//     error value until the file is open): a file being opened has no time-pos yet (then often
//     0, before the place it was told to start). The options keep their values.
//     Real mpv carries both out later, on its own thread, and until then still answers the old
//     picture's time. With holdCommands set, they are noted as sent but wait for carryOut().
//   - At the end of a file with keep-open, mpv pauses there unless keep-open-pause is "no"
//     (reachEnd() reads what the page set).
//   - delivery and hlsDelivery (MpvItem.cpp:31-43): hlsDelivery is true when the trimmed
//     delivery starts with "hls_".
//   - selectVideoTrack(id) does nothing for an id of 0 or less, else sends ["set", "vid", id]
//     (MpvItem.cpp:133-143); captureVideoFrame(path) does nothing for an empty path, else sends
//     ["screenshot-to-file", path, "video"] (118-131); setAuthorizationHeader(token) is noted.
// What it does NOT imitate:
//   - No picture, no clock of its own, no end of a file: the test moves time-pos and sets
//     eof-reached by hand (reachEnd() adds the pause mpv makes there).
//   - Real async sets and commands are carried out a moment later, in order; here a held
//     property changes at once (only stop and loadfile can be held back), and nothing but a seek
//     without a file is ever refused.
//   - deliveryChanged fires on any change here, not only on a change of the trimmed text.
//   - setAuthorizationHeader's checks of the token's length and letters are not made.
//
// Every set and command is noted in `log`, in order:
//     { kind: "set", name: "pause", value: true }
//     { kind: "command", args: ["loadfile", "http://…", "replace"] }
//     { kind: "header", token: "…" }
// Read it with sets("time-pos"), lastSet("start"), commands("loadfile"), or the log itself.
// A command held back is in the log as sent and in `pending` until carryOut().
Item {
    id: root
    property string delivery: ""
    readonly property bool hlsDelivery: String(delivery).trim().indexOf("hls_") === 0

    property var log: []
    // What mpv holds now: name -> value. With no file: the options' defaults and no tracks.
    property var held: ({ "pause": false, "aid": "auto", "sid": "auto", "vid": "auto", "sub-visibility": true,
                          "volume": 100, "mute": false, "keep-open": "no", "keep-open-pause": "yes",
                          "track-list": [] })
    property string loaded: ""              // the address of the last loadfile, "" after stop
    property bool holdCommands: false       // stop and loadfile wait for carryOut()
    property var pending: []                // the commands sent and not yet carried out
    // MpvQt's error value for a property mpv cannot say now: an object that is no value.
    readonly property var errorValue: Object.freeze(Object.defineProperty({}, "toString", {
        value: function() { return "QVariant(mpv::ErrorReturn, )" } }))

    // ---- the surface's own calls ----
    function getProperty(name) {
        if (!Object.prototype.hasOwnProperty.call(held, name)) {
            return errorValue
        }
        return foreign(held[name])
    }
    function setPropertyAsync(name, value) {
        if (name === "time-pos" && !fileOpen()) {
            note({ kind: "set", name: name, value: copy(value), refused: true })
            return
        }
        note({ kind: "set", name: name, value: copy(value) })
        if (name !== "time-pos" && name !== "start") {
            hold(name, value)
        }
    }
    function commandAsync(args) {
        var words = copy(args) || []
        note({ kind: "command", args: words })
        var first = words.length > 0 ? String(words[0]) : ""
        if (first === "loadfile" || first === "stop") {
            if (holdCommands) {
                pending = pending.concat([words])
            } else {
                carry(words)
            }
        } else if (first === "set" && words.length >= 3) {
            hold(String(words[1]), words[2])
        }
    }
    function setPropertyBlocking(name, value) { setPropertyAsync(name, value) }
    function setAuthorizationHeader(token) { note({ kind: "header", token: String(token) }) }
    function selectVideoTrack(trackId) {
        if (trackId <= 0) {
            return
        }
        commandAsync(["set", "vid", String(trackId)])
    }
    function captureVideoFrame(path) {
        var trimmed = String(path || "").trim()
        if (trimmed === "") {
            return
        }
        commandAsync(["screenshot-to-file", trimmed, "video"])
    }

    // ---- what a test does: play mpv ----
    // A value of undefined is held as undefined: the test asks for it.
    function set(name, value) { hold(name, value) }
    // mpv no longer holds the property: it answers its error value.
    function drop(name) { forget(name) }
    // mpv carries out the stop and loadfile commands that wait, in order.
    function carryOut() {
        var waiting = pending
        pending = []
        for (var i = 0; i < waiting.length; ++i) {
            carry(waiting[i])
        }
    }
    function play(seconds) { hold("time-pos", seconds) }
    function advance(seconds) {
        var now = Number(held["time-pos"])
        hold("time-pos", (isFinite(now) ? now : 0) + seconds)
    }
    // mpv reaching the end of a file with keep-open: it pauses there and says so.
    function reachEnd() {
        if (held["keep-open-pause"] !== "no") {
            hold("pause", true)
        }
        hold("eof-reached", true)
    }

    // ---- what a test reads ----
    // The sets mpv took; a refused one is only in refusedSets().
    function sets(name) {
        var out = []
        for (var i = 0; i < log.length; ++i) {
            if (log[i].kind === "set" && log[i].name === name && log[i].refused !== true) {
                out.push(log[i].value)
            }
        }
        return out
    }
    function refusedSets(name) {
        var out = []
        for (var i = 0; i < log.length; ++i) {
            if (log[i].kind === "set" && log[i].name === name && log[i].refused === true) {
                out.push(log[i].value)
            }
        }
        return out
    }
    function lastSet(name) {
        var all = sets(name)
        return all.length > 0 ? all[all.length - 1] : undefined
    }
    function commands(first) {
        var out = []
        for (var i = 0; i < log.length; ++i) {
            if (log[i].kind === "command" && (first === undefined || log[i].args[0] === first)) {
                out.push(log[i].args)
            }
        }
        return out
    }
    function headers() {
        var out = []
        for (var i = 0; i < log.length; ++i) {
            if (log[i].kind === "header") {
                out.push(log[i].token)
            }
        }
        return out
    }
    // The index in the log of the newest entry that matches, or -1: for checks of order.
    function lastIndexOf(kind, name) {
        for (var i = log.length - 1; i >= 0; --i) {
            if (log[i].kind !== kind) {
                continue
            }
            if (kind === "set" && log[i].name === name) return i
            if (kind === "command" && log[i].args[0] === name) return i
            if (kind === "header") return i
        }
        return -1
    }
    function clearLog() { log = [] }

    // ---- inside ----
    // A file is open once it was loaded and has a time; mpv has none while it opens one.
    function fileOpen() {
        var now = held["time-pos"]
        return loaded !== "" && typeof now === "number" && isFinite(now)
    }
    function carry(words) {
        forget("time-pos")
        forget("playback-time")
        forget("percent-pos")
        forget("video-params")
        forget("eof-reached")
        hold("track-list", [])
        loaded = words[0] === "loadfile" ? String(words[1]) : ""
    }
    function note(entry) { log = log.concat([entry]) }
    function hold(name, value) {
        var next = Object.assign({}, held)
        next[name] = copy(value)
        held = next
    }
    function forget(name) {
        var next = Object.assign({}, held)
        delete next[name]
        held = next
    }
    function copy(value) {
        return value === undefined ? undefined : JSON.parse(JSON.stringify(value))
    }
    // A value as the C++ hands one to QML: a list that is not a JavaScript array (it fails
    // Array.isArray, as the real one does), items that are fresh at every read, and nothing
    // that takes a write. Written as tests/qml/support/FindClient.qml's foreign() and view().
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
