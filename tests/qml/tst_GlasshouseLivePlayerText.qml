import QtQuick
import QtTest
import "../../src/qml/glasshouse/live" as Live

// The Live player's words (glasshouse/live/LivePlayerText.qml). What matters: every heading,
// line and button of the player's states is the one drawn and chosen; a failure's sentence comes
// from LiveText.reasonOf with "play"; the server's own sentence is told apart from the
// controller's fallback; a track reads as the film player's menu reads it; and no word a person
// sees holds a word of the server's.
TestCase {
    id: testCase
    name: "GlasshouseLivePlayerText"

    // The one film words' instance reads these two of the context name playerController.
    QtObject {
        id: playerController
        property string sessionState: ""
        property string sessionError: ""
    }

    Component { id: wordsMaker; Live.LivePlayerText {} }

    readonly property var neverWords: ["provider", "catalog", "egress", "session", "lease", "relay", "remux",
                                       "failover", "manifest", "upstream", "endpoint", "token", "payload",
                                       "capability", "grant", "revision"]

    function make() {
        return createTemporaryObject(wordsMaker, testCase)
    }
    function texts(buttons) {
        var out = []
        for (var i = 0; i < buttons.length; ++i) {
            out.push(buttons[i].text)
        }
        return out
    }
    function ids(buttons) {
        var out = []
        for (var i = 0; i < buttons.length; ++i) {
            out.push(buttons[i].id)
        }
        return out
    }

    function test_state_words() {
        var w = make()
        compare(w.busyWords("starting"), "Starting…")
        compare(w.busyWords("watching"), "")
        compare(w.busyWords("pickingUp"), "Picking up the stream again…")
        compare(w.busyWords("anotherPicture"), "Trying another picture…")
        compare(w.busyWords("changingPicture"), "Changing the picture…")

        var connecting = w.panelOf("connecting", null, { seconds: 4, tryNowLive: true })
        compare(connecting.heading, "Connecting again…")
        compare(connecting.sentence, "Trying again in 4 s")
        compare(texts(connecting.buttons), ["Try now", "Stop trying"])
        compare(ids(connecting.buttons), ["tryNow", "stopTrying"])
        compare(connecting.buttons[0].enabled, true)
        compare(w.panelOf("connecting", null, { seconds: 0, tryNowLive: false }).sentence, "Trying again now…")
        compare(w.panelOf("connecting", null, { seconds: 0, tryNowLive: false }).buttons[0].enabled, false)

        var ended = w.panelOf("ended", null, {})
        compare(ended.heading, "This programme has ended")
        compare(ended.sentence, "")
        compare(texts(ended.buttons), ["Back"])
        compare(ended.buttons[0].primary, true)

        var stopped = w.panelOf("stopped", null, { endPassed: false })
        compare(stopped.tone, "")
        compare(stopped.heading, "This stream stopped")
        compare(stopped.sentence, "It isn't available any more. Open the programme again to see what can play.")
        compare(texts(stopped.buttons), ["Open the programme", "Back"])
        compare(ids(stopped.buttons), ["openProgramme", "back"])
        compare(stopped.buttons[0].primary, true)
        compare(stopped.buttons[1].primary, false)
        compare(w.panelOf("stopped", null, { endPassed: true }).heading, "This programme has ended")

        var signIn = w.panelOf("signInChanged", null, {})
        compare(signIn.tone, "")
        compare(signIn.heading, "Live TV stopped because your sign-in changed.")
        compare(signIn.sentence, "")
        compare(texts(signIn.buttons), ["Back"])
        compare(signIn.buttons[0].primary, true)

        var failed = w.panelOf("failed", { code: "LIVE_PROVIDER_UNAVAILABLE", message: "x", retryable: false }, {})
        compare(failed.tone, "red")
        compare(failed.heading, "This can't play right now")
        compare(failed.sentence, "The add-on isn't working right now.")
        compare(texts(failed.buttons), ["Try again", "Back"])
        compare(ids(failed.buttons), ["retry", "back"])
        compare(failed.buttons[0].primary, true)
        compare(failed.buttons[1].primary, false)

        var stream = w.panelOf("failed", { code: "LIVE_PROTOCOL_UNSUPPORTED", message: "x" }, {})
        compare(texts(stream.buttons), ["Open the programme", "Back"])
        var streamGone = w.panelOf("failed", { code: "LIVE_STREAM_EXPIRED", message: "x" }, {})
        compare(texts(streamGone.buttons), ["Open the programme", "Back"])

        var notAllowed = w.panelOf("failed", { code: "LIVE_CAPABILITY_REQUIRED", message: "x" }, {})
        compare(notAllowed.sentence, "You can't watch Live TV on this server.")
        compare(texts(notAllowed.buttons), ["Back"])
        compare(notAllowed.buttons[0].primary, true)

        var owner = w.panelOf("account", null, { isOwner: true, canConnect: true, name: "Local Channels",
                                                 accountState: "needs_account" })
        compare(owner.tone, "orange")
        compare(owner.heading, "This can't play right now")
        compare(owner.sentence, "Local Channels needs its account.")
        compare(texts(owner.buttons), ["Connect Local Channels…", "Back"])
        compare(ids(owner.buttons), ["account", "back"])
        var again = w.panelOf("account", null, { isOwner: true, canConnect: true, name: "Local Channels",
                                                 accountState: "ready" })
        compare(texts(again.buttons), ["Reconnect Local Channels…", "Back"])
        var someone = w.panelOf("account", null, { isOwner: false, canConnect: false, name: "Local Channels" })
        compare(someone.tone, "")
        compare(someone.sentence, "Local Channels needs its account. Ask the owner of the server.")
        compare(texts(someone.buttons), ["Back"])
        var nameless = w.panelOf("account", null, { isOwner: true, canConnect: true, name: "", accountState: "needs_account" })
        compare(nameless.sentence, "This add-on needs its account.")
        compare(texts(nameless.buttons), ["Connect the add-on…", "Back"])

        compare(w.panelOf("watching", null, {}).heading, "")
        compare(w.panelOf("watching", null, {}).buttons.length, 0)
        compare(w.titleWords(""), "Untitled")
        compare(w.titleWords("  Evening match "), "Evening match")
        compare(w.pictureRefused, "Couldn't change the picture.")
    }

    // The stopped panel's line depends on why it stopped: only where trying ran out does it say
    // the stream isn't available any more. Without a reason it reads as when trying ran out.
    function test_stopped_line_depends_on_why() {
        var w = make()
        var ranOut = w.panelOf("stopped", null, { endPassed: false, stopReason: "ranOut" })
        compare(ranOut.heading, "This stream stopped")
        compare(ranOut.sentence, "It isn't available any more. Open the programme again to see what can play.")
        compare(ids(ranOut.buttons), ["openProgramme", "back"])
        var byYou = w.panelOf("stopped", null, { endPassed: false, stopReason: "byYou" })
        compare(byYou.heading, "This stream stopped")
        compare(byYou.sentence, "Open the programme again to see what can play.")
        compare(ids(byYou.buttons), ["openProgramme", "back"])
        compare(byYou.buttons[0].primary, true)
        var unexplained = w.panelOf("stopped", null, { endPassed: false, stopReason: "unexplained" })
        compare(unexplained.sentence, "Open the programme again to see what can play.")
        compare(ids(unexplained.buttons), ["openProgramme", "back"])
        compare(w.panelOf("stopped", null, { endPassed: true, stopReason: "byYou" }).heading, "This programme has ended")
        compare(w.panelOf("stopped", null, { endPassed: true, stopReason: "byYou" }).sentence,
                "Open the programme again to see what can play.")
        // A caller that gives no reason, or one the words do not know, reads as before.
        compare(w.panelOf("stopped", null, { endPassed: false }).sentence,
                "It isn't available any more. Open the programme again to see what can play.")
        compare(w.panelOf("stopped", null, {}).sentence,
                "It isn't available any more. Open the programme again to see what can play.")
        compare(w.panelOf("stopped", null, null).sentence,
                "It isn't available any more. Open the programme again to see what can play.")
        compare(w.panelOf("stopped", null, { stopReason: "somethingElse" }).sentence,
                "It isn't available any more. Open the programme again to see what can play.")
        compare(w.stoppedLine("ranOut"), "It isn't available any more. Open the programme again to see what can play.")
        compare(w.stoppedLine("byYou"), "Open the programme again to see what can play.")
        compare(w.stoppedLine("unexplained"), "Open the programme again to see what can play.")
        compare(w.stoppedLine(undefined), "It isn't available any more. Open the programme again to see what can play.")
    }

    // The player's failures whose button cannot help, and the words that promise nothing.
    function test_failed_panels_offer_only_what_can_help() {
        var w = make()
        var surface = w.panelOf("failed", { code: "LIVE_CLIENT_PLAYER_UNAVAILABLE", message: "", retryable: true }, {})
        compare(surface.tone, "red")
        compare(surface.sentence, "The player isn't ready.")
        compare(ids(surface.buttons), ["back"])
        compare(surface.buttons[0].primary, true)
        var runOut = w.panelOf("failed", { code: "LIVE_STREAM_EXPIRED", message: "x", retryable: true }, {})
        compare(runOut.sentence, "This picture has run out. Open the programme to choose it again.")
        compare(ids(runOut.buttons), ["openProgramme", "back"])
        var busy = w.panelOf("failed", { code: "LIVE_RATE_LIMITED", message: "x", retryable: true }, {})
        compare(busy.sentence, "Too many requests at once. Try again in a moment.")
        compare(ids(busy.buttons), ["retry", "back"])
        // A refused account is a failure told in red with Back: only a wanted account opens the
        // account's road.
        var refused = w.panelOf("failed", { code: "LIVE_UPSTREAM_AUTH_FAILED", message: "x", retryable: false },
                                { isOwner: true, canConnect: true, name: "Local Channels" })
        compare(refused.tone, "red")
        compare(refused.sentence, "The add-on's account was refused.")
        compare(ids(refused.buttons), ["back"])
    }

    function test_behind_words() {
        var w = make()
        compare(w.behindWords(5), "Live")
        compare(w.behindWords(0), "Live")
        compare(w.behindWords(NaN), "Live")
        compare(w.behindWords(42), "42 s behind")
        compare(w.behindWords(61), "1 min behind")
        compare(w.behindWords(150), "3 min behind")
        compare(w.liveWords, "Live")
        compare(w.goLiveWords, "Back to live")
        compare(w.rewindWords, "Rewind")
        compare(w.menuWords, "Audio, subtitles and picture")
        compare(w.infoWords, "Technical details")
        compare(w.fullScreenWords(false), "Full screen")
        compare(w.fullScreenWords(true), "Leave full screen")
        compare(w.pauseWords(false), "Pause")
        compare(w.pauseWords(true), "Play")
    }

    // The bar's word at the live edge: "Replay" for a programme listed as ended, "Live" for any
    // other state, one the app does not know, or none.
    function test_the_word_at_the_live_edge() {
        var w = make()
        compare(w.replayWords, "Replay")
        compare(w.edgeWords("ended"), "Replay")
        var others = ["live", "scheduled", "unavailable", "postponed", "", "Ended", null, undefined, 3]
        for (var i = 0; i < others.length; ++i) {
            compare(w.edgeWords(others[i]), "Live", String(others[i]))
        }
    }

    function test_countdown_words() {
        var w = make()
        compare(w.countdownWords(4), "Trying again in 4 s")
        compare(w.countdownWords(1), "Trying again in 1 s")
        compare(w.countdownWords(0), "Trying again now…")
        compare(w.countdownWords(-1), "Trying again now…")
    }

    function test_delivery_and_vpn_words() {
        var w = make()
        compare(w.deliveryWords("server_relay"), "Through the server")
        compare(w.deliveryWords("server_remux"), "Through the server, repackaged")
        compare(w.deliveryWords("client_direct"), "Not through the server")
        compare(w.deliveryWords("something_new"), "")
        compare(w.deliveryWords(""), "")
        compare(w.vpnWords("server_default"), "Not through the VPN")
        compare(w.vpnWords("protected"), "Through the VPN")
        compare(w.vpnWords("direct_fallback"), "Not through the VPN: it was down")
        compare(w.vpnWords("other"), "")
        compare(w.vpnWords(undefined), "")
    }

    function test_picture_words() {
        var w = make()
        compare(w.pictureWords("Main feed", "1080p", 0), "Main feed · 1080p")
        compare(w.pictureWords("Main feed", "", 0), "Main feed")
        compare(w.pictureWords("", "", 1), "Picture 2")
        compare(w.pictureWords("  ", undefined, 2), "Picture 3")
    }

    function test_account_words() {
        var w = make()
        compare(w.accountWords("Local Channels", true), "Local Channels needs its account.")
        compare(w.accountWords("Local Channels", false), "Local Channels needs its account. Ask the owner of the server.")
        compare(w.accountWords("", true), "This add-on needs its account.")
        compare(w.accountWords("", false), "This add-on needs its account. Ask the owner of the server.")
        compare(w.accountButton("Local Channels", "needs_account"), "Connect Local Channels…")
        compare(w.accountButton("Local Channels", "ready"), "Reconnect Local Channels…")
        compare(w.accountButton("", "needs_account"), "Connect the add-on…")
        compare(w.accountButton("", ""), "Reconnect the add-on…")
    }

    function test_fallbacks_are_not_the_servers_words() {
        var w = make()
        var fallbacks = [["LIVE_STREAM_UNAVAILABLE", "This stream is no longer available. Reload the event to see current options."],
                         ["LIVE_STREAM_EXPIRED", "This stream is no longer available. Reload the event to see current options."],
                         ["LIVE_PROTOCOL_UNSUPPORTED", "This stream is not compatible with this client."],
                         ["LIVE_FAILOVER_EXHAUSTED", "Playback could not recover using the available sources."],
                         ["LIVE_SESSION_EXPIRED", "This Live session has ended. Reload the event to try again."],
                         ["LIVE_SESSION_NOT_FOUND", "This Live session has ended. Reload the event to try again."],
                         ["LIVE_PROVIDER_UNAVAILABLE", "Playback could not be completed."]]
        for (var i = 0; i < fallbacks.length; ++i) {
            compare(w.fallbackOf(fallbacks[i][0]), fallbacks[i][1], fallbacks[i][0])
            compare(w.serverWords(fallbacks[i][0], fallbacks[i][1]), "", fallbacks[i][0])
        }
        compare(w.serverWords("LIVE_PROVIDER_UNAVAILABLE", "The add-on's runtime is restarting."), "The add-on's runtime is restarting.")
        compare(w.serverWords("LIVE_CLIENT_NETWORK", "Live request failed with HTTP 502."), "")
        compare(w.serverWords("LIVE_CLIENT_CANCELLED", "Anything at all"), "")
        compare(w.serverWords("", ""), "")
    }

    function test_track_words_come_from_the_film() {
        var w = make()
        var english = { id: "1", label: "EN / Main", language: "en", title: "", selected: true }
        compare(w.trackWords(english, [english]), "English")
        compare(w.trackWords({ id: "2", label: "EN / Commentary", language: "en", title: "Commentary" }), "English · Commentary")
        compare(w.trackWords({ id: "no" }), "Off")
        compare(w.offWords, "Off")
        var a = { id: "1", label: "EN", language: "en", title: "" }
        var b = { id: "3", label: "EN", language: "en", title: "" }
        compare(w.trackWords(a, [a, b]), "English · Track 1")
        compare(w.trackWords(b, [a, b]), "English · Track 3")
    }

    // A language is said by its name, as the film player names it; "und" and a code the app cannot
    // name are left out rather than shown raw, and the row reads its title or its number instead.
    function test_a_track_language_by_its_name() {
        var w = make()
        compare(w.trackWords({ id: "1", label: "ENG", language: "eng", title: "" }), "English")
        compare(w.trackWords({ id: "1", label: "PT-BR", language: "pt-BR", title: "" }), "Portuguese (Brazil)")
        compare(w.trackWords({ id: "1", label: "UND", language: "und", title: "" }), "Track 1")
        compare(w.trackWords({ id: "2", label: "UND / Commentary", language: "und", title: "Commentary" }), "Commentary")
        compare(w.trackWords({ id: "1", label: "QQX", language: "qqx", title: "" }), "Track 1")
        compare(w.trackWords({ id: "1", label: "UND", language: "", title: "" }), "Track 1", "a raw code in the label is not shown")
        var a = { id: "1", label: "UND", language: "und", title: "" }
        var b = { id: "2", label: "UND", language: "und", title: "" }
        compare(w.trackWords(a, [a, b]), "Track 1")
        compare(w.trackWords(b, [a, b]), "Track 2")
    }

    function test_technical_rows() {
        var w = make()
        var held = { sessionId: "3bf16e45-1784-54d4-b341-000000000001", deliveryMode: "server_relay",
                     egressMode: "server_default", sourceLabel: "Main feed", sourceQuality: "1080p" }
        var none = { code: "", message: "", retryable: false, serverWords: "" }
        var playing = w.technicalRows(held, none, "watching")
        compare(playing.map(function(r) { return r.label }), ["Picture", "How it reaches you", "VPN", "Playback number"])
        compare(playing[0].value, "Main feed, 1080p")
        compare(playing[1].value, "Through the server")
        compare(playing[1].code, "server_relay")
        compare(playing[2].value, "Not through the VPN")
        compare(playing[2].code, "server_default")
        compare(playing[3].value, "")
        compare(playing[3].code, held.sessionId)
        var failure = { code: "LIVE_PROVIDER_UNAVAILABLE", message: "Runtime restarting.", retryable: true,
                        serverWords: "Runtime restarting." }
        var failed = w.technicalRows(held, failure, "failed")
        compare(failed.map(function(r) { return r.label }),
                ["Picture", "What happened", "The server's words", "How it reached you", "VPN", "Playback number"])
        compare(failed[1].code, "LIVE_PROVIDER_UNAVAILABLE")
        compare(failed[2].code, "Runtime restarting.")
        var fallback = w.technicalRows(held, { code: "LIVE_FAILOVER_EXHAUSTED", message: "x", serverWords: "" }, "stopped")
        compare(fallback.map(function(r) { return r.label }),
                ["Picture", "What happened", "How it reached you", "VPN", "Playback number"])
        // A stream that does not pass the server has no VPN row.
        var direct = w.technicalRows({ sessionId: "n", deliveryMode: "client_direct", egressMode: "server_default",
                                       sourceLabel: "", sourceQuality: "" }, none, "watching")
        compare(direct.map(function(r) { return r.label }), ["How it reaches you", "Playback number"])
        compare(w.technicalRows({}, none, "watching").length, 0)
        compare(w.technicalText(failed).split("\n")[0], "Picture: Main feed, 1080p")
        compare(w.technicalText(failed).split("\n")[3], "How it reached you: Through the server server_relay")
    }

    function test_no_word_of_the_never_list() {
        var w = make()
        var outputs = []
        var views = ["starting", "watching", "connecting", "pickingUp", "anotherPicture", "changingPicture",
                     "ended", "stopped", "signInChanged", "failed", "account"]
        var codes = ["", "LIVE_PROVIDER_UNAVAILABLE", "LIVE_STREAM_UNAVAILABLE", "LIVE_FAILOVER_EXHAUSTED",
                     "LIVE_SESSION_EXPIRED", "LIVE_CAPABILITY_REQUIRED", "LIVE_CLIENT_PLAYER_UNAVAILABLE",
                     "LIVE_EGRESS_REQUIRED", "LIVE_RELAY_CAPACITY", "LIVE_CLIENT_CANCELLED", "LIVE_SOMETHING_NEW"]
        for (var v = 0; v < views.length; ++v) {
            outputs.push(w.busyWords(views[v]))
            for (var c = 0; c < codes.length; ++c) {
                [true, false].forEach(function(flag) {
                    var p = w.panelOf(views[v], { code: codes[c], message: "x" },
                                      { endPassed: flag, isOwner: flag, canConnect: flag, name: "", seconds: 3,
                                        tryNowLive: flag, stopReason: flag ? "byYou" : "ranOut" })
                    outputs.push(p.heading, p.sentence)
                    p.buttons.forEach(function(b) { outputs.push(b.text) })
                })
            }
        }
        var held = { sessionId: "n", deliveryMode: "server_relay", egressMode: "protected", sourceLabel: "Main",
                     sourceQuality: "" };
        ["server_relay", "server_remux", "client_direct"].forEach(function(m) { outputs.push(w.deliveryWords(m)) });
        ["server_default", "protected", "direct_fallback"].forEach(function(m) { outputs.push(w.vpnWords(m)) })
        w.technicalRows(held, { code: "X", message: "y", serverWords: "y" }, "failed").forEach(function(r) {
            outputs.push(r.label, r.value)
        })
        outputs.push(w.behindWords(42), w.behindWords(300), w.countdownWords(3), w.countdownWords(0),
                     w.pictureWords("", "", 0), w.accountWords("", false), w.accountButton("", "ready"),
                     w.titleWords(""), w.pictureRefused, w.liveWords, w.goLiveWords, w.rewindWords, w.menuWords,
                     w.infoWords, w.fullScreenWords(true), w.fullScreenWords(false), w.pauseWords(true),
                     w.pauseWords(false), w.audioHeading, w.subtitlesHeading, w.pictureHeading, w.offWords,
                     w.backWords, w.endLine(-1, Date.now()), w.edgeWords("ended"), w.edgeWords("live"))
        verify(outputs.length > 300)
        for (var i = 0; i < outputs.length; ++i) {
            var said = String(outputs[i]).toLowerCase()
            for (var n = 0; n < neverWords.length; ++n) {
                verify(said.indexOf(neverWords[n]) < 0, "\"" + outputs[i] + "\" holds " + neverWords[n])
            }
        }
    }

    function test_end_line() {
        var w = make()
        var now = new Date(2026, 11, 2, 18, 0).getTime()
        compare(w.endLine(new Date(2026, 11, 2, 19, 20).getTime(), now), "Until 7:20 PM")
        compare(w.endLine(-1, now), "")
    }
}
