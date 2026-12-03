import QtQuick
import "../player" as Player

// The Live player's words. Not visual and keeps nothing: every function gives words from what it
// is handed. It reads no context name of its own; the one film player's words it holds are used
// for a track's name alone, so an audio or subtitle row reads as it does in the film player.
//
// A failure's sentence is never made here: it comes from LiveText.reasonOf(failure, "play"), the
// one place that turns a code into the app's words, so the list, a programme's page and the
// player cannot say two things of the same failure. The server's own sentence and the codes are
// shown only in "Technical details", in grey.
//
//   busyWords(view)                     the words beside the spinning disc
//   panelOf(view, failure, extras)      a state's { tone, heading, sentence, buttons }
//   behindWords, countdownWords         "42 s behind", "Trying again in 4 s"
//   edgeWords(status)                   the bar's word at the live edge: "Live", or "Replay"
//   pictureWords, trackWords            the rows of "Audio, subtitles and picture"
//   deliveryWords, vpnWords             how the picture reaches the person, in plain words
//   fallbackOf, serverWords             the controller's own sentences, told from the server's
//   technicalRows, technicalText        "Technical details" and its "Copy"
//   stoppedLine(reason)                 the stopped panel's line, by why it stopped
//   accountWords, accountButton         an add-on that needs its account
//   titleWords, endLine                 the top's title and its line of time
QtObject {
    id: root
    objectName: "livePlayerText"

    // The pages' words, for reasonOf and the line of time. The page hands in its own.
    property LiveText liveText: LiveText {}

    // The film player's words, for trackWords alone.
    readonly property var films: Player.PlayerText {}

    // ---- words used on their own ----

    readonly property string backWords: "Back"
    readonly property string liveWords: "Live"
    readonly property string replayWords: "Replay"
    readonly property string goLiveWords: "Back to live"
    readonly property string rewindWords: "Rewind"
    readonly property string menuWords: "Audio, subtitles and picture"
    readonly property string infoWords: "Technical details"
    readonly property string audioHeading: "Audio"
    readonly property string subtitlesHeading: "Subtitles"
    readonly property string pictureHeading: "Picture"
    readonly property string offWords: "Off"
    readonly property string pictureRefused: "Couldn't change the picture."
    readonly property string cannotPlayWords: "This can't play right now"
    readonly property string endedWords: "This programme has ended"
    readonly property string streamStoppedWords: "This stream stopped"
    // The stopped panel's line where trying ran out, and after the person's own "Stop trying" or
    // an end the app cannot explain, when the stream may well still be there.
    readonly property string streamStoppedLine: "It isn't available any more. Open the programme again to see what can play."
    readonly property string openAgainLine: "Open the programme again to see what can play."
    readonly property string signInChangedWords: "Live TV stopped because your sign-in changed."
    readonly property string openProgrammeWords: "Open the programme"
    readonly property string tryNowWords: "Try now"
    readonly property string stopTryingWords: "Stop trying"
    readonly property string connectingWords: "Connecting again…"

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }

    function pauseWords(paused) {
        return paused === true ? "Play" : "Pause"
    }
    function fullScreenWords(full) {
        return full === true ? "Leave full screen" : "Full screen"
    }
    function titleWords(title) {
        return liveText.untitled(title)
    }
    // The top's line: the programme's listed end ("Until 7:20 PM"), never the later end the
    // player gives the controller; "" when it has none.
    function endLine(listedEndMs, nowMs) {
        return typeof listedEndMs === "number" && listedEndMs >= 0 ? liveText.cardTime("live", -1, listedEndMs, nowMs) : ""
    }

    // How far behind the live edge: "Live" within 5 seconds, then "42 s behind", "3 min behind".
    function behindWords(seconds) {
        var s = Number(seconds)
        if (!isFinite(s) || s <= 5) {
            return liveWords
        }
        var whole = Math.round(s)
        return whole < 60 ? whole + " s behind" : Math.round(s / 60) + " min behind"
    }
    // The bar's word at the live edge, from the state the programme was listed with: "Replay"
    // for a programme listed as ended (its add-on plays it again), "Live" for any other state,
    // one the app does not know, or none.
    function edgeWords(status) {
        return status === "ended" ? replayWords : liveWords
    }
    function countdownWords(seconds) {
        var n = Number(seconds)
        return isFinite(n) && n > 0 ? "Trying again in " + Math.ceil(n) + " s" : "Trying again now…"
    }

    // The words beside the disc; "" for the disc alone.
    function busyWords(view) {
        return view === "starting" ? "Starting…"
            : view === "pickingUp" ? "Picking up the stream again…"
            : view === "anotherPicture" ? "Trying another picture…"
            : view === "changingPicture" ? "Changing the picture…"
            : ""
    }

    // ---- the menu ----

    // A picture's row: "Main feed · 1080p", the name alone, or "Picture 2" (its place + 1).
    function pictureWords(label, quality, index) {
        var name = liveText.pictureLabel(label, Number(index) + 1)
        var q = words(quality).trim()
        return q !== "" ? name + " · " + q : name
    }
    // A track's row, as the film player's menu words it. `row` is the store's track
    // { id, label, language, title }; `rows`, when given, is its whole list, so that two tracks
    // that read alike get their numbers. The language is said by the film player's name for it;
    // "und" and a code it cannot name are left out, and so is the row's label, which holds the raw
    // code: such a row reads its title, or "Track 2".
    function trackWords(row, rows) {
        var given = filmRow(row)
        if (rows === undefined || rows === null) {
            return films.trackWords(given, undefined)
        }
        var list = []
        for (var i = 0; i < rows.length; ++i) {
            list.push(filmRow(rows[i]))
        }
        return films.trackWords(given, undefined, list)
    }
    function filmRow(row) {
        var r = row || {}
        return { trackId: words(r.id), lang: namedLanguage(r.language), title: words(r.title), label: "" }
    }
    // The language code when the film player can name it; "" for "und" and for a code it cannot
    // (its languageName gives such a code back in capitals).
    function namedLanguage(code) {
        var said = words(code).trim()
        if (said === "" || said.toLowerCase() === "und") {
            return ""
        }
        return films.languageName(said) === said.toUpperCase() ? "" : said
    }

    // ---- "Technical details" ----

    function deliveryWords(mode) {
        var m = words(mode)
        return m === "server_relay" ? "Through the server"
            : m === "server_remux" ? "Through the server, repackaged"
            : m === "client_direct" ? "Not through the server"
            : ""
    }
    function vpnWords(mode) {
        var m = words(mode)
        return m === "server_default" ? "Not through the VPN"
            : m === "protected" ? "Through the VPN"
            : m === "direct_fallback" ? "Not through the VPN: it was down"
            : ""
    }
    // The sentence the controller writes itself when the server gave none, word for word.
    function fallbackOf(code) {
        var c = words(code)
        if (c === "LIVE_STREAM_UNAVAILABLE" || c === "LIVE_STREAM_EXPIRED") {
            return "This stream is no longer available. Reload the event to see current options."
        }
        if (c === "LIVE_PROTOCOL_UNSUPPORTED") {
            return "This stream is not compatible with this client."
        }
        if (c === "LIVE_FAILOVER_EXHAUSTED") {
            return "Playback could not recover using the available sources."
        }
        if (c === "LIVE_SESSION_EXPIRED" || c === "LIVE_SESSION_NOT_FOUND") {
            return "This Live session has ended. Reload the event to try again."
        }
        return "Playback could not be completed."
    }
    // The failure's message when the server wrote it; "" when it is the controller's own
    // fallback or the failure is the app's own.
    function serverWords(code, message) {
        var c = words(code)
        var m = words(message).trim()
        if (m === "" || c === "" || c.indexOf("LIVE_CLIENT_") === 0 || m === fallbackOf(c)) {
            return ""
        }
        return m
    }
    // The rows, { label, value, code }, in order; a row with neither value nor code is left out.
    // `held` is the store's copy of the last playback, `failure` its copy of the failure, `view`
    // what is shown: after the picture went, the words speak of it in the past.
    function technicalRows(held, failure, view) {
        var h = held || {}
        var f = failure || {}
        var panel = view === "failed" || view === "account" || view === "stopped"
        var rows = []
        function add(label, value, code) {
            if (value !== "" || code !== "") {
                rows.push({ label: label, value: value, code: code })
            }
        }
        var picture = [words(h.sourceLabel).trim(), words(h.sourceQuality).trim()].filter(function(part) { return part !== "" })
        add(pictureHeading, picture.join(", "), "")
        if (panel) {
            add("What happened", "", words(f.code))
            add("The server's words", "", words(f.serverWords))
        }
        var delivery = words(h.deliveryMode)
        add(panel ? "How it reached you" : "How it reaches you", deliveryWords(delivery), delivery)
        if (delivery !== "client_direct") {
            add("VPN", vpnWords(h.egressMode), words(h.egressMode))
        }
        add("Playback number", "", words(h.sessionId))
        return rows
    }
    // Every row as one text, for "Copy".
    function technicalText(rows) {
        var lines = []
        for (var i = 0; i < (rows ? rows.length : 0); ++i) {
            var parts = [words(rows[i].value), words(rows[i].code)].filter(function(part) { return part !== "" })
            lines.push(words(rows[i].label) + ": " + parts.join(" "))
        }
        return lines.join("\n")
    }

    // ---- an add-on that needs its account ----

    function accountWords(name, isOwner) {
        var said = liveText.needsAccountWords(name)
        return isOwner === true ? said : said + " " + liveText.askOwnerWords
    }
    function accountButton(name, accountState) {
        return liveText.connectWords(name, words(accountState) !== "needs_account")
    }

    // ---- the states ----

    // The stopped panel's line. `reason` is "ranOut" (trying ran out), "byYou" (the person's own
    // "Stop trying") or "unexplained" (an end the app cannot explain); any other, or none, reads
    // as "ranOut".
    function stoppedLine(reason) {
        return reason === "byYou" || reason === "unexplained" ? openAgainLine : streamStoppedLine
    }

    // What a state shows: { tone, heading, sentence, buttons: [{ id, text, primary, enabled }] }.
    // tone is "red" (a failure), "orange" (the owner can connect the account) or "" (calm, no
    // sign). Button ids: retry, openProgramme, account, back, tryNow, stopTrying. The first button
    // is the primary one. `failure` is { code, message, retryable } for "failed"; `extras` is
    // { endPassed, isOwner, canConnect, name, accountState, seconds, tryNowLive, stopReason },
    // `stopReason` as stoppedLine takes it.
    function panelOf(view, failure, extras) {
        var x = extras || {}
        function button(id, text, enabled) {
            return { id: id, text: text, primary: false, enabled: enabled !== false }
        }
        function out(tone, heading, sentence, buttons) {
            if (buttons.length > 0) {
                buttons[0].primary = true
            }
            return { tone: tone, heading: heading, sentence: sentence, buttons: buttons }
        }
        if (view === "connecting") {
            return out("", connectingWords, countdownWords(x.seconds),
                       [button("tryNow", tryNowWords, x.tryNowLive === true), button("stopTrying", stopTryingWords)])
        }
        if (view === "ended") {
            return out("", endedWords, "", [button("back", backWords)])
        }
        if (view === "stopped") {
            return out("", x.endPassed === true ? endedWords : streamStoppedWords, stoppedLine(x.stopReason),
                       [button("openProgramme", openProgrammeWords), button("back", backWords)])
        }
        if (view === "signInChanged") {
            return out("", signInChangedWords, "", [button("back", backWords)])
        }
        if (view === "account") {
            var connect = x.isOwner === true && x.canConnect === true
            var buttons = connect ? [button("account", accountButton(x.name, x.accountState))] : []
            buttons.push(button("back", backWords))
            return out(connect ? "orange" : "", cannotPlayWords, accountWords(x.name, x.isOwner === true), buttons)
        }
        if (view === "failed") {
            var reason = liveText.reasonOf(failure || {}, "play")
            var code = failure ? words(failure.code) : ""
            var list = []
            if (reason.canRetry) {
                list.push(button("retry", liveText.tryAgainWords))
            }
            if (code === "LIVE_STREAM_UNAVAILABLE" || code === "LIVE_STREAM_EXPIRED" || code === "LIVE_PROTOCOL_UNSUPPORTED") {
                list.push(button("openProgramme", openProgrammeWords))
            }
            list.push(button("back", backWords))
            return out("red", cannotPlayWords, reason.words, list)
        }
        return out("", "", "", [])
    }
}
