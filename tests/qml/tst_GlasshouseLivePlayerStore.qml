import QtQuick
import QtTest
import "support" as Support
import "../../src/qml/glasshouse/live" as Live

// The Live player's store (glasshouse/live/LivePlayerStore.qml) on the stand-in for
// livePlayerController (support/LivePlayerStandIn.qml) and the surface stand-in
// (support/MpvDouble.qml). What matters: the one view follows the controller's state and its
// other values, row by row, and never its recovering or statusText; nothing an earlier playback
// left is shown; a stale refusal code is never a failure; "Technical details" keep what played
// after a failure; a heartbeat rebuilds no row of the menu; one let-go of the handle sends one
// move; the playback is ended once, by leaving, and by nothing else.
TestCase {
    id: testCase
    name: "GlasshouseLivePlayerStore"
    when: windowShown

    Window {
        id: window
        width: 640
        height: 480
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // The context names the store reads by default; every test hands its own controller.
    readonly property var livePlayerController: null
    QtObject {
        id: apiClient
        property string homeRole: "owner"
        signal extensionAccountSetupCompleted(string extensionId, string instanceId, string setupId)
    }
    Support.PlaybackSession { id: sessionManager }
    // The one film words' instance inside the Live words reads these two.
    QtObject {
        id: playerController
        property string sessionState: ""
        property string sessionError: ""
    }

    Component { id: standInMaker; Support.LivePlayerStandIn {} }
    Component { id: mpvMaker; Support.MpvDouble {} }
    Component { id: storeMaker; Live.LivePlayerStore {} }
    Component { id: spyMaker; SignalSpy {} }

    readonly property var addon: ({ providerId: "4f6c1d2a-9b7e-4c3d-8a1f-2e5b6c7d8e9f", name: "Local Channels",
                                    extensionId: "ext.local", instanceId: "", accountState: "needs_account" })
    property var sb: null
    property var mpv: null
    property var store: null
    property var noted: []

    function init() {
        apiClient.homeRole = "owner"
        sessionManager.playbackVolume = 100
        sessionManager.playbackMuted = false
        noted = []
    }
    function cleanup() {
        store = null
        sb = null
        mpv = null
    }

    function make(props) {
        mpv = createTemporaryObject(mpvMaker, host)
        sb = createTemporaryObject(standInMaker, testCase)
        var given = { controller: sb, surface: mpv, providerId: addon.providerId, itemKey: "item-key-000000000001",
                      streamOptionKey: "option-key-0000000001", programmeTitle: "Evening match", listedEnd: null,
                      provider: addon, active: true }
        for (var key in (props || {})) {
            given[key] = props[key]
        }
        store = createTemporaryObject(storeMaker, host, given)
        verify(store !== null)
        return store
    }
    function tracks() {
        return [{ id: 1, type: "audio", lang: "en", title: "Main", selected: true },
                { id: 2, type: "audio", lang: "fr", title: "", selected: false },
                { id: 3, type: "sub", lang: "en", title: "", selected: false }]
    }
    // mpv shows a picture that moves, and the store samples it once.
    function sampleMoving(seconds) {
        mpv.set("vo-configured", true)
        mpv.play(seconds === undefined ? 1 : seconds)
        store.sample()
    }
    // Started, answered, the file loaded and the first picture seen.
    function playNow(opts) {
        store.begin()
        verify(sb.answerCreate(opts || {}))
        verify(sb.fileLoaded())
        sampleMoving(1)
        compare(sb.state, "playing")
        compare(store.view, "watching")
    }
    function buttonTexts(panel) {
        var out = []
        for (var i = 0; i < panel.buttons.length; ++i) {
            out.push(panel.buttons[i].text)
        }
        return out
    }
    function labels(rows) {
        var out = []
        for (var i = 0; i < rows.length; ++i) {
            out.push(rows[i].label)
        }
        return out
    }
    function spyOn(target, signalName) {
        return createTemporaryObject(spyMaker, testCase, { target: target, signalName: signalName })
    }

    // ---- before the store's own start ----

    function test_nothing_of_an_earlier_playback_before_own_start() {
        make()
        // Another page's playback failed and was then closed by a change of sign-in.
        verify(sb.attachPlayer(mpv))
        sb.start("other", "other-item-key-00001", "other-option-key-0001", "Other", null)
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        sb.setClosedReason("signInChanged")
        compare(sb.state, "failed")
        compare(store.view, "starting")
        sb.stop()
        compare(sb.state, "ended")
        compare(store.view, "starting")
        compare(store.ownStart, false)
        store.begin()
        compare(store.ownStart, true)
        compare(sb.closedReason, "")
        compare(sb.state, "creating_session")
        compare(store.view, "starting")
        compare(store.failure.code, "")
    }

    function test_start_gives_the_listed_end_plus_three_hours() {
        var end = new Date(2026, 11, 2, 19, 20).getTime()
        make({ listedEnd: end, clockMs: end - 60000 })
        compare(store.endGiven().getTime(), end + 3 * 3600 * 1000)
        store.begin()
        compare(sb.callsOf("start").length, 1)
        compare(sb.privateState().expectedEndMs, end + 3 * 3600 * 1000)
        compare(store.listedEndMs, end)
        store.listedEnd = new Date(end)
        compare(store.endGiven().getTime(), end + 3 * 3600 * 1000)
        store.listedEnd = new Date(end).toISOString()
        compare(store.endGiven().getTime(), end + 3 * 3600 * 1000)
        var none = [null, undefined, NaN, -1, "", "not a date", Infinity]
        for (var i = 0; i < none.length; ++i) {
            store.listedEnd = none[i]
            compare(store.endGiven(), null, String(none[i]))
            compare(store.listedEndMs, -1, String(none[i]))
        }
    }

    // A replay: the listed end had passed before the playback began, so it plays no part in it.
    // The controller is given no end, and a stop is headed as a stream that stopped.
    function test_a_replay_of_a_programme_long_ended_gives_no_end() {
        var at = Date.now()
        make({ listedEnd: at - 3600 * 1000, clockMs: at })
        playNow()
        compare(sb.callsOf("start")[0].args[4], null, "no end is handed to the controller")
        compare(sb.privateState().expectedEndMs, -1)
        compare(store.endPassed, false)
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(store.view, "stopped")
        compare(store.panel.heading, "This stream stopped")
        store.clockMs = at + 3 * 60000
        store.minuteTimer.triggered()
        compare(store.panel.heading, "This stream stopped", "and stays so as the clock goes on")
        store.startOwn()
        compare(sb.callsOf("start")[1].args[4], null, "a new try of the replay is given no end either")

        // Ended four hours ago: the first break is tried again, not taken for the programme's end.
        make({ listedEnd: at - 4 * 3600 * 1000, clockMs: at })
        playNow()
        compare(sb.callsOf("start")[0].args[4], null)
        verify(sb.breakDown())
        verify(sb.closedReason !== "programmeEnded", "a break is tried again")
        verify(store.view !== "ended")
    }

    // The bar's word at the live edge follows the state the programme was listed with, not the
    // listed end: "Replay" for a programme listed as ended, "Live" for one on now that has run
    // past its listed end, and "Live" with no programme copy at all.
    function test_the_word_at_the_live_edge_follows_the_listed_state() {
        var at = Date.now()
        make({ programme: { key: "harbor-city", title: "Evening match", status: "ended" },
               listedEnd: at - 3600 * 1000, clockMs: at })
        playNow()
        compare(store.listedEnded, true)
        compare(store.edgeWords, "Replay")

        make({ programme: { key: "harbor-city", title: "Evening match", status: "live" },
               listedEnd: at - 10 * 60000, clockMs: at })
        playNow()
        compare(store.replay, true, "begun after the listed end")
        compare(store.listedEnded, false)
        compare(store.edgeWords, "Live", "a match that has overrun is still live")

        make({ listedEnd: at - 3600 * 1000, clockMs: at })
        playNow()
        compare(store.programme, null)
        compare(store.listedEnded, false)
        compare(store.edgeWords, "Live")

        var others = [{ status: "scheduled" }, { status: "unavailable" }, { status: "somethingNew" }, {}, "ended"]
        for (var i = 0; i < others.length; ++i) {
            make({ programme: others[i], listedEnd: null, clockMs: at })
            compare(store.listedEnded, false, JSON.stringify(others[i]))
            compare(store.edgeWords, "Live", JSON.stringify(others[i]))
        }
    }

    // Begun before the listed end: the end plus three hours, as ever, also once it runs past it.
    function test_a_start_before_the_listed_end_gives_the_end_plus_three_hours() {
        var at = Date.now()
        var end = at + 10 * 60000
        make({ listedEnd: end, clockMs: at })
        playNow()
        compare(sb.callsOf("start")[0].args[4], new Date(end + 3 * 3600 * 1000).toISOString())
        compare(sb.privateState().expectedEndMs, end + 3 * 3600 * 1000)
        compare(store.endPassed, false)
        store.clockMs = end + 60000
        store.minuteTimer.triggered()
        compare(store.endPassed, true, "running past its end")
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(store.view, "stopped")
        compare(store.panel.heading, "This programme has ended")
        store.startOwn()
        compare(sb.callsOf("start")[1].args[4], new Date(end + 3 * 3600 * 1000).toISOString(),
                "a new try after the end is given the same end")
    }

    function test_start_with_no_end_gives_none() {
        make({ listedEnd: null })
        store.begin()
        compare(sb.callsOf("start")[0].args[4], null)
        compare(sb.privateState().expectedEndMs, -1)
        compare(store.endLine, "")
        compare(store.endPassed, false)
    }

    function test_refused_surface_says_so_and_starts_nothing() {
        make()
        sb.refuseSurface = true
        store.begin()
        compare(sb.callsOf("attachPlayer").length, 1)
        compare(sb.callsOf("start").length, 0)
        compare(store.localFailure, "LIVE_CLIENT_PLAYER_UNAVAILABLE")
        compare(store.view, "failed")
        compare(store.panel.sentence, "The player isn't ready.")
        compare(sb.requestsOf("create").length, 0)
    }

    // ---- the table of views, row by row ----

    function test_row_S_sign_in_changed() {
        make()
        playNow()
        sb.contextChanged({ road: "signInEnding" })
        compare(sb.closedReason, "signInChanged")
        compare(store.view, "signInChanged")
        compare(store.panel.heading, "Live TV stopped because your sign-in changed.")
        compare(buttonTexts(store.panel), ["Back"])
    }

    function test_row_S_wins_over_every_other_row() {
        make({ provider: addon })
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        compare(store.view, "account")
        sb.setClosedReason("signInChanged")
        compare(store.view, "signInChanged")
        sb.setClosedReason("")
        store.tryAgain()
        compare(store.view, "account", "Try again is not the account's button")
        store.startOwn()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        compare(store.view, "failed")
        sb.setClosedReason("signInChanged")
        compare(store.view, "signInChanged")
        sb.setClosedReason("programmeEnded")
        compare(store.view, "ended")
    }

    // A surface that could not be made is refused again at every try: Back alone, and a call of
    // "Try again" all the same starts nothing and asks for the surface no more.
    function test_row_L_local_failure() {
        make()
        sb.refuseSurface = true
        store.begin()
        compare(store.view, "failed")
        compare(buttonTexts(store.panel), ["Back"])
        sb.refuseSurface = false
        store.tryAgain()
        compare(store.localFailure, "LIVE_CLIENT_PLAYER_UNAVAILABLE")
        compare(sb.callsOf("attachPlayer").length, 1)
        compare(sb.callsOf("start").length, 0)
        compare(store.view, "failed")
    }

    // A start that cannot be made (ids missing, no surface) is the store's own call: the failure
    // panel with Back alone, nothing asked of the controller, and begin() after it does nothing.
    function test_a_start_that_cannot_be_made_data() {
        return [
            { tag: "ids missing", code: "LIVE_CLIENT_INVALID_REQUEST" },
            { tag: "no surface", code: "LIVE_CLIENT_PLAYER_UNAVAILABLE" }
        ]
    }
    function test_a_start_that_cannot_be_made(data) {
        make()
        store.cannotStart(data.code)
        compare(store.ownStart, true)
        compare(store.localFailure, data.code)
        compare(store.view, "failed")
        compare(store.panel.tone, "red")
        compare(buttonTexts(store.panel), ["Back"])
        store.begin()
        store.tryAgain()
        store.cannotStart("LIVE_CLIENT_FAILED")
        compare(store.localFailure, data.code, "said once")
        compare(sb.callsOf("attachPlayer").length, 0)
        compare(sb.callsOf("start").length, 0)
        // After leaving, nothing more is written.
        var other = make()
        other.leave()
        other.cannotStart(data.code)
        compare(other.localFailure, "")
    }

    function test_row_A_account_owner() {
        make()
        var asked = spyOn(store, "accountPageWanted")
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect the account.", false))
        compare(store.view, "account")
        compare(store.panel.tone, "orange")
        compare(store.panel.heading, "This can't play right now")
        compare(store.panel.sentence, "Local Channels needs its account.")
        compare(buttonTexts(store.panel), ["Connect Local Channels…", "Back"])
        store.connectAccount()
        compare(store.accountAsked, true)
        compare(asked.count, 1)
        compare(asked.signalArguments[0][0], "ext.local")
        compare(asked.signalArguments[0][1], "")
    }

    function test_row_A_account_someone_else() {
        apiClient.homeRole = "member"
        make()
        var asked = spyOn(store, "accountPageWanted")
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        compare(store.view, "account")
        compare(store.panel.tone, "")
        compare(store.panel.sentence, "Local Channels needs its account. Ask the owner of the server.")
        compare(buttonTexts(store.panel), ["Back"])
        store.connectAccount()
        compare(asked.count, 0)
        compare(store.accountAsked, false)
    }

    function test_row_E_programme_ended() {
        make()
        playNow()
        sb.stop()
        compare(sb.state, "ended")
        compare(sb.closedReason, "")
        compare(store.view, "ended")
        compare(store.panel.heading, "This programme has ended")
        compare(buttonTexts(store.panel), ["Back"])
    }

    function test_row_E_programme_ended_by_the_controller_reads_ended_not_sign_in() {
        // Begun before its listed end, and the listed end plus three hours is now 10 s away: an
        // end of file is the programme's end.
        var end = Date.now() - 3 * 3600 * 1000 + 10000
        make({ listedEnd: end, clockMs: end - 60000 })
        playNow()
        verify(sb.fileEnded("eof"))
        compare(sb.closedReason, "programmeEnded")
        compare(store.view, "ended")
        compare(store.panel.heading, "This programme has ended")
        // The server's own end, also when it reads "expired".
        store.startOwn()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        verify(sb.heartbeatAnswer({ state: "expired" }))
        compare(sb.state, "unavailable")
        compare(sb.closedReason, "serverEnded")
        compare(store.view, "ended")
        store.startOwn()
        verify(sb.answerCreate({}))
        verify(sb.heartbeatAnswer({ state: "ended" }))
        compare(store.view, "ended")
    }

    function test_row_X_an_unknown_reason_reads_stopped() {
        make()
        playNow()
        sb.setClosedReason("somethingNew")
        compare(store.view, "stopped")
        compare(store.panel.heading, "This stream stopped")
    }

    function test_row_U_trying_ran_out_reads_stream_stopped() {
        make()
        playNow()
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(sb.state, "unavailable")
        compare(store.view, "stopped")
        compare(store.panel.tone, "")
        compare(store.panel.heading, "This stream stopped")
        compare(store.panel.sentence, "It isn't available any more. Open the programme again to see what can play.")
        compare(buttonTexts(store.panel), ["Open the programme", "Back"])
    }

    function test_row_U_stopped_by_you_reads_stream_stopped() {
        make()
        playNow()
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(store.view, "connecting")
        store.stopTrying()
        compare(sb.callsOf("cancelRecovery").length, 1)
        compare(sb.state, "unavailable")
        compare(store.stoppedByYou, true)
        compare(store.view, "stopped")
        compare(buttonTexts(store.panel), ["Open the programme", "Back"])
    }

    function test_row_U_stream_codes_read_stream_stopped() {
        make()
        playNow()
        verify(sb.failHeartbeat("LIVE_SESSION_EXPIRED", "", false))
        compare(sb.state, "unavailable")
        compare(store.view, "stopped")
        store.startOwn()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_STREAM_UNAVAILABLE", "", false))
        verify(sb.failRecovery("LIVE_STREAM_UNAVAILABLE", "Gone.", false))
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_STREAM_UNAVAILABLE")
        compare(store.view, "stopped")
    }

    function test_row_U_after_the_listed_end_reads_programme_ended() {
        var end = Date.now() - 60000
        make({ listedEnd: end, clockMs: end - 60000 })
        playNow()
        compare(store.endPassed, false, "begun before its listed end")
        store.clockMs = end + 60000
        store.minuteTimer.triggered()
        compare(store.endPassed, true)
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(store.view, "stopped")
        compare(store.panel.heading, "This programme has ended")
        compare(buttonTexts(store.panel), ["Open the programme", "Back"])
    }

    function test_row_F_failed() {
        make()
        store.begin()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on is restarting.", true))
        compare(store.view, "failed")
        compare(store.panel.tone, "red")
        compare(store.panel.heading, "This can't play right now")
        compare(store.panel.sentence, "The add-on isn't working right now.")
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        // "unavailable" with a code that is not a stream's.
        store.tryAgain()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        verify(sb.runOutOfReconnects())
        verify(sb.answerRefresh({ revision: 99 }))
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLIENT_RECOVERY_INVALID")
        compare(store.view, "failed")
    }

    function test_row_I_idle_after_start_reads_stopped() {
        make()
        playNow()
        sb.routeExited()
        compare(sb.state, "idle")
        compare(store.view, "stopped")
        compare(store.panel.heading, "This stream stopped")
    }

    // A change of the sign-in's rights closes whatever the controller holds, also when nothing
    // plays: an idle that follows a failure or the account panel, with no act of the person,
    // keeps the panel that was showing, and the account's road goes on working.
    function test_an_idle_after_a_failure_keeps_its_panel_data() {
        return [
            { tag: "a failure", code: "LIVE_PROVIDER_UNAVAILABLE", view: "failed", buttons: ["Try again", "Back"] },
            { tag: "the account", code: "LIVE_ACCOUNT_REQUIRED", view: "account",
              buttons: ["Connect Local Channels…", "Back"] }
        ]
    }
    function test_an_idle_after_a_failure_keeps_its_panel(data) {
        make()
        store.begin()
        verify(sb.failCreate(data.code, "Down.", data.view === "failed"))
        compare(store.view, data.view)
        var panel = JSON.stringify(store.panel)
        if (data.view === "account") {
            store.connectAccount()
        }
        sb.contextChanged({ road: "authContextInvalidated" })
        compare(sb.state, "idle")
        compare(sb.closedReason, "")
        compare(store.view, data.view)
        compare(JSON.stringify(store.panel), panel)
        compare(buttonTexts(store.panel), data.buttons)
        compare(store.techRows[0].label, "What happened")
        if (data.view === "account") {
            var connected = spyOn(store, "accountConnected")
            apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
            compare(connected.count, 1)
            verify(store.accountRetryTimer.running)
        }
        store.tryAgain()
        store.accountRetryTimer.triggered()
        compare(sb.callsOf("start").length, 2, "Try again or the account's retry starts once more")
        compare(store.view, "starting")
    }

    // Trying that ran out stays the stopped panel through the same idle, its line unchanged.
    function test_an_idle_after_trying_ran_out_keeps_its_line() {
        make()
        playNow()
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        sb.contextChanged({ road: "authContextInvalidated" })
        compare(sb.state, "idle")
        compare(store.view, "stopped")
        compare(store.panel.sentence, "It isn't available any more. Open the programme again to see what can play.")
    }

    // The stopped panel's line follows why it stopped: trying ran out keeps "isn't available any
    // more"; the person's own "Stop trying" and an end the app cannot explain do not say it.
    function test_the_stopped_line_follows_why() {
        make()
        playNow()
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        store.stopTrying()
        compare(store.view, "stopped")
        compare(store.panel.sentence, "Open the programme again to see what can play.")
        // Stop trying in the reload after a reconnect: the same.
        store.startOwn()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        verify(sb.breakDown())
        verify(sb.reconnectFires())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        store.stopTrying()
        compare(sb.state, "idle")
        compare(store.panel.sentence, "Open the programme again to see what can play.")
        // An idle after a playback held, with no act of the person.
        store.startOwn()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        sb.routeExited()
        compare(store.view, "stopped")
        compare(store.panel.sentence, "Open the programme again to see what can play.")
        // A reason the app does not know.
        store.startOwn()
        verify(sb.answerCreate({}))
        sb.setClosedReason("somethingNew")
        compare(store.view, "stopped")
        compare(store.panel.sentence, "Open the programme again to see what can play.")
        // A stream that is gone.
        store.startOwn()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        verify(sb.failHeartbeat("LIVE_SESSION_EXPIRED", "", false))
        compare(store.view, "stopped")
        compare(store.panel.sentence, "It isn't available any more. Open the programme again to see what can play.")
    }

    // While the page pops after leave(), the store gives the view it had when leave() ran, so
    // nothing on the page changes on the way out.
    function test_after_leave_the_view_stays_the_one_shown() {
        make()
        store.begin()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        compare(store.view, "failed")
        store.leave()
        compare(sb.state, "idle")
        compare(store.view, "failed")
        compare(store.panel.heading, "This can't play right now")
        var watching = make()
        playNow()
        watching.leave()
        compare(sb.state, "idle")
        compare(watching.view, "watching")
        // The card for connecting again keeps its words too, its seconds included.
        var connecting = make()
        playNow()
        sb.reconnectDelaysMs = [4000, 4000, 4000, 4000, 4000]
        verify(sb.breakDown())
        connecting.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(connecting.view, "connecting")
        var panel = JSON.stringify(connecting.panel)
        connecting.leave()
        compare(sb.state, "idle")
        compare(connecting.view, "connecting")
        compare(JSON.stringify(connecting.panel), panel)
        compare(connecting.panel.sentence, "Trying again in 4 s")
    }

    function test_row_R1_connecting_with_seconds() {
        make()
        playNow()
        sb.reconnectDelaysMs = [4000, 4000, 4000, 8000, 15000]
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(sb.state, "reconnecting")
        compare(store.view, "connecting")
        compare(store.step, "connecting")
        compare(store.panel.heading, "Connecting again…")
        compare(store.panel.sentence, "Trying again in 4 s")
        compare(buttonTexts(store.panel), ["Try now", "Stop trying"])
        compare(store.panel.buttons[0].enabled, true)
        verify(sb.countdownTick())
        compare(store.panel.sentence, "Trying again in 3 s")
    }

    // The first try of a reconnect shows as a stall for its first 2 s: the view stays watching and
    // the disc comes after its 600 ms as for any stall. Answered within 2 s, the card is never seen.
    function test_a_short_reconnect_shows_as_a_stall() {
        make()
        playNow()
        var views = []
        store.viewChanged.connect(function() { views.push(store.view) })
        verify(sb.breakDown())
        compare(sb.state, "reconnecting")
        compare(sb.reconnectAttempt, 1)
        compare(store.view, "watching")
        compare(store.stallShown, false)
        verify(store.stallTimer.running, "the stall's moment runs")
        compare(store.quietTimer.interval, 2000)
        verify(store.quietTimer.running)
        store.stallTimer.triggered()
        compare(store.stallShown, true)
        verify(sb.reconnectFires())
        compare(sb.state, "loading")
        compare(store.view, "watching", "the reload is the same reconnect")
        compare(store.stallShown, true)
        verify(sb.fileLoaded())
        sampleMoving(2)
        compare(sb.state, "playing")
        compare(store.view, "watching")
        compare(store.stallShown, false)
        verify(!store.quietTimer.running)
        compare(views.indexOf("connecting"), -1, "the card is never shown")
    }

    // A first try that lasts 2 s shows the card from then on, with its seconds; in the reload too.
    function test_a_reconnect_that_lasts_shows_the_card_at_2_s() {
        make()
        playNow()
        sb.reconnectDelaysMs = [4000, 4000, 4000, 4000, 4000]
        verify(sb.breakDown())
        compare(store.view, "watching")
        store.quietTimer.triggered()
        compare(store.view, "connecting")
        compare(store.stallShown, false)
        compare(store.panel.sentence, "Trying again in 4 s")
        compare(buttonTexts(store.panel), ["Try now", "Stop trying"])
        verify(sb.reconnectFires())
        compare(store.view, "connecting", "the card stays through the reload")
        verify(sb.fileLoaded())
        compare(store.view, "watching")
        // A slow reload: the 2 s are counted from the start of the reconnect, not from the reload.
        sb.reconnectDelaysMs = [500, 4000, 4000, 4000, 4000]
        verify(sb.stableFires(), "the playback ran steady: the next break is a first try again")
        compare(sb.reconnectAttempt, 0)
        verify(sb.breakDown())
        compare(sb.reconnectAttempt, 1)
        verify(sb.reconnectFires())
        compare(sb.state, "loading")
        compare(store.view, "watching")
        verify(store.quietTimer.running)
        store.quietTimer.triggered()
        compare(store.view, "connecting")
        compare(store.panel.sentence, "Trying again now…")
    }

    // From the second try on, the card shows at once.
    function test_a_second_try_shows_the_card_at_once() {
        make()
        playNow()
        verify(sb.breakDown())
        compare(store.view, "watching")
        verify(sb.reconnectFires())
        verify(sb.breakDown())
        compare(sb.state, "reconnecting")
        compare(sb.reconnectAttempt, 2)
        compare(store.view, "connecting")
        verify(!store.quietTimer.running)
    }

    // Another picture took over and its reload breaks before it was seen: the controller counts
    // from 1 again, but nothing was playing, so the card shows at once. Once the new picture has
    // been seen, its next break is quiet again.
    function test_a_break_after_another_picture_shows_the_card_at_once() {
        make()
        playNow()
        verify(sb.runOutOfReconnects())
        verify(sb.toAnotherPicture())
        verify(sb.answerFailover({}))
        compare(sb.state, "loading")
        compare(store.view, "anotherPicture")
        compare(sb.reconnectAttempt, 0)
        var views = []
        store.viewChanged.connect(function() { views.push(store.view) })
        verify(sb.breakDown())
        compare(sb.state, "reconnecting")
        compare(sb.reconnectAttempt, 1)
        compare(store.view, "connecting")
        compare(views.indexOf("watching"), -1, "no quiet moment over a picture never seen")
        verify(!store.quietTimer.running)
        verify(sb.reconnectFires())
        compare(store.view, "connecting", "the card stays through the reload")
        // Loaded but not yet seen: a break still shows the card at once.
        verify(sb.fileLoaded())
        compare(store.view, "watching")
        verify(sb.breakDown())
        compare(store.view, "connecting")
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        sampleMoving(3)
        verify(sb.stableFires())
        compare(sb.reconnectAttempt, 0)
        // Seen and playing: its next break is quiet for 2 s.
        verify(sb.breakDown())
        compare(sb.reconnectAttempt, 1)
        compare(store.view, "watching")
        verify(store.quietTimer.running)
        store.quietTimer.triggered()
        compare(store.view, "connecting")
    }

    // The person's own change of picture: a break in the new picture's reload shows the card at once.
    function test_a_break_after_a_change_of_picture_shows_the_card_at_once() {
        make()
        playNow()
        store.choosePicture(1)
        compare(store.view, "changingPicture")
        verify(sb.answerFailover({}))
        compare(sb.state, "loading")
        compare(sb.reconnectAttempt, 0)
        verify(sb.breakDown())
        compare(sb.state, "reconnecting")
        compare(sb.reconnectAttempt, 1)
        compare(store.view, "connecting")
        verify(!store.quietTimer.running)
    }

    function test_row_R2_picking_up() {
        make()
        playNow()
        verify(sb.runOutOfReconnects())
        compare(store.view, "pickingUp")
        compare(store.busyWords, "Picking up the stream again…")
    }

    function test_row_R3_changing_the_picture() {
        make()
        playNow()
        store.choosePicture(1)
        compare(sb.state, "switching_source")
        compare(store.view, "changingPicture")
        compare(store.busyWords, "Changing the picture…")
    }

    function test_row_R4_another_picture() {
        make()
        playNow()
        verify(sb.runOutOfReconnects())
        verify(sb.toAnotherPicture())
        compare(store.view, "anotherPicture")
        compare(store.busyWords, "Trying another picture…")
    }

    function test_row_R5_step_words_kept_while_reloading() {
        make()
        playNow()
        verify(sb.breakDown())
        verify(sb.reconnectFires())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(sb.state, "loading")
        compare(store.view, "connecting")
        compare(store.panel.sentence, "Trying again now…")
        compare(store.panel.buttons[0].enabled, false)
        compare(store.panel.buttons[1].enabled, true)
        verify(sb.fileLoaded())
        compare(store.view, "watching")
        compare(store.step, "")
    }

    function test_row_W1_W2_starting_until_first_picture() {
        make()
        store.begin()
        compare(sb.state, "creating_session")
        compare(store.view, "starting")
        compare(store.busyWords, "Starting…")
        verify(sb.answerCreate({}))
        compare(sb.state, "loading")
        compare(store.view, "starting")
        // A stall before the first picture is still starting.
        mpv.set("paused-for-cache", true)
        store.sample()
        compare(store.pictureSeen, false)
        compare(store.view, "starting")
        mpv.set("paused-for-cache", false)
        mpv.set("vo-configured", true)
        store.sample()
        compare(store.pictureSeen, true)
        compare(store.view, "watching")
    }

    function test_row_W3_stall_disc_only_after_600() {
        make()
        playNow()
        mpv.set("paused-for-cache", true)
        store.sample()
        compare(sb.state, "buffering")
        compare(store.view, "watching")
        compare(store.stallShown, false)
        compare(store.stallTimer.interval, 600)
        verify(store.stallTimer.running)
        store.stallTimer.triggered()
        compare(store.stallShown, true)
        compare(store.busyWords, "")
        mpv.set("paused-for-cache", false)
        mpv.advance(1)
        store.sample()
        compare(sb.state, "playing")
        compare(store.stallShown, false)
        verify(!store.stallTimer.running)
    }

    function test_row_W4_watching() {
        make()
        playNow()
        verify(sb.breakDown())
        compare(store.step, "connecting")
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        compare(sb.state, "playing")
        compare(store.view, "watching")
        compare(store.step, "")
        compare(store.manualSwitch, false)
    }

    // ---- the person's acts ----

    function test_try_now_only_while_waiting() {
        make()
        playNow()
        store.tryNow()
        compare(sb.callsOf("retryRecoveryNow").length, 0)
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        store.tryNow()
        compare(sb.callsOf("retryRecoveryNow").length, 1)
        compare(sb.state, "loading")
        compare(store.view, "connecting")
        store.tryNow()
        compare(sb.callsOf("retryRecoveryNow").length, 1)
    }

    function test_stop_trying_cancels_or_leaves() {
        make()
        playNow()
        store.stopTrying()
        compare(sb.callsOf("cancelRecovery").length + sb.callsOf("routeExited").length, 0)
        compare(store.stoppedByYou, false)
        verify(sb.breakDown())
        verify(sb.reconnectFires())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(sb.state, "loading")
        store.stopTrying()
        compare(sb.callsOf("cancelRecovery").length, 0)
        compare(sb.callsOf("routeExited").length, 1)
        compare(store.view, "stopped")
        store.stopTrying()
        compare(sb.callsOf("routeExited").length, 1)
    }

    function test_try_again_only_where_live_text_says() {
        make()
        store.begin()
        verify(sb.failCreate("LIVE_CAPABILITY_REQUIRED", "No.", false))
        compare(store.view, "failed")
        compare(store.panel.sentence, "You can't watch Live TV on this server.")
        compare(buttonTexts(store.panel), ["Back"])
        store.tryAgain()
        compare(sb.callsOf("start").length, 1)
        store.startOwn()
        verify(sb.failCreate("LIVE_RELAY_CAPACITY", "Busy.", false))
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        store.tryAgain()
        compare(sb.callsOf("start").length, 3)
        compare(store.view, "starting")
    }

    // A picture that has run out or cannot play fails again with the same picture: the failure
    // panel offers the programme and Back, never "Try again", and a press of it starts nothing.
    function test_a_stream_failure_offers_the_programme_not_try_again_data() {
        return [
            { tag: "run out, at the start", code: "LIVE_STREAM_EXPIRED", road: "create" },
            { tag: "cannot play, at the start", code: "LIVE_STREAM_UNAVAILABLE", road: "create" },
            { tag: "run out, at a heartbeat", code: "LIVE_STREAM_EXPIRED", road: "heartbeat" },
            { tag: "cannot play, at a heartbeat", code: "LIVE_STREAM_UNAVAILABLE", road: "heartbeat" }
        ]
    }
    function test_a_stream_failure_offers_the_programme_not_try_again(data) {
        make()
        if (data.road === "create") {
            store.begin()
            verify(sb.failCreate(data.code, "The stream key expired.", false))
        } else {
            playNow()
            verify(sb.failHeartbeat(data.code, "The stream key expired.", false))
        }
        compare(sb.state, "failed")
        compare(store.view, "failed")
        compare(store.panel.tone, "red")
        compare(buttonTexts(store.panel), ["Open the programme", "Back"])
        compare(store.panel.buttons[0].id, "openProgramme")
        compare(store.panel.buttons[0].primary, true)
        var starts = sb.callsOf("start").length
        store.tryAgain()
        compare(sb.callsOf("start").length, starts, "no new start with the same picture")
        compare(store.view, "failed")
    }

    function test_transient_idle_inside_a_failure_is_never_acted_on() {
        make()
        store.begin()
        var seen = []
        store.viewChanged.connect(function() {
            seen.push(store.view)
            Qt.callLater(function() { testCase.noted = testCase.noted.concat([store.view]) })
        })
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        compare(sb.callsOf("start").length, 1)
        compare(seen.indexOf("stopped"), -1, "the controller's passing idle inside its failure is never shown")
        wait(0)
        tryVerify(function() { return testCase.noted.length > 0 })
        for (var i = 0; i < noted.length; ++i) {
            compare(noted[i], "failed")
        }
    }

    function test_cancelled_heartbeat_then_sign_in_change_reads_sign_in_changed() {
        make()
        playNow()
        // The heartbeat the answer sent is still out when the sign-in changes.
        compare(sb.requestsOf("heartbeat", "out").length, 1)
        var seen = []
        store.viewChanged.connect(function() { seen.push(store.view) })
        sb.contextChanged({ road: "authContextInvalidated", cancelledFirst: true })
        compare(seen.indexOf("failed"), -1)
        compare(store.view, "signInChanged")
    }

    function test_stale_error_code_never_shown_over_a_playing_picture() {
        make()
        playNow()
        sb.refuseTrack()
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST")
        compare(store.failure.code, "")
        compare(store.view, "watching")
        // and after "Stop trying" it does not turn the stopped panel into a failure.
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        store.stopTrying()
        compare(sb.state, "unavailable")
        compare(store.view, "stopped")
    }

    function test_technical_details_keep_their_values_after_a_failure() {
        make()
        playNow()
        var id = sb.sessionId
        compare(labels(store.techRows), ["Picture", "How it reaches you", "VPN", "Playback number"])
        compare(store.techRows[0].value, "Main feed, 1080p")
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on is restarting.", true))
        compare(sb.state, "failed")
        compare(sb.sessionId, "")
        compare(store.view, "failed")
        compare(labels(store.techRows), ["Picture", "What happened", "The server's words", "How it reached you", "VPN",
                                         "Playback number"])
        compare(store.techRows[0].value, "Main feed, 1080p")
        compare(store.techRows[1].code, "LIVE_PROVIDER_UNAVAILABLE")
        compare(store.techRows[2].code, "The add-on is restarting.")
        compare(store.techRows[3].code, "server_relay")
        compare(store.techRows[4].code, "server_default")
        compare(store.techRows[5].code, id)
        compare(store.panel.details.length, 6)
        // With only the controller's own sentence, no "The server's words".
        store.tryAgain()
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "", true))
        compare(labels(store.techRows), ["Picture", "What happened", "How it reached you", "VPN", "Playback number"])
        verify(store.technicalText().indexOf("Playback number: ") >= 0)
    }

    function test_held_copy_emptied_by_a_new_start() {
        make()
        playNow()
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        verify(store.held.sessionId !== "")
        store.tryAgain()
        compare(store.held.sessionId, "")
        compare(store.held.sourceLabel, "")
        compare(store.techRows.length, 0)
        compare(store.pictureRows.count, 0)
    }

    // The menu names a track's language as the film player does, from mpv's language or, when mpv
    // gives none, the stream's own; "und" and a code the app cannot name are never shown. What the
    // controller is told of the tracks does not change.
    function test_the_menu_names_a_track_language() {
        make()
        playNow()
        mpv.set("track-list", [{ id: 1, type: "audio", selected: true, metadata: { language: "und" } },
                               { id: 2, type: "audio", selected: false, metadata: { language: "eng" } },
                               { id: 3, type: "audio", selected: false, lang: "qqx" },
                               { id: 4, type: "sub", selected: false, lang: "fr" }])
        store.sample()
        compare(store.audioRows.count, 3)
        compare(store.audioRows.get(0).words, "Track 1")
        compare(store.audioRows.get(1).words, "English")
        compare(store.audioRows.get(2).words, "Track 3")
        compare(store.subtitleRows.get(1).words, "French")
        var told = sb.audioTracks
        compare(told[1].language === undefined ? "" : told[1].language, "", "the controller is told mpv's own language")
    }

    function test_a_heartbeat_rebuilds_no_row_of_the_menu() {
        make()
        playNow()
        mpv.set("track-list", tracks())
        store.sample()
        compare(store.audioRows.count, 2)
        compare(store.subtitleRows.count, 2)
        compare(store.pictureRows.count, 2)
        compare(store.subtitleRows.get(0).words, "Off")
        compare(store.pictureRows.get(0).words, "Main feed · 1080p")
        compare(store.pictureRows.get(0).chosen, true)
        var spies = []
        var models = [store.audioRows, store.subtitleRows, store.pictureRows]
        var names = ["modelReset", "rowsInserted", "rowsRemoved", "dataChanged"]
        for (var m = 0; m < models.length; ++m) {
            for (var n = 0; n < names.length; ++n) {
                spies.push(spyOn(models[m], names[n]))
            }
        }
        var keys = [sb.availableSources[0].sourceKey, sb.availableSources[1].sourceKey]
        verify(sb.heartbeatAnswer({}))
        verify(sb.availableSources[0].sourceKey !== keys[0])
        for (var i = 0; i < 10; ++i) {
            mpv.advance(0.5)
            store.sample()
        }
        for (var s = 0; s < spies.length; ++s) {
            compare(spies[s].count, 0, spies[s].signalName + " " + s)
        }
        compare(store.showAudio, true)
        compare(store.showSubtitles, true)
        compare(store.showPictures, true)
        compare(store.hasChoice, true)
    }

    function test_choosing_a_picture_sends_the_newest_key() {
        make()
        playNow()
        verify(sb.heartbeatAnswer({}))
        var newest = sb.availableSources[1].sourceKey
        store.choosePicture(1)
        compare(sb.callsOf("switchSource").length, 1)
        compare(sb.callsOf("switchSource")[0].args[0], newest)
        compare(store.manualSwitch, true)
        compare(sb.errorCode, "")
    }

    function test_choosing_the_picture_playing_sends_nothing() {
        make()
        playNow()
        store.choosePicture(0)
        store.choosePicture(7)
        compare(sb.callsOf("switchSource").length, 0)
        compare(sb.errorCode, "")
        compare(store.manualSwitch, false)
    }

    function test_one_move_is_sent_for_one_drag() {
        make()
        playNow({ seekable: true, windowSeconds: 300 })
        mpv.set("demuxer-cache-time", 100)
        mpv.play(60)
        store.sample()
        compare(store.rewind, true)
        compare(store.behind, 40)
        compare(store.scrubPosition, 260)
        var asked = sb.callsOf("seekDeltaForWindowPosition").length
        store.seekToWindow(200)
        compare(sb.callsOf("seekDeltaForWindowPosition").length, asked + 1)
        compare(mpv.commands("seek"), [["seek", -60, "relative", "exact"]])
        compare(store.scrubTarget, 200)
        verify(store.targetTimer.running)
        compare(store.targetTimer.interval, 3000)
        // The handle stays where it was let go until a sample agrees.
        mpv.set("demuxer-cache-time", 100)
        mpv.play(1)
        store.sample()
        compare(store.scrubPosition, 201)
        compare(store.scrubTarget, -1)
        // Left and Right: one move each.
        store.stepBy(-10)
        compare(mpv.commands("seek").length, 2)
        // A stream without a window moves nothing.
        store.startOwn()
        verify(sb.answerCreate({}))
        store.seekToWindow(100)
        compare(mpv.commands("seek").length, 2)
    }

    // Every move is reckoned from the place last asked for while a move is on its way, not from
    // the last sample: Left, Left, Right and a let-go of the handle, with no sample between, move
    // the picture exactly to where the handle was let go.
    function test_moves_reckoned_from_the_place_asked_for() {
        make()
        playNow({ seekable: true, windowSeconds: 300 })
        mpv.set("demuxer-cache-time", 100)
        mpv.play(60)
        store.sample()
        compare(store.scrubPosition, 260)
        store.stepBy(-10)
        store.stepBy(-10)
        store.stepBy(10)
        compare(store.scrubTarget, 250)
        store.seekToWindow(200)
        var moves = mpv.commands("seek")
        compare(moves.map(function(move) { return move[1] }), [-10, -10, 10, -50])
        var sum = moves.reduce(function(total, move) { return total + move[1] }, 0)
        compare(sum, 200 - 260)
        compare(store.scrubTarget, 200)
        // A move to where the handle already is sends nothing and keeps the handle there.
        store.seekToWindow(200)
        compare(mpv.commands("seek").length, 4)
        compare(store.scrubTarget, 200)
        // A sample that shows the picture there (100 s behind) lets the handle go.
        mpv.play(0)
        store.sample()
        compare(store.scrubPosition, 200)
        compare(store.scrubTarget, -1)
    }

    // A sample that still shows the old place, close as it is to a small move asked for, does not
    // let the handle go; the next move is reckoned from the place asked for.
    function test_a_small_move_is_not_taken_as_done_by_the_old_place() {
        make()
        playNow({ seekable: true, windowSeconds: 300 })
        mpv.set("demuxer-cache-time", 100)
        mpv.play(60)
        store.sample()
        compare(store.scrubPosition, 260)
        store.seekToWindow(259)
        compare(store.scrubTarget, 259)
        store.sample()
        compare(store.scrubPosition, 260)
        compare(store.scrubTarget, 259, "the picture is not there yet")
        store.stepBy(-10)
        var moves = mpv.commands("seek").map(function(move) { return move[1] })
        compare(moves, [-1, -10])
        compare(store.scrubTarget, 249)
    }

    function test_back_to_live_command() {
        make()
        playNow({ seekable: true, windowSeconds: 300 })
        mpv.set("demuxer-cache-time", 100)
        mpv.play(40)
        store.sample()
        compare(store.atLive, false)
        store.goLive()
        compare(mpv.commands("seek"), [["seek", 100, "absolute-percent", "exact"]])
        compare(mpv.lastSet("pause"), false)
        compare(store.scrubTarget, -1)
    }

    function test_pause_only_where_the_stream_can_pause() {
        make()
        playNow()
        compare(store.pausable, false)
        compare(store.atLive, true)
        store.togglePause()
        store.goLive()
        compare(mpv.sets("pause").length, 0)
        compare(mpv.commands("seek").length, 0)
        store.startOwn()
        verify(sb.answerCreate({ seekable: true, windowSeconds: 120 }))
        verify(sb.fileLoaded())
        compare(store.pausable, true)
        store.togglePause()
        compare(mpv.lastSet("pause"), true)
    }

    function test_volume_is_the_kept_one() {
        sessionManager.playbackVolume = 40
        sessionManager.playbackMuted = true
        make()
        store.begin()
        compare(mpv.sets("volume"), [40])
        compare(mpv.sets("mute"), [true])
        verify(sb.answerCreate({}))
        compare(mpv.sets("volume"), [40, 40])
        compare(mpv.sets("mute"), [true, true])
        store.setVolume(55.4)
        compare(sessionManager.playbackVolume, 55)
        compare(sessionManager.playbackMuted, false)
        compare(mpv.lastSet("volume"), 55)
        compare(mpv.lastSet("mute"), false)
        store.toggleMute()
        compare(store.muted, true)
        compare(mpv.lastSet("mute"), true)
        store.setVolume(140)
        compare(store.volume, 100)
    }

    function test_feed_sends_todays_nine_keys_and_never_error_or_eof() {
        make()
        playNow()
        mpv.set("eof-reached", true)
        mpv.set("track-list", tracks())
        store.sample()
        var sent = sb.callsOf("observeMpv")
        var last = sent[sent.length - 1].args[0]
        compare(Object.keys(last).sort(), ["audioTrackId", "audioTracks", "coreIdle", "distanceFromLiveEdgeSeconds",
                                           "paused", "pausedForCache", "playbackPositionSeconds", "subtitleTrackId",
                                           "subtitleTracks"])
        compare(last.audioTracks.length, 2)
        compare(last.audioTracks[0].label, "EN / Main")
        compare(last.audioTracks[0].id, "1")
        compare(last.audioTracks[0].selected, true)
        compare(last.subtitleTracks[0].label, "EN")
        compare(store.sampleTimer.interval, 500)
        verify(store.sampleTimer.running)
        verify(store.sampleTimer.repeat)
    }

    function test_remembered_tracks_once_per_load() {
        make()
        playNow({ trackPreferences: { audio: { trackId: "2", language: "fr", title: "" },
                                      subtitle: { trackId: "no", language: "", title: "" } } })
        mpv.set("track-list", tracks())
        store.sample()
        compare(mpv.sets("aid"), ["2"])
        compare(mpv.sets("sid"), ["no"])
        compare(sb.callsOf("selectTrack").length, 2)
        store.sample()
        compare(mpv.sets("aid"), ["2"])
        compare(sb.callsOf("selectTrack").length, 2)
        // A new load applies them once more.
        verify(sb.breakDown())
        verify(sb.reconnectFires())
        mpv.set("track-list", tracks())
        mpv.play(2)
        store.sample()
        compare(mpv.sets("aid"), ["2", "2"])
        compare(sb.callsOf("selectTrack").length, 4)
    }

    function test_choosing_tracks() {
        make()
        playNow()
        mpv.set("track-list", tracks())
        store.sample()
        store.chooseAudio(1)
        compare(mpv.lastSet("aid"), "2")
        compare(sb.callsOf("selectTrack")[0].args, ["audio", "2"])
        store.chooseSubtitle(0)
        compare(mpv.lastSet("sid"), "no")
        compare(sb.callsOf("selectTrack")[1].args, ["subtitle", "no"])
        compare(sb.errorCode, "")
    }

    function test_leave_ends_the_playback_once() {
        make()
        playNow()
        store.leave()
        store.leave()
        compare(store.hasLeft, true)
        store.destroy()
        wait(0)
        compare(sb.callsOf("routeExited").length, 1)
        compare(sb.callsOf("stop").length, 0)
    }

    function test_destroyed_while_starting_ends_once() {
        make()
        store.begin()
        compare(sb.requestsOf("create", "out").length, 1)
        store.destroy()
        wait(0)
        compare(sb.callsOf("routeExited").length, 1)
        compare(sb.callsOf("stop").length, 0)
        compare(sb.requestsOf("create", "cancelled").length, 1)
    }

    function test_closing_what_is_open_never_ends_a_playback() {
        make()
        playNow()
        store.menuClosed()
        store.returned()
        store.tryNow()
        store.tryAgain()
        store.togglePause()
        compare(sb.callsOf("routeExited").length, 0)
        compare(sb.callsOf("stop").length, 0)
        compare(sb.callsOf("cancelRecovery").length, 0)
        compare(store.view, "watching")
    }

    function test_technical_rows_not_replaced_when_unchanged() {
        make()
        playNow()
        var told = spyOn(store, "techRowsChanged")
        verify(sb.heartbeatAnswer({}))
        verify(sb.heartbeatAnswer({ sameKeys: true }))
        for (var i = 0; i < 5; ++i) {
            mpv.advance(0.5)
            store.sample()
        }
        // A stall's reconnect changes the view: the rows are worked out again and are the same.
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(store.view, "connecting")
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        compare(told.count, 0)
        verify(sb.heartbeatAnswer({ pictures: [{ label: "Main feed", quality: "720p" }, { label: "Backup feed", quality: "720p" }] }))
        compare(told.count, 1)
    }

    function test_never_reads_recovering_or_status_text() {
        make()
        playNow()
        sb.inner.recoveringTold = true
        sb.inner.statusTold = "Reconnecting"
        mpv.advance(1)
        store.sample()
        compare(sb.recovering, true)
        compare(store.view, "watching")
        compare(store.busyWords, "")
    }

    function test_account_retry_once_per_set_up_after_1500() {
        make()
        var connected = spyOn(store, "accountConnected")
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        store.connectAccount()
        compare(store.accountRetryTimer.interval, 1500)
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
        compare(connected.count, 1)
        verify(store.accountRetryTimer.running)
        compare(sb.callsOf("start").length, 1)
        store.accountRetryTimer.triggered()
        compare(sb.callsOf("start").length, 2)
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
        compare(connected.count, 1)
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-2")
        compare(connected.count, 2)
        // A press that finds the player gone, or no longer waiting for the account, starts nothing.
        store.leave()
        store.accountRetryTimer.triggered()
        compare(sb.callsOf("start").length, 2)
    }

    function test_account_retry_once_per_return() {
        make()
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        store.returned()
        verify(!store.accountRetryTimer.running, "nothing was asked yet")
        store.connectAccount()
        store.returned()
        verify(store.accountRetryTimer.running)
        store.accountRetryTimer.triggered()
        compare(sb.callsOf("start").length, 2)
        verify(sb.answerCreate({}))
        store.accountRetryTimer.stop()
        store.returned()
        verify(!store.accountRetryTimer.running, "the account is no longer what is wanted")
    }

    // The account connected while other pages lie over the player: the retry waits until the
    // player is on top again, and starts once when it is.
    function test_account_retry_waits_for_the_player_on_top() {
        make()
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        store.connectAccount()
        store.active = false
        apiClient.extensionAccountSetupCompleted("ext.local", "", "setup-1")
        verify(store.accountRetryTimer.running)
        store.accountRetryTimer.triggered()
        compare(sb.callsOf("start").length, 1, "nothing starts under other pages")
        compare(store.view, "account")
        store.active = true
        store.returned()
        verify(store.accountRetryTimer.running)
        store.accountRetryTimer.triggered()
        compare(sb.callsOf("start").length, 2)
    }

    function test_account_end_matched_by_the_addon_id() {
        make()
        var connected = spyOn(store, "accountConnected")
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "", false))
        apiClient.extensionAccountSetupCompleted("ext.other", "", "s1")
        compare(connected.count, 0)
        // The copy holds no instance id: the add-on's id alone decides.
        apiClient.extensionAccountSetupCompleted("ext.local", "instance-9", "s2")
        compare(connected.count, 1)
        store.provider = { providerId: addon.providerId, name: "Local Channels", extensionId: "ext.local",
                           instanceId: "instance-1", accountState: "needs_account" }
        apiClient.extensionAccountSetupCompleted("ext.local", "instance-2", "s3")
        compare(connected.count, 1)
        apiClient.extensionAccountSetupCompleted("ext.local", "instance-1", "s4")
        compare(connected.count, 2)
    }

    function test_a_refused_change_of_picture_says_so_until_the_menu_closes() {
        make()
        playNow()
        var first = sb.availableSources[0].sourceKey
        store.choosePicture(1)
        compare(store.view, "changingPicture")
        verify(sb.failRecovery("LIVE_STREAM_UNAVAILABLE", "", false))
        compare(sb.state, "refreshing")
        compare(store.pictureNote, "Couldn't change the picture.")
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        compare(store.view, "watching")
        compare(sb.selectedSourceLabel, "Main feed")
        compare(store.pictureRows.get(0).chosen, true)
        compare(store.pictureRows.get(1).chosen, false)
        compare(store.pictureNote, "Couldn't change the picture.")
        store.menuClosed()
        compare(store.pictureNote, "")
        // Emptied also by a new start.
        store.choosePicture(1)
        verify(sb.failRecovery("LIVE_STREAM_UNAVAILABLE", "", false))
        compare(store.pictureNote, "Couldn't change the picture.")
        store.startOwn()
        compare(store.pictureNote, "")
        verify(first !== "")
    }

    function test_the_top_line_follows_the_minute() {
        var end = new Date(2026, 11, 2, 19, 20).getTime()
        make({ listedEnd: end, clockMs: new Date(2026, 11, 2, 18, 0).getTime() })
        compare(store.endLine, "Until 7:20 PM")
        verify(store.minuteTimer.running)
        compare(store.minuteTimer.interval, 60000)
        store.clockMs = new Date(2026, 11, 1, 23, 0).getTime()
        compare(store.endLine, "Until 7:20 PM", "only the timer reads the clock")
        store.minuteTimer.triggered()
        compare(store.endLine, "Until Wed 7:20 PM")
        compare(store.endPassed, false)
        store.clockMs = new Date(2026, 11, 2, 19, 21).getTime()
        store.minuteTimer.triggered()
        compare(store.endPassed, true)
        store.listedEnd = null
        compare(store.endLine, "")
        compare(store.endPassed, false)
        store.active = false
        verify(!store.minuteTimer.running)
    }

    // The top line and the stopped panel's heading turn at the listed end itself, not at the next
    // minute: a one-shot timer waits for the time left and reads the clock when it comes.
    function test_the_listed_end_turns_at_the_second() {
        var at = new Date(2026, 11, 2, 21, 16, 45).getTime()
        var end = at + 15000
        make({ listedEnd: end, clockMs: at })
        // The player's clock is the test's as well: on the computer's own clock this evening is
        // long over, and a break after a programme's end is not tried again.
        sb.nowMs = at
        verify(!store.endTimer.running, "nothing waits before the playback begins")
        playNow()
        compare(store.endPassed, false)
        compare(store.endLine.indexOf("Until "), 0)
        verify(store.endTimer.running, "a timer waits for the listed end")
        compare(store.endTimer.repeat, false)
        compare(store.endTimer.interval, 15000)
        // Fired a moment early: nothing turns, and it waits for the rest.
        store.clockMs = end - 2000
        compare(store.endTimer.interval, 2000, "the clock given anew starts it again")
        store.endTimer.triggered()
        compare(store.endPassed, false)
        verify(store.endTimer.running)
        // The listed end itself: both turn, with no minute's timer.
        store.clockMs = end
        store.endTimer.triggered()
        compare(store.endPassed, true)
        compare(store.endLine, "")
        verify(!store.endTimer.running)
        // A stop now is headed as the programme's end.
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(store.view, "stopped")
        compare(store.panel.heading, "This programme has ended")

        // The listed end given anew starts it again; an end too far for a timer needs none.
        make({ listedEnd: at + 60000, clockMs: at })
        sb.nowMs = at
        playNow()
        compare(store.endTimer.interval, 60000)
        store.listedEnd = at + 30000
        compare(store.endTimer.interval, 30000)
        verify(store.endTimer.running)
        store.listedEnd = at + 30 * 24 * 3600 * 1000
        verify(!store.endTimer.running, "no timer for an end weeks away")
        store.listedEnd = at + 30000
        verify(store.endTimer.running)
        store.leave()
        verify(!store.endTimer.running, "stopped when the page leaves")
        store.clockMs = at + 1000
        verify(!store.endTimer.running)

        // A replay and a channel with no times wait for nothing.
        make({ listedEnd: at - 60000, clockMs: at })
        playNow()
        verify(!store.endTimer.running)
        store.listedEnd = at + 60000
        verify(!store.endTimer.running, "a replay keeps no end")
        make({ listedEnd: null, clockMs: at })
        playNow()
        verify(!store.endTimer.running)
    }

    // Every value the view takes, in order.
    Component {
        id: trailMaker
        Connections {
            property var seen: []
            function onViewChanged() { seen = seen.concat([target.view]) }
        }
    }
    function trailOn(target) {
        return createTemporaryObject(trailMaker, testCase, { target: target })
    }

    // A panel the controller closes under, with no act of the person, stays as it is, and "Try
    // again" answered by the same failure goes from starting to the panel: the view never shows
    // "stopped" on those roads, not for a moment. The stopped panel still comes at once, once,
    // where it is right.
    function test_the_view_never_passes_through_stopped_under_a_panel() {
        // A failure, then a change of rights.
        make()
        store.begin()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        compare(store.view, "failed")
        var trail = trailOn(store)
        sb.contextChanged({ road: "authContextInvalidated" })
        compare(sb.state, "idle")
        compare(trail.seen.indexOf("stopped"), -1, "failure: " + JSON.stringify(trail.seen))
        compare(store.view, "failed")
        // "Try again" answered by the same failure.
        trail.seen = []
        store.tryAgain()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        compare(trail.seen.indexOf("stopped"), -1, "try again: " + JSON.stringify(trail.seen))
        compare(trail.seen, ["starting", "failed"])

        // The account panel, then a change of rights.
        make()
        store.begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect it.", false))
        compare(store.view, "account")
        trail = trailOn(store)
        sb.contextChanged({ road: "authContextInvalidated" })
        compare(sb.state, "idle")
        compare(trail.seen.indexOf("stopped"), -1, "account: " + JSON.stringify(trail.seen))
        compare(store.view, "account")

        // A failure while watching goes straight to its panel.
        make()
        playNow()
        trail = trailOn(store)
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "Down.", true))
        compare(trail.seen, ["failed"])

        // "Stop trying": the stopped panel, once.
        make()
        playNow()
        verify(sb.breakDown())
        store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
        compare(store.view, "connecting")
        trail = trailOn(store)
        store.stopTrying()
        compare(trail.seen, ["stopped"])
        // Trying ran out: the stopped panel, once.
        make()
        playNow()
        verify(sb.runOutOfReconnects())
        trail = trailOn(store)
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(trail.seen.filter(function(v) { return v === "stopped" }).length, 1, JSON.stringify(trail.seen))
        compare(store.view, "stopped")
        // An idle that follows a held playback: the stopped panel at once.
        make()
        playNow()
        trail = trailOn(store)
        sb.routeExited()
        compare(trail.seen, ["stopped"])
    }

    // ---- a refusal told inside the call that sends ----
    //
    // The Live client can refuse a request inside the call that sends it (a full line of requests
    // waiting for a renewed sign-in, or a server address it cannot use). The controller hears it
    // before that call returns, as the stand-in does with refuseInside, and the store shows what
    // it shows for the same refusal told one turn later: the same views on the way, view, panel,
    // words and buttons, and nothing left busy. One test for each call of the store's that sends.

    readonly property var queueFull: ({ code: "LIVE_CLIENT_AUTH_QUEUE_FULL",
                                        message: "Too many Live requests are waiting for authentication.",
                                        retryable: true })

    // What the person meets now, and what the store keeps for it.
    function shownNow() {
        return { view: store.view, panel: JSON.stringify(store.panel), busyWords: store.busyWords,
                 shownFailure: JSON.stringify(store.shownFailure), techRows: JSON.stringify(store.techRows),
                 pictureNote: store.pictureNote, ownChangeShown: store.ownChangeShown, step: store.step,
                 manualSwitch: store.manualSwitch, stallShown: store.stallShown, stoppedByYou: store.stoppedByYou,
                 controllerState: sb.state, errorCode: sb.errorCode, closedReason: sb.closedReason }
    }
    function nothingBusy(label) {
        compare(store.inStart, false, label)
        compare(store.busyWords, "", label)
        compare(store.stallShown, false, label)
        verify(!store.sampleTimer.running, label + ": the sample's timer")
        verify(!store.stallTimer.running, label + ": the stall's timer")
        verify(!store.quietTimer.running, label + ": the quiet timer")
        compare(sb.recoveringNow(), false, label)
        compare(sb.requests.filter(function(request) {
            return request.status === "out" && request.kind !== "end"
        }).length, 0, label + ": nothing is left out")
    }
    // `prepare`, then the refusal told one turn later (`later`), on one store; `prepare`, then
    // the same refusal told inside the call (`inside`), on another; both compared, the second
    // left in place for the test. Returns the views the second passed through.
    function bothRoads(prepare, inside, later, refusal) {
        var given = refusal || queueFull
        make()
        prepare()
        var trail = trailOn(store)
        later()
        var told = shownNow()
        told.trail = trail.seen.slice()
        nothingBusy("told later")

        make()
        prepare()
        trail = trailOn(store)
        sb.refuseInside = given
        inside()
        var seen = shownNow()
        seen.trail = trail.seen.slice()
        verify(sb.requests.some(function(request) { return request.inside === true }), "refused inside the call")
        compare(JSON.stringify(seen), JSON.stringify(told), "the same as told one turn later")
        nothingBusy("told inside")
        compare(seen.trail.indexOf("stopped"), -1, JSON.stringify(seen.trail))
        compare(sb.callsOf("routeExited").length, 0, "the store ends nothing by itself")
        return seen.trail
    }
    // After the failure: the store's look at the stream sends no track choice and leaves the
    // failure's code as it is.
    function sampleChangesNothing() {
        var choices = sb.callsOf("selectTrack").length
        var code = sb.errorCode
        var view = store.view
        mpv.set("track-list", tracks())
        store.sample()
        compare(sb.callsOf("selectTrack").length, choices, "no track choice")
        compare(sb.errorCode, code)
        compare(store.view, view)
    }
    // "Try again", the line free again: a new playback that plays.
    function tryAgainPlays() {
        sb.refuseInside = null
        var starts = sb.callsOf("start").length
        store.tryAgain()
        compare(sb.callsOf("start").length, starts + 1)
        compare(sb.state, "creating_session")
        compare(store.view, "starting")
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        sampleMoving(1)
        compare(store.view, "watching")
    }

    // The start (also "Try again" and the account's retry, which start the same way).
    function test_a_start_refused_inside_the_call_ends_as_one_told_later_data() {
        return [
            { tag: "the line is full", refusal: queueFull, sentence: "Elixir is busy renewing your sign-in. Try again in a moment.",
              buttons: ["Try again", "Back"] },
            { tag: "a server address it cannot use",
              refusal: { code: "LIVE_CLIENT_BASE_URL_INVALID", message: "The server URL is invalid.", retryable: false },
              sentence: "The server's address isn't one Elixir can use.", buttons: ["Back"] }
        ]
    }
    function test_a_start_refused_inside_the_call_ends_as_one_told_later(data) {
        var refusal = data.refusal
        var trail = bothRoads(function() {},
                              function() { store.begin() },
                              function() { store.begin(); verify(sb.failCreate(refusal.code, refusal.message, refusal.retryable)) },
                              refusal)
        compare(trail, ["failed"])
        compare(store.view, "failed")
        compare(sb.state, "failed")
        compare(store.shownFailure.code, refusal.code)
        compare(store.panel.sentence, data.sentence)
        compare(buttonTexts(store.panel), data.buttons)
        compare(sb.requestsOf("end").length, 0, "no playback was made, so no end")
        verify(!("liveClient" in store), "the store hears the controller alone")
        if (!refusal.retryable) {
            store.tryAgain()
            compare(sb.callsOf("start").length, 1, "nothing to try again")
            return
        }
        // "Try again" refused the same way passes as the same refusal told later does.
        var again = trailOn(store)
        store.tryAgain()
        compare(again.seen, ["starting", "failed"])
        var inside = store
        make()
        store.begin()
        verify(sb.failCreate(refusal.code, refusal.message, true))
        var later = trailOn(store)
        store.tryAgain()
        verify(sb.failCreate(refusal.code, refusal.message, true))
        compare(later.seen, again.seen)
        compare(JSON.stringify(inside.panel), JSON.stringify(store.panel))
    }
    function test_a_start_refused_inside_the_call_then_try_again_plays() {
        make()
        sb.refuseInside = queueFull
        store.begin()
        compare(store.view, "failed")
        sampleChangesNothing()
        tryAgainPlays()
    }

    // A track choice sends a heartbeat: refused inside the call, the playback ends "failed".
    function test_a_track_choice_refused_inside_the_call_ends_as_one_told_later() {
        var trail = bothRoads(function() {
                                  playNow()
                                  verify(sb.heartbeatAnswer({}))
                                  mpv.set("track-list", tracks())
                                  store.sample()
                              },
                              function() { store.chooseAudio(1) },
                              function() {
                                  store.chooseAudio(1)
                                  verify(sb.failHeartbeat(queueFull.code, queueFull.message, true))
                              })
        compare(trail, ["failed"])
        compare(sb.state, "failed")
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        // The stand-in sends the end that follows the failure. The real app keeps that end and
        // does not send it for as long as the line of requests is full. Nothing the store hears
        // differs between the two.
        compare(sb.requestsOf("end").length, 1, "the playback's end is sent")
        compare(mpv.commands("stop").length, 1)
        sampleChangesNothing()
        tryAgainPlays()
    }

    // The store's own look at the stream chooses the track the server remembers, once per load:
    // that choice refused inside the call ends "failed", and the look sends no other choice.
    function test_a_remembered_track_refused_inside_the_look_ends_as_one_told_later() {
        var trail = bothRoads(function() {
                                  playNow({ trackPreferences: { audio: { trackId: "2", language: "fr", title: "" } } })
                                  verify(sb.heartbeatAnswer({}))
                                  mpv.set("track-list", tracks())
                              },
                              function() { store.sample() },
                              function() {
                                  store.sample()
                                  verify(sb.failHeartbeat(queueFull.code, queueFull.message, true))
                              })
        compare(trail, ["failed"])
        compare(sb.callsOf("selectTrack").length, 1)
        compare(sb.callsOf("selectTrack")[0].args, ["audio", "2"])
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        sampleChangesNothing()
        tryAgainPlays()
    }

    // Two remembered tracks, an audio one and a subtitle one: the audio choice's heartbeat is
    // refused inside the store's own look. No subtitle choice is then made against the emptied
    // playback, so the failure keeps its own code and the panel is that of the same refusal told
    // later.
    function test_a_second_remembered_track_after_a_refusal_inside_the_look_changes_nothing() {
        var trail = bothRoads(function() {
                                  playNow({ trackPreferences: {
                                      audio: { trackId: "2", language: "fr", title: "" },
                                      subtitle: { trackId: "3", language: "en", title: "" } } })
                                  verify(sb.heartbeatAnswer({}))
                                  mpv.set("track-list", tracks())
                              },
                              function() { store.sample() },
                              function() {
                                  store.sample()
                                  verify(sb.failHeartbeat(queueFull.code, queueFull.message, true))
                              })
        compare(trail, ["failed"])
        compare(sb.callsOf("selectTrack").length, 1, "no second choice after the refusal")
        compare(sb.callsOf("selectTrack")[0].args, ["audio", "2"])
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(store.shownFailure.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(store.panel.sentence, "Elixir is busy renewing your sign-in. Try again in a moment.")
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        sampleChangesNothing()
    }

    // The person's change of picture: the move refused inside its call, then the replayed start
    // inside its own. The views pass as for the same refusal told later, the note says the
    // picture could not be changed, and the playback ends on the failed panel.
    function test_a_change_of_picture_refused_inside_the_call_ends_as_one_told_later() {
        var trail = bothRoads(function() {
                                  playNow()
                                  verify(sb.heartbeatAnswer({}))
                              },
                              function() { store.choosePicture(1) },
                              function() {
                                  store.choosePicture(1)
                                  verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                                  verify(sb.failCreate(queueFull.code, queueFull.message, true))
                              })
        compare(trail, ["changingPicture", "pickingUp", "failed"])
        compare(sb.state, "unavailable")
        compare(store.view, "failed")
        compare(store.pictureNote, "Couldn't change the picture.")
        compare(store.ownChangeShown, false)
        compare(store.manualSwitch, false)
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        sampleChangesNothing()
        tryAgainPlays()
    }

    // "Try now": the reload's heartbeat refused inside the call ends "failed".
    function test_try_now_refused_inside_the_call_ends_as_one_told_later() {
        var trail = bothRoads(function() {
                                  playNow()
                                  verify(sb.heartbeatAnswer({}))
                                  verify(sb.breakDown())
                                  store.quietTimer.triggered()   // the first try has lasted 2 s: the card shows
                                  compare(store.view, "connecting")
                              },
                              function() { store.tryNow() },
                              function() {
                                  store.tryNow()
                                  verify(sb.failHeartbeat(queueFull.code, queueFull.message, true))
                              })
        compare(trail, ["failed"])
        compare(sb.callsOf("retryRecoveryNow").length, 1)
        compare(sb.state, "failed")
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        sampleChangesNothing()
        tryAgainPlays()
    }

    // The player's own tries, once the reconnects have run out: a renewal, or a move to another
    // picture once a renewal was tried, refused inside its call, and the read after it inside its
    // own: the failed panel, where it stuck on the disc before.
    function test_the_players_own_try_refused_inside_its_call_ends_as_one_told_later_data() {
        return [
            { tag: "a renewal", renewed: false, trail: ["pickingUp", "failed"] },
            { tag: "another picture", renewed: true, trail: ["anotherPicture", "failed"] }
        ]
    }
    function test_the_players_own_try_refused_inside_its_call_ends_as_one_told_later(data) {
        var trail = bothRoads(function() {
                                  playNow()
                                  verify(sb.heartbeatAnswer({}))
                                  for (var i = 0; i < 5; ++i) {
                                      verify(sb.breakDown())
                                      verify(sb.reconnectFires())
                                      verify(sb.fileLoaded())
                                  }
                                  if (data.renewed) {
                                      verify(sb.breakDown())
                                      verify(sb.answerRefresh({}))
                                      verify(sb.fileLoaded())
                                  }
                                  sampleMoving(2)
                                  compare(store.view, "watching")
                              },
                              function() { verify(sb.breakDown()) },
                              function() {
                                  verify(sb.breakDown())
                                  verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                                  verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                              })
        compare(trail, data.trail)
        compare(sb.state, "unavailable")
        compare(store.view, "failed")
        compare(buttonTexts(store.panel), ["Try again", "Back"])
        sampleChangesNothing()
        tryAgainPlays()
    }
}
