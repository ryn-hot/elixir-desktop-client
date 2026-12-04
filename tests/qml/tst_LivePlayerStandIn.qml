import QtQuick
import QtTest
import "support" as Support

// The stand-in for livePlayerController (support/LivePlayerStandIn.qml), held to the ways of the
// real C++ its head lists: each test pins one, so that the stand-in made kinder later fails here
// by itself. The surface is support/MpvDouble.qml as it is.
TestCase {
    id: testCase
    name: "LivePlayerStandIn"

    Component { id: standInMaker; Support.LivePlayerStandIn {} }
    Component { id: mpvMaker; Support.MpvDouble {} }
    // A binding on the stand-in's face, as a store would hold one.
    Component {
        id: watcherMaker
        QtObject {
            property var controller: null
            readonly property bool recoveringSeen: controller ? controller.recovering : false
            readonly property string statusSeen: controller ? controller.statusText : ""
            // A binding on the failure's message alone, and every pair of code and message a
            // binding on both was ever evaluated with.
            property int messageEvaluations: 0
            readonly property var messageSeen: ({ message: controller ? controller.failureMessage : "" })
            onMessageSeenChanged: messageEvaluations += 1
            property var pairs: []
            readonly property var pairSeen: ({ pair: controller ? controller.errorCode + "|" + controller.failureMessage : "" })
            onPairSeenChanged: pairs = pairs.concat([pairSeen.pair])
        }
    }

    readonly property var toldSignals: ["stateChanged", "sessionChanged", "liveWindowChanged", "observationChanged",
                                        "recoveryChanged", "egressChanged", "errorChanged", "playbackCleared",
                                        "closedReasonChanged"]
    property var sb: null
    property var mpv: null
    // Every signal of the face, in order, with what the face read at that moment.
    property var record: []

    function make() {
        mpv = createTemporaryObject(mpvMaker, testCase)
        sb = createTemporaryObject(standInMaker, testCase)
        record = []
        toldSignals.forEach(function(name) {
            sb[name].connect(function() {
                testCase.record.push({ signal: name, argc: arguments.length, state: sb.state, sessionId: sb.sessionId,
                                       deliveryMode: sb.deliveryMode, errorCode: sb.errorCode,
                                       failureRetryable: sb.failureRetryable, closedReason: sb.closedReason,
                                       recovering: sb.recovering, reconnectAttempt: sb.reconnectAttempt,
                                       ends: sb.requestsOf("end").length })
            })
        })
        sb.playbackLoadRequested.connect(function(url) {
            testCase.record.push({ signal: "playbackLoadRequested", argc: arguments.length, url: String(url) })
        })
        return sb
    }
    function cleanup() {
        sb = null
        mpv = null
    }
    function names(from) {
        return record.slice(from || 0).map(function(one) { return one.signal })
    }
    function count(name) {
        return names().filter(function(one) { return one === name }).length
    }
    function begin(expectedEnd) {
        verify(sb.attachPlayer(mpv))
        sb.start("4f6c1d2a-9b7e-4c3d-8a1f-2e5b6c7d8e9f", "item-key-000000000001", "option-key-0000000001",
                 "Evening match", expectedEnd === undefined ? null : expectedEnd)
    }
    function playing(opts, expectedEnd) {
        begin(expectedEnd)
        verify(sb.answerCreate(opts || {}))
        verify(sb.fileLoaded())
        compare(sb.state, "playing")
    }
    function keysOf(list) {
        var out = []
        for (var i = 0; i < list.length; ++i) {
            out.push(list[i].sourceKey)
        }
        return out
    }
    function tracks() {
        return [{ id: "1", label: "EN / Main", language: "en", title: "Main", selected: true },
                { id: "2", label: "FR", language: "fr", title: "", selected: false }]
    }

    // (a) to (d): lists and maps come out as the C++ hands them out.
    function test_lists_are_the_cpp_kind() {
        make()
        playing({ trackPreferences: { audio: { trackId: "1", language: "en", title: "Main" } } })
        sb.observeMpv({ coreIdle: false, pausedForCache: false, paused: false, playbackPositionSeconds: 3,
                        distanceFromLiveEdgeSeconds: 2, audioTracks: tracks(), subtitleTracks: [],
                        audioTrackId: "1", subtitleTrackId: "" })
        var list = sb.availableSources
        verify(!Array.isArray(list))
        verify(list instanceof Array)
        compare(list.length, 2)
        verify(list[0] !== list[0])
        list[0].label = "Changed"
        compare(list[0].label, "Main feed")
        var pushed = true
        try { list.push({ label: "More" }) } catch (error) { pushed = false }
        verify(!pushed || list.length === 2)
        compare(list.length, 2)
        verify(!Array.isArray(sb.audioTracks))
        compare(sb.audioTracks.length, 2)
        compare(sb.audioTracks[0].label, "EN / Main")
        verify(!Array.isArray(sb.subtitleTracks))
        // A value kept from a property reads the newest answer.
        var kept = sb.availableSources
        var keptItem = kept[0]
        var keptMap = sb.preferredAudioTrack
        compare(keptMap.trackId, "1")
        verify(sb.heartbeatAnswer({ pictures: [{ label: "Other feed", quality: "720p" }, { label: "Main feed", quality: "1080p" }],
                                    trackPreferences: { audio: { trackId: "2", language: "fr", title: "" } } }))
        compare(kept[0].label, "Other feed")
        compare(keptItem.label, "Other feed")
        compare(keptMap.trackId, "2")
        compare(sb.preferredSubtitleTrack.trackId, undefined)
    }

    function test_session_changed_after_every_heartbeat_even_when_nothing_changed() {
        make()
        playing()
        var before = sb.availableSources
        var keys = keysOf(before)
        var id = sb.sessionId
        var told = count("sessionChanged")
        verify(sb.heartbeatAnswer({}))
        compare(count("sessionChanged"), told + 1)
        compare(sb.sessionId, id)
        var after = sb.availableSources
        verify(after !== before)
        var fresh = keysOf(after)
        compare(fresh.length, keys.length)
        for (var i = 0; i < fresh.length; ++i) {
            verify(fresh[i] !== keys[i], "the server seals every key anew")
        }
        compare(sb.selectedSourceKey, fresh[0])
        compare(sb.selectedSourceLabel, "Main feed")
        verify(sb.heartbeatAnswer({ sameKeys: true }))
        compare(count("sessionChanged"), told + 2)
        compare(keysOf(sb.availableSources), fresh)
        // Each answer of the heartbeat timer is one more, also with nothing new in it.
        verify(sb.heartbeatAnswer({ sameKeys: true }))
        compare(count("sessionChanged"), told + 3)
    }

    function test_observation_changed_at_every_observe() {
        make()
        sb.observeMpv({ coreIdle: false })
        compare(count("observationChanged"), 0, "nothing held: nothing is told")
        playing()
        var told = count("observationChanged")
        var same = { coreIdle: false, pausedForCache: false, paused: false, playbackPositionSeconds: 1,
                     distanceFromLiveEdgeSeconds: 0, audioTracks: [], subtitleTracks: [], audioTrackId: "", subtitleTrackId: "" }
        sb.observeMpv(same)
        sb.observeMpv(same)
        sb.observeMpv(same)
        compare(count("observationChanged"), told + 3)
        compare(sb.callsOf("observeMpv").length, 4)
    }

    function test_fail_tells_while_values_are_held_then_empties_in_order() {
        make()
        playing()
        var id = sb.sessionId
        var from = record.length
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on failed.", true))
        compare(names(from), ["errorChanged", "recoveryChanged", "playbackCleared", "egressChanged", "sessionChanged",
                              "liveWindowChanged", "observationChanged", "stateChanged", "stateChanged"])
        var seen = record.slice(from)
        compare(seen[0].sessionId, id, "the failure is told while the playback's values are held")
        compare(seen[0].deliveryMode, "server_relay")
        compare(seen[0].state, "playing")
        compare(seen[0].ends, 0)
        compare(seen[1].sessionId, id)
        compare(seen[1].ends, 1, "the end is sent before the values are emptied")
        for (var i = 2; i < 7; ++i) {
            compare(seen[i].sessionId, "", seen[i].signal + " finds every value empty")
            compare(seen[i].deliveryMode, "")
        }
        compare(seen[7].state, "idle")
        compare(seen[8].state, "failed")
        compare(sb.errorCode, "LIVE_PROVIDER_UNAVAILABLE")
        compare(sb.failureMessage, "The add-on failed.")
        compare(sb.failureRetryable, true)
        compare(sb.closedReason, "")
        compare(mpv.commands("stop").length, 1)
        compare(sb.availableSources.length, 0)
    }

    function test_recovery_failure_order() {
        make()
        playing()
        var from = record.length
        verify(sb.failHeartbeat("LIVE_SESSION_EXPIRED", "", false))
        compare(names(from), ["errorChanged", "recoveryChanged", "recoveryChanged", "playbackCleared", "egressChanged",
                              "sessionChanged", "liveWindowChanged", "observationChanged", "stateChanged", "stateChanged"])
        compare(record[from + 8].state, "idle")
        compare(record[from + 9].state, "unavailable")
        compare(sb.errorCode, "LIVE_SESSION_EXPIRED")
        compare(sb.failureMessage, "This Live session has ended. Reload the event to try again.")
    }

    function test_cancel_recovery_keeps_code_and_message() {
        make()
        playing()
        sb.cancelRecovery()
        compare(sb.state, "playing", "nothing to stop while nothing is being recovered")
        sb.refuseTrack()
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST")
        verify(sb.breakDown())
        compare(sb.state, "reconnecting")
        var from = record.length
        sb.cancelRecovery()
        compare(names(from), ["recoveryChanged", "playbackCleared", "egressChanged", "sessionChanged",
                              "liveWindowChanged", "observationChanged", "stateChanged", "stateChanged"])
        compare(record[from + 6].state, "idle")
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST", "the stale code stays")
        compare(sb.failureMessage, "")
        compare(sb.requestsOf("end").length, 1)
    }

    function test_refusals_leave_a_stale_code_with_the_message_untouched() {
        make()
        playing()
        sb.observeMpv({ playbackPositionSeconds: 2, audioTracks: tracks(), subtitleTracks: [], audioTrackId: "1" })
        var told = count("errorChanged")
        sb.selectTrack("audio", "9")
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST")
        compare(sb.failureMessage, "")
        compare(count("errorChanged"), told + 1)
        compare(sb.state, "playing")
        sb.selectTrack("audio", "9")
        compare(count("errorChanged"), told + 2, "told again with the same code")
        sb.selectTrack("audio", "2")
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST", "a good choice does not clear it")
        sb.selectTrack("subtitle", "no")
        compare(count("errorChanged"), told + 2)
        // A change of picture: the picture playing, a key too short, a key of an older answer.
        sb.switchSource(sb.selectedSourceKey)
        compare(count("errorChanged"), told + 3)
        sb.switchSource("short")
        compare(count("errorChanged"), told + 4)
        var old = sb.availableSources[1].sourceKey
        verify(sb.heartbeatAnswer({}))
        sb.switchSource(old)
        compare(count("errorChanged"), told + 5)
        compare(sb.state, "playing")
        sb.switchSource(sb.availableSources[1].sourceKey)
        compare(sb.state, "switching_source")
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST")
        // After a failure the code changes and the failure's message stays.
        sb.routeExited()
        begin()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on failed.", false))
        sb.selectTrack("audio", "1")
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST")
        compare(sb.failureMessage, "The add-on failed.")
        // Only a start clears it.
        begin()
        compare(sb.errorCode, "")
        compare(sb.failureMessage, "")
    }

    function test_start_closes_first_clears_error_and_reason() {
        make()
        playing()
        sb.refuseTrack()
        var from = record.length
        begin()
        compare(names(from), ["recoveryChanged", "playbackCleared", "egressChanged", "sessionChanged", "liveWindowChanged",
                              "observationChanged", "stateChanged", "errorChanged", "stateChanged"])
        compare(record[from].ends, 1, "the old playback's end is sent first")
        compare(record[from + 6].state, "idle")
        compare(record[from + 7].errorCode, "")
        compare(record[from + 8].state, "creating_session")
        compare(sb.requestsOf("create", "out").length, 1)
        // A reason is emptied at the top of start, before the close.
        verify(sb.answerCreate({}))
        verify(sb.heartbeatAnswer({ state: "ended" }))
        compare(sb.closedReason, "serverEnded")
        from = record.length
        begin()
        compare(record[from].signal, "closedReasonChanged")
        compare(record[from].closedReason, "")
        // stop and routeExited empty it too.
        verify(sb.answerCreate({}))
        verify(sb.heartbeatAnswer({ state: "ended" }))
        compare(sb.closedReason, "serverEnded")
        sb.routeExited()
        compare(sb.closedReason, "")
        begin()
        verify(sb.answerCreate({}))
        verify(sb.heartbeatAnswer({ state: "ended" }))
        sb.stop()
        compare(sb.closedReason, "")
        compare(sb.state, "ended")
    }

    function test_state_tells_only_on_change() {
        make()
        playing()
        var told = count("stateChanged")
        for (var i = 1; i <= 5; ++i) {
            sb.observeMpv({ coreIdle: false, pausedForCache: false, paused: false, playbackPositionSeconds: i })
        }
        compare(sb.state, "playing")
        compare(count("stateChanged"), told)
        sb.routeExited()
        compare(count("stateChanged"), told + 1)
        sb.routeExited()
        compare(count("stateChanged"), told + 1)
        compare(sb.state, "idle")
    }

    function test_recovering_goes_stale_for_a_binding() {
        make()
        var watcher = createTemporaryObject(watcherMaker, testCase, { controller: sb })
        playing()
        compare(watcher.recoveringSeen, false)
        verify(sb.breakDown())
        compare(watcher.recoveringSeen, true)
        verify(sb.reconnectFires())
        compare(sb.state, "loading")
        compare(sb.recoveringNow(), false)
        compare(watcher.recoveringSeen, true, "a binding still reads true after the reconnect's reload")
        compare(sb.recovering, true)
        verify(sb.fileLoaded())
        compare(sb.state, "playing")
        compare(watcher.recoveringSeen, true, "nothing tells until the next recoveryChanged")
        verify(sb.stableFires())
        compare(watcher.recoveringSeen, false)
    }

    function test_expected_end_ends_at_a_stall_not_by_the_clock() {
        make()
        sb.nowMs = Date.parse("2026-12-02T12:00:00Z")
        playing({}, new Date(Date.parse("2026-12-02T11:00:00Z")))
        compare(sb.privateState().expectedEndMs, Date.parse("2026-12-02T11:00:00Z"))
        // Long past its end, it plays on: no clock ends it.
        sb.observeMpv({ playbackPositionSeconds: 4 })
        verify(sb.heartbeatAnswer({}))
        compare(sb.state, "playing")
        // A stall, and the stall timer: the end is near, so it ends.
        sb.observeMpv({ pausedForCache: true, playbackPositionSeconds: 4 })
        compare(sb.state, "buffering")
        var from = record.length
        verify(sb.stallFires())
        compare(sb.state, "ended")
        compare(sb.closedReason, "programmeEnded")
        compare(names(from)[0], "closedReasonChanged")
        verify(names(from).indexOf("stateChanged") > 0)
        compare(sb.requestsOf("end").length, 1)
        // An end hours away: the same stall reconnects.
        playing({}, new Date(Date.parse("2026-12-02T15:00:00Z")))
        sb.observeMpv({ pausedForCache: true })
        verify(sb.stallFires())
        compare(sb.state, "reconnecting")
        compare(sb.closedReason, "")
        // What is no end: null, a number, a text that is not a date.
        begin(null)
        compare(sb.privateState().expectedEndMs, -1)
        begin(Date.parse("2026-12-02T11:00:00Z"))
        compare(sb.privateState().expectedEndMs, -1)
        begin("tonight")
        compare(sb.privateState().expectedEndMs, -1)
        begin("2026-12-02T11:00:00Z")
        compare(sb.privateState().expectedEndMs, Date.parse("2026-12-02T11:00:00Z"))
    }

    function test_terminal_heartbeat_clears_without_an_end() {
        make()
        playing()
        var from = record.length
        verify(sb.heartbeatAnswer({ state: "expired" }))
        compare(names(from), ["sessionChanged", "closedReasonChanged", "recoveryChanged", "playbackCleared", "egressChanged",
                              "sessionChanged", "liveWindowChanged", "observationChanged", "stateChanged"])
        compare(sb.state, "unavailable")
        compare(sb.closedReason, "serverEnded")
        compare(sb.requestsOf("end").length, 0)
        compare(sb.errorCode, "")
        compare(mpv.commands("stop").length, 1)
    }

    function test_seek_delta_is_the_cpp_arithmetic() {
        make()
        compare(sb.seekDeltaForWindowPosition(10), 0)
        compare(sb.clampWindowPosition(10), 0)
        playing({ seekable: true, windowSeconds: 300 })
        sb.observeMpv({ playbackPositionSeconds: 5, distanceFromLiveEdgeSeconds: 40 })
        compare(sb.distanceFromLiveEdge, 40)
        compare(sb.seekDeltaForWindowPosition(300), 40)
        compare(sb.seekDeltaForWindowPosition(100), -160)
        compare(sb.seekDeltaForWindowPosition(-5), -260)
        compare(sb.seekDeltaForWindowPosition(1000), 40)
        compare(sb.seekDeltaForWindowPosition(NaN), -260)
        compare(sb.clampWindowPosition(NaN), 0)
        compare(sb.clampWindowPosition(-1), 0)
        compare(sb.clampWindowPosition(301), 300)
        sb.observeMpv({ playbackPositionSeconds: 6, distanceFromLiveEdgeSeconds: 500 })
        compare(sb.seekDeltaForWindowPosition(300), 300)
        // A negative distance is not taken; a missing one is read as 0.
        sb.observeMpv({ playbackPositionSeconds: 7, distanceFromLiveEdgeSeconds: -3 })
        compare(sb.distanceFromLiveEdge, 500)
        sb.observeMpv({ playbackPositionSeconds: 8 })
        compare(sb.distanceFromLiveEdge, 0)
        playing({ seekable: true, windowSeconds: 0 })
        compare(sb.seekDeltaForWindowPosition(100), 0)
        playing({ seekable: false, windowSeconds: 300 })
        compare(sb.seekDeltaForWindowPosition(100), 0)
    }

    function test_context_change_sets_the_reason_and_closes() {
        make()
        sb.contextChanged({ road: "signInEnding" })
        compare(sb.closedReason, "", "nothing held: no reason")
        var roads = ["signInEnding", "authContextInvalidated"]
        for (var r = 0; r < roads.length; ++r) {
            playing()
            var from = record.length
            sb.contextChanged({ road: roads[r] })
            var told = names(from)
            compare(told[0], "closedReasonChanged", roads[r])
            compare(record[from].closedReason, "signInChanged")
            verify(told.indexOf("errorChanged") < 0, roads[r] + ": no failure is told")
            compare(record.slice(from).filter(function(one) { return one.state === "failed" || one.state === "unavailable" }).length, 0)
            compare(sb.state, "idle")
            compare(sb.closedReason, "signInChanged")
            compare(sb.requestsOf("end").length, r + 1, "the end goes while the sign-in holds")
            compare(sb.requestsOf("end", "cancelled").length, 0, "an end on its way is let finish")
        }
        // A heartbeat cancelled by the client first: the reason is set before its failure is told.
        playing()
        verify(sb.heartbeatFires() || sb.requestsOf("heartbeat", "out").length === 1)
        from = record.length
        sb.contextChanged({ road: "authContextInvalidated", cancelledFirst: true })
        told = names(from)
        compare(told[0], "closedReasonChanged")
        verify(told.indexOf("errorChanged") > 0)
        compare(record[from + told.indexOf("errorChanged")].closedReason, "signInChanged")
        compare(record[from + told.indexOf("errorChanged")].errorCode, "LIVE_CLIENT_CANCELLED")
        compare(sb.failureMessage, "Playback could not be completed.")
        compare(sb.closedReason, "signInChanged")
        compare(sb.state, "idle")
    }

    // The road of a reconnect, as beginTransportRecovery and performTransportReconnect take it: the
    // try's number is counted up before "reconnecting" is told, the reload is "loading", a break in
    // the reload is the second try, and only a playback that ran steady counts from 1 again.
    function test_the_road_of_a_reconnect() {
        make()
        playing()
        var seen = []
        sb.stateChanged.connect(function() { seen.push(sb.state + ":" + sb.reconnectAttempt) })
        verify(sb.breakDown())
        compare(seen, ["reconnecting:1"])
        verify(sb.reconnectFires())
        compare(sb.state, "loading")
        compare(sb.reconnectAttempt, 1)
        verify(sb.fileLoaded())
        compare(sb.state, "playing")
        compare(sb.reconnectAttempt, 1, "playing again does not count from 1 by itself")
        verify(sb.breakDown())
        compare(sb.reconnectAttempt, 2)
        verify(sb.reconnectFires())
        verify(sb.breakDown())
        compare(sb.state, "reconnecting")
        compare(sb.reconnectAttempt, 3, "a break in the reload is the next try")
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        verify(sb.stableFires())
        compare(sb.reconnectAttempt, 0)
        verify(sb.breakDown())
        compare(sb.reconnectAttempt, 1)
    }

    // A recovery or a reading again cancelled by the client's cancel of everything ends there: the
    // controller ends the recovery as a failure ("unavailable", LIVE_CLIENT_CANCELLED) and asks the
    // server nothing more, as its requestCancelled handler does.
    function test_a_cancelled_recovery_ends_the_recovery() {
        make()
        var roads = ["refresh", "session"]
        for (var r = 0; r < roads.length; ++r) {
            playing()
            verify(sb.runOutOfReconnects())
            if (roads[r] === "session") {
                verify(sb.failRecovery("LIVE_STREAM_UNAVAILABLE", "", false))
                compare(sb.requestsOf("session", "out").length, 1, "the playback is read again")
            }
            var sessionsBefore = sb.requestsOf("session").length
            var createsBefore = sb.requestsOf("create").length
            var failoversBefore = sb.requestsOf("failover").length
            var from = record.length
            sb.cancelAllOfTheClient()
            compare(sb.requestsOf("session").length, sessionsBefore, roads[r] + ": the playback is not read again")
            compare(sb.requestsOf("create").length, createsBefore, roads[r] + ": nothing is created again")
            compare(sb.requestsOf("failover").length, failoversBefore, roads[r] + ": no other picture is asked for")
            compare(sb.state, "unavailable", roads[r])
            compare(sb.errorCode, "LIVE_CLIENT_CANCELLED", roads[r])
            compare(sb.failureMessage, "Playback could not be completed.", roads[r])
            compare(sb.failureRetryable, false, roads[r])
            compare(sb.closedReason, "signInChanged", roads[r])
            var told = names(from)
            compare(told[0], "closedReasonChanged", roads[r] + ": the reason is said first")
            compare(record[from + told.indexOf("errorChanged")].closedReason, "signInChanged")
            sb.heardAuthContextInvalidated()
            compare(sb.state, "idle", roads[r])
        }
    }

    // The controller's handler of signInEnding does nothing when no playback is held: a failure or
    // an end already on show stays as it is. A sign-out first tells signInEnding alone, while the
    // server is asked to end the sign-in; the rest of the change comes with its answer.
    function test_a_sign_in_ending_with_nothing_held_changes_nothing() {
        make()
        begin()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on failed.", false))
        compare(sb.state, "failed")
        var from = record.length
        sb.contextChanged({ road: "signOutAsked" })
        compare(names(from), [], "nothing is told while nothing is held")
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_PROVIDER_UNAVAILABLE")
        compare(sb.closedReason, "")
        // An end the server told stays an end, with its reason.
        begin()
        verify(sb.answerCreate({}))
        verify(sb.heartbeatAnswer({ state: "ended" }))
        from = record.length
        sb.contextChanged({ road: "signOutAsked" })
        compare(names(from), [])
        compare(sb.state, "ended")
        compare(sb.closedReason, "serverEnded")
        // A playback held: its reason first, then the close, its end sent under the sign-in.
        playing()
        var ends = sb.requestsOf("end").length
        from = record.length
        sb.contextChanged({ road: "signOutAsked" })
        compare(names(from)[0], "closedReasonChanged")
        verify(names(from).indexOf("errorChanged") < 0)
        compare(sb.state, "idle")
        compare(sb.closedReason, "signInChanged")
        compare(sb.requestsOf("end").length, ends + 1)
        // The sign-out's answer: the rest of the change finds nothing held and keeps the reason.
        from = record.length
        sb.contextChanged({ road: "signInEnding" })
        verify(names(from).indexOf("closedReasonChanged") < 0)
        compare(sb.state, "idle")
        compare(sb.closedReason, "signInChanged")
        compare(sb.requestsOf("end").length, ends + 1)
        // A failure on show at a full change: the change of context still closes to "idle"
        // (authContextInvalidated closes whatever it finds), with no reason of its own.
        begin()
        verify(sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "The add-on failed.", false))
        from = record.length
        sb.contextChanged({ road: "authContextInvalidated" })
        verify(names(from).indexOf("closedReasonChanged") < 0)
        compare(sb.state, "idle")
        compare(sb.closedReason, "")
    }

    // The C++ tells errorChanged once for the code, the message and the retry flag together: a
    // binding that reads any one of them is evaluated again at every errorChanged, also when only
    // the code changed (a refused choice of track), and reads all three as told.
    function test_the_failure_is_told_once_for_code_and_message_together() {
        make()
        var watcher = createTemporaryObject(watcherMaker, testCase, { controller: sb })
        var atTelling = []
        sb.errorChanged.connect(function() {
            atTelling.push({ face: sb.errorCode + "|" + sb.failureMessage, seen: watcher.pairSeen.pair })
        })
        playing()
        verify(sb.failHeartbeat("LIVE_PROVIDER_UNAVAILABLE", "The add-on failed.", true))
        compare(watcher.pairs[watcher.pairs.length - 1], "LIVE_PROVIDER_UNAVAILABLE|The add-on failed.")
        var before = watcher.messageEvaluations
        sb.refuseTrack()
        compare(sb.errorCode, "LIVE_CLIENT_INVALID_REQUEST")
        compare(sb.failureMessage, "The add-on failed.")
        verify(watcher.messageEvaluations > before, "a binding on the message alone hears the code's change too")
        before = watcher.messageEvaluations
        sb.refuseTrack()
        verify(watcher.messageEvaluations > before, "told again with nothing new, as the C++ tells it")
        for (var i = 0; i < atTelling.length; ++i) {
            compare(atTelling[i].seen, atTelling[i].face, "at errorChanged a binding reads the three as told")
        }
        compare(watcher.pairs[watcher.pairs.length - 1], "LIVE_CLIENT_INVALID_REQUEST|The add-on failed.")
        // A start empties the three, told once.
        var told = count("errorChanged")
        begin()
        compare(count("errorChanged"), told + 1)
        compare(watcher.pairs[watcher.pairs.length - 1], "|")
    }

    // "The playback ended, but the server is still clearing up" takes the roads of a network
    // fault, with the server's own code and words where it ends.
    function test_cleanup_incomplete_takes_the_roads_of_a_network_fault() {
        make()
        var words = "The Live session ended, but delivery cleanup is incomplete."
        playing()
        verify(sb.failHeartbeat("LIVE_CLEANUP_INCOMPLETE", words, true))
        compare(sb.state, "reconnecting", "a refused heartbeat reconnects, as for a network fault")
        compare(sb.errorCode, "")
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        verify(sb.runOutOfReconnects())
        compare(sb.state, "refreshing")
        // A refused refresh replays the start with the same key.
        verify(sb.failRecovery("LIVE_CLEANUP_INCOMPLETE", words, true))
        compare(sb.state, "refreshing")
        var replays = sb.requestsOf("create", "out")
        compare(replays.length, 1)
        compare(replays[0].replay, true)
        // The replayed start refused too: it ends with the server's code and words.
        verify(sb.failCreate("LIVE_CLEANUP_INCOMPLETE", words, true))
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLEANUP_INCOMPLETE")
        compare(sb.failureMessage, words)
        compare(sb.failureRetryable, true)
        // A start refused: failed, and nothing is sent by itself.
        begin()
        verify(sb.failCreate("LIVE_CLEANUP_INCOMPLETE", words, true))
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_CLEANUP_INCOMPLETE")
        compare(sb.requestsOf("create", "out").length, 0)
    }

    // The controller only ever hears a code of the client's closed list or one of the client's
    // own: a code the server sends that the client does not know reaches it as the client's
    // answer it does not understand. A made-up code is refused, so that no test proves a road
    // the app never takes.
    function test_a_code_the_client_never_hands_is_refused() {
        make()
        begin()
        var from = record.length
        verify(!sb.failCreate("LIVE_SOMETHING_NEW", "x", false))
        compare(names(from), [], "nothing is told")
        compare(sb.state, "creating_session")
        compare(sb.requestsOf("create", "out").length, 1, "the start is still out")
    }

    // An answer the client does not understand takes the roads of a network fault: a heartbeat
    // refused so reconnects, as the real controller does.
    function test_an_unknown_answer_at_a_heartbeat_reconnects() {
        make()
        playing()
        verify(sb.failHeartbeat("LIVE_CLIENT_UNKNOWN_ANSWER", "The server answered in a way Elixir doesn't understand.", true))
        compare(sb.state, "reconnecting")
        compare(sb.errorCode, "")
    }

    // ...and a renewal refused so replays the start with the same key.
    function test_an_unknown_answer_at_a_renewal_replays_the_start() {
        make()
        playing()
        verify(sb.runOutOfReconnects())
        compare(sb.state, "refreshing")
        var before = sb.requestsOf("create").length
        verify(sb.failRecovery("LIVE_CLIENT_UNKNOWN_ANSWER", "The server answered in a way Elixir doesn't understand.", true))
        compare(sb.state, "refreshing")
        var replays = sb.requestsOf("create", "out")
        compare(replays.length, 1)
        compare(replays[0].replay, true)
        compare(sb.requestsOf("create").length, before + 1)
    }

    function test_surface_gets_loadfile_and_stop() {
        make()
        verify(!sb.attachPlayer({}))
        verify(!sb.attachPlayer(null))
        sb.start("4f6c1d2a-9b7e-4c3d-8a1f-2e5b6c7d8e9f", "item-key-000000000001", "option-key-0000000001", "", null)
        compare(sb.state, "failed", "no surface: nothing can play")
        compare(sb.errorCode, "LIVE_CLIENT_PLAYER_UNAVAILABLE")
        compare(sb.requestsOf("create").length, 0)
        begin()
        verify(sb.answerCreate({}))
        var loads = mpv.commands("loadfile")
        compare(loads.length, 1)
        compare(loads[0][1], sb.playbackUrl)
        compare(loads[0][2], "replace")
        compare(mpv.commands("stop").length, 0)
        compare(mpv.delivery, "server_relay")
        // The header is emptied before each load (clearLivePlayback), then the pass is set.
        compare(mpv.headers().filter(function(one) { return one !== "" }).length, 1)
        compare(record.filter(function(one) { return one.signal === "playbackLoadRequested" }).length, 1)
        verify(sb.fileLoaded())
        verify(sb.breakDown())
        verify(sb.reconnectFires())
        compare(mpv.commands().map(function(args) { return args[0] }), ["loadfile", "stop", "loadfile"])
        sb.routeExited()
        compare(mpv.commands("stop").length, 2)
        compare(mpv.delivery, "")
        // After the close mpv's file events no longer reach the controller.
        verify(!sb.fileLoaded())
        var other = createTemporaryObject(standInMaker, testCase, { refuseSurface: true })
        verify(!other.attachPlayer(mpv))
    }

    function test_programme_and_server_ends_give_their_words() {
        make()
        sb.nowMs = Date.parse("2026-12-02T12:00:00Z")
        playing({}, new Date(sb.nowMs - 10000))
        var from = record.length
        verify(sb.fileEnded("eof"))
        compare(sb.state, "ended")
        compare(sb.closedReason, "programmeEnded")
        compare(names(from)[0], "closedReasonChanged")
        compare(sb.requestsOf("end").length, 1)
        playing({}, new Date(sb.nowMs + 20000))
        verify(sb.fileEnded("eof"))
        compare(sb.closedReason, "programmeEnded", "within 30 s of the end")
        playing({}, new Date(sb.nowMs + 60000))
        verify(sb.fileEnded("eof"))
        compare(sb.state, "reconnecting")
        compare(sb.closedReason, "")
        playing()
        verify(!sb.fileEnded("stop") || sb.state === "playing")
        compare(sb.state, "playing")
        from = record.length
        verify(sb.heartbeatAnswer({ state: "ended" }))
        compare(sb.state, "ended")
        compare(sb.closedReason, "serverEnded")
        var told = names(from)
        verify(told.indexOf("closedReasonChanged") < told.indexOf("stateChanged"))
    }

    function test_signals_carry_no_arguments() {
        make()
        playing()
        sb.observeMpv({ playbackPositionSeconds: 2 })
        sb.refuseTrack()
        verify(sb.breakDown())
        verify(sb.countdownTick() || true)
        sb.contextChanged({})
        var seen = {}
        record.forEach(function(one) { seen[one.signal] = (seen[one.signal] || []).concat([one.argc]) })
        toldSignals.forEach(function(name) {
            verify(seen[name] !== undefined, name + " was told")
            seen[name].forEach(function(argc) { compare(argc, 0, name) })
        })
        compare(seen.playbackLoadRequested, [1])
    }

    function test_face_is_read_only_and_status_text_is_there() {
        make()
        var faces = ["state", "sessionId", "revision", "playbackUrl", "deliveryMode", "egressMode", "seekable",
                     "windowSeconds", "distanceFromLiveEdge", "buffering", "recovering", "reconnectAttempt",
                     "reconnectSecondsRemaining", "selectedSourceLabel", "selectedSourceKey", "selectedSourceQuality",
                     "availableSources", "preferredAudioTrack", "preferredSubtitleTrack", "audioTracks", "subtitleTracks",
                     "errorCode", "failureMessage", "failureRetryable", "statusText", "closedReason"]
        faces.forEach(function(face) {
            verify(face in sb, face)
            var threw = false
            try { sb[face] = "written" } catch (error) { threw = true }
            verify(threw, face + " is read-only")
        })
        compare(sb.state, "idle")
        compare(sb.statusText, "")
        var watcher = createTemporaryObject(watcherMaker, testCase, { controller: sb })
        playing()
        compare(sb.statusText, "Live")
        sb.observeMpv({ playbackPositionSeconds: 9, distanceFromLiveEdgeSeconds: 30 })
        compare(watcher.statusSeen, "Live", "told only with the state: never to be used")
    }

    // Every state of the controller a store's test needs, reached with the helpers alone.
    function test_helpers_reach_every_state() {
        make()
        begin()
        compare(sb.state, "creating_session")
        verify(sb.answerCreate({}))
        compare(sb.state, "loading")
        verify(sb.fileLoaded())
        compare(sb.state, "playing")
        // The first time after a load counts as moving; a stall is a report without one.
        sb.observeMpv({ pausedForCache: true, playbackPositionSeconds: 0 })
        compare(sb.state, "playing")
        sb.observeMpv({ pausedForCache: true })
        compare(sb.state, "buffering")
        verify(sb.stallFires())
        compare(sb.state, "reconnecting")
        compare(sb.reconnectSecondsRemaining, 1)
        verify(sb.retryRecoveryNow() === undefined)
        compare(sb.state, "loading")
        verify(sb.fileLoaded())
        sb.reconnectDelaysMs = [4000, 4000, 4000, 4000, 4000]
        verify(sb.breakDown())
        compare(sb.reconnectSecondsRemaining, 4)
        verify(sb.countdownTick())
        compare(sb.reconnectSecondsRemaining, 3)
        verify(sb.reconnectFires())
        verify(sb.fileLoaded())
        verify(sb.runOutOfReconnects())
        compare(sb.state, "refreshing")
        verify(sb.toAnotherPicture())
        compare(sb.state, "switching_source")
        verify(sb.answerFailover({}))
        compare(sb.state, "loading")
        compare(sb.selectedSourceLabel, "Backup feed")
        verify(sb.fileLoaded())
        // A change of picture the person asked for, refused: the create is replayed.
        sb.switchSource(sb.availableSources[0].sourceKey)
        compare(sb.state, "switching_source")
        verify(sb.failRecovery("LIVE_STREAM_UNAVAILABLE", "", false))
        compare(sb.state, "refreshing")
        verify(sb.answerCreate({}))
        compare(sb.state, "loading")
        compare(sb.selectedSourceLabel, "Backup feed")
        verify(sb.fileLoaded())
        // Trying runs out.
        verify(sb.runOutOfReconnects())
        verify(sb.failRecovery("LIVE_FAILOVER_EXHAUSTED", "", false))
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_FAILOVER_EXHAUSTED")
        // The account that must be connected.
        begin()
        verify(sb.failCreate("LIVE_ACCOUNT_REQUIRED", "Connect the add-on's account.", false))
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_ACCOUNT_REQUIRED")
        // A heartbeat refused for a conflict reads the playback again.
        playing()
        verify(sb.failHeartbeat("LIVE_SESSION_CONFLICT", "", false))
        compare(sb.requestsOf("session", "out").length, 1)
        verify(sb.answerSessionRead({}))
        compare(sb.state, "playing")
        // A network fault of a heartbeat reconnects.
        verify(sb.failHeartbeat("LIVE_CLIENT_NETWORK", "", true))
        compare(sb.state, "reconnecting")
        // Ends are answered one by one, and what is not answered is kept.
        verify(sb.keptEnds().length >= 1)
        while (sb.answerEnd()) {}
        compare(sb.keptEnds().length, 0)
    }

    // ---- a refusal told inside the call that sends ----
    //
    // The Live client can refuse a request inside the call that sends it, before the call returns
    // its number (a full line of requests waiting for a renewed sign-in, or a server address it
    // cannot use). The controller hears such a refusal and ends, before the call returns, exactly
    // as for the same refusal told one turn later: the same signals in the same order, read with
    // the same values, the same values at the end, the same requests. Each test below makes one
    // of the controller's senders meet it, as a call from a page or the player's own does.

    readonly property var queueFull: ({ code: "LIVE_CLIENT_AUTH_QUEUE_FULL",
                                        message: "Too many Live requests are waiting for authentication.",
                                        retryable: true })
    readonly property string failureTail: JSON.stringify(["errorChanged", "recoveryChanged", "playbackCleared",
                                                          "egressChanged", "sessionChanged", "liveWindowChanged",
                                                          "observationChanged", "stateChanged", "stateChanged"])

    // What the face and the controller's own members hold now.
    function faceNow() {
        return { state: sb.state, errorCode: sb.errorCode, failureMessage: sb.failureMessage,
                 failureRetryable: sb.failureRetryable, closedReason: sb.closedReason, recovering: sb.recovering,
                 recoveringNow: sb.recoveringNow(), reconnectAttempt: sb.reconnectAttempt, sessionId: sb.sessionId,
                 keptEnds: sb.keptEnds(), loads: mpv.commands("loadfile").length, stops: mpv.commands("stop").length,
                 inner: sb.privateState() }
    }
    function requestsNow() {
        return sb.requests.map(function(request) {
            return request.kind + ":" + request.status + (request.replay === true ? ":replay" : "")
        })
    }
    function stillOut() {
        return sb.requests.filter(function(request) { return request.status === "out" && request.kind !== "end" })
    }
    // `prepare`, then the refusal told one turn later (`later`, the test's helpers after the
    // call), on one stand-in; `prepare`, then the same refusal told inside the call (`inside`,
    // with the line full), on another. Both roads are compared here. Returns what the second saw,
    // with what its Live client told and when.
    function bothRoads(prepare, inside, later) {
        make()
        prepare()
        var from = record.length
        later()
        var told = { trail: record.slice(from), face: faceNow(), requests: requestsNow() }
        verify(told.face.errorCode !== "", "the later road ends with a failure")

        make()
        prepare()
        from = record.length
        var heard = []
        sb.liveClient.requestFailed.connect(function(id, generation, endpoint, error) {
            heard.push({ id: id, generation: generation, endpoint: endpoint, code: error.code,
                         at: testCase.record.length, state: sb.state })
        })
        sb.refuseInside = queueFull
        inside()
        var seen = { trail: record.slice(from), face: faceNow(), requests: requestsNow() }
        compare(JSON.stringify(seen.trail), JSON.stringify(told.trail), "the signals, in order, with their values")
        compare(JSON.stringify(seen.face), JSON.stringify(told.face), "the values at the end")
        compare(seen.requests, told.requests, "the same requests")
        compare(stillOut().length, 0, "nothing is left out")
        verify(heard.length > 0, "the Live client told it")
        // Told on the Live client first, inside the call; the controller's failure comes after.
        var failureAt = -1
        for (var i = from; i < record.length; ++i) {
            if (record[i].signal === "errorChanged" && record[i].errorCode === queueFull.code) {
                failureAt = i
                break
            }
        }
        verify(failureAt >= heard[0].at, "the controller's failure comes after the client's telling")
        compare(record.slice(from).filter(function(one) {
            return one.signal === "errorChanged" && one.errorCode === queueFull.code
        }).length, 1, "told once")
        return { names: names(from), heard: heard, from: from }
    }

    function test_a_refusal_inside_the_call_is_off_by_default() {
        make()
        compare(sb.refuseInside, null)
        var heard = 0
        sb.liveClient.requestFailed.connect(function() { heard += 1 })
        playing()
        verify(sb.heartbeatAnswer({}))
        verify(sb.heartbeatFires())
        compare(heard, 0)
        compare(sb.requestsOf("heartbeat", "out").length, 1)
        compare(sb.state, "playing")
    }

    // The start: "failed" before start() returns, with the client's code, words and retry mark;
    // nothing was held, so no end. No answer or later failure ever comes for that number, and a
    // start once the line is free again plays.
    function test_a_start_refused_inside_the_call_ends_as_one_told_later() {
        var seen = bothRoads(function() {},
                             function() { begin() },
                             function() { begin(); verify(sb.failCreate(queueFull.code, queueFull.message, true)) })
        var at = seen.names.lastIndexOf("errorChanged") - 2
        compare(JSON.stringify(seen.names.slice(at)),
                JSON.stringify(["errorChanged", "stateChanged"].concat(JSON.parse(failureTail))))
        compare(record[seen.from + at + 1].state, "creating_session")
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(sb.failureMessage, "Too many Live requests are waiting for authentication.")
        compare(sb.failureRetryable, true)
        compare(sb.closedReason, "")
        compare(sb.recovering, false)
        compare(sb.requestsOf("end").length, 0, "nothing was held, so no end")
        compare(sb.keptEnds().length, 0)
        compare(seen.heard.length, 1)
        compare(seen.heard[0].endpoint, "/api/v1/live/sessions")
        compare(seen.heard[0].id, sb.requestsOf("create")[0].id)
        compare(seen.heard[0].generation, sb.requestsOf("create")[0].generation)
        compare(seen.heard[0].state, "creating_session", "told while the start is under way")
        verify(!sb.answerCreate({}), "no answer ever comes")
        verify(!sb.failCreate("LIVE_PROVIDER_UNAVAILABLE", "Down.", true), "nor a later failure")
        compare(sb.state, "failed")

        sb.refuseInside = null
        begin()
        compare(seen.heard.length, 1, "off again")
        compare(sb.requestsOf("create", "out").length, 1)
        verify(sb.answerCreate({}))
        verify(sb.fileLoaded())
        compare(sb.state, "playing")
    }

    // A server address the client cannot use: the start fails at once, not worth trying again.
    function test_a_start_with_a_server_address_the_client_cannot_use_fails_at_once() {
        make()
        sb.refuseInside = { code: "LIVE_CLIENT_BASE_URL_INVALID", message: "The server URL is invalid.", retryable: false }
        begin()
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_CLIENT_BASE_URL_INVALID")
        compare(sb.failureMessage, "The server URL is invalid.")
        compare(sb.failureRetryable, false)
        compare(sb.closedReason, "")
        compare(stillOut().length, 0)
        compare(sb.requestsOf("end").length, 0)
    }

    // A heartbeat, sent by a track choice, by sendHeartbeatNow or by the heartbeat timer: the
    // playback is closed (its end sent) and "failed", before the call returns. A track choice
    // refused so is never told to the server.
    function test_a_heartbeat_refused_inside_the_call_ends_as_one_told_later_data() {
        return [
            { tag: "a track choice", act: "selectTrack" },
            { tag: "sendHeartbeatNow", act: "sendHeartbeatNow" },
            { tag: "the heartbeat timer", act: "heartbeatFires" }
        ]
    }
    function test_a_heartbeat_refused_inside_the_call_ends_as_one_told_later(data) {
        function act() {
            if (data.act === "selectTrack") {
                sb.selectTrack("audio", "2")
            } else if (data.act === "sendHeartbeatNow") {
                sb.sendHeartbeatNow()
            } else {
                sb.heartbeatFires()
            }
        }
        var seen = bothRoads(function() {
                                 playing()
                                 verify(sb.heartbeatAnswer({}))
                                 sb.observeMpv({ playbackPositionSeconds: 2, audioTracks: tracks(), subtitleTracks: [],
                                                 audioTrackId: "1" })
                             },
                             act,
                             function() { act(); verify(sb.failHeartbeat(queueFull.code, queueFull.message, true)) })
        compare(JSON.stringify(seen.names), failureTail)
        compare(record[seen.from + 7].state, "idle")
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(sb.failureRetryable, true)
        compare(sb.requestsOf("end").length, 1, "the playback's end is sent")
        compare(sb.requestsOf("heartbeat", "failed").length, 1)
        compare(seen.heard.length, 1)
        verify(/^\/api\/v1\/live\/sessions\/[0-9a-f-]{36}\/heartbeat$/.test(seen.heard[0].endpoint), seen.heard[0].endpoint)
        compare(seen.heard[0].state, "playing")
        compare(mpv.commands("stop").length, 1, "the picture is stopped")
    }

    // "Try now": the reload, then its heartbeat refused inside the call: "failed".
    function test_try_now_refused_inside_the_call_ends_as_one_told_later() {
        var seen = bothRoads(function() {
                                 playing()
                                 verify(sb.heartbeatAnswer({}))
                                 verify(sb.breakDown())
                                 compare(sb.state, "reconnecting")
                             },
                             function() { sb.retryRecoveryNow() },
                             function() {
                                 sb.retryRecoveryNow()
                                 verify(sb.failHeartbeat(queueFull.code, queueFull.message, true))
                             })
        compare(JSON.stringify(seen.names),
                JSON.stringify(["recoveryChanged", "recoveryChanged", "playbackLoadRequested", "stateChanged"]
                               .concat(JSON.parse(failureTail))))
        compare(record[seen.from + 3].state, "loading")
        compare(record[seen.from + 5].recovering, false)
        compare(sb.state, "failed")
        compare(seen.heard.length, 1)
        compare(seen.heard[0].state, "loading")
    }

    // The person's change of picture: the move refused inside its call, so the start is replayed,
    // and that is refused inside its own call too: "refreshing" and recoveryChanged are told
    // before the failure, which ends "unavailable". The binding on recovering stays true, as on
    // the C++ (no recoveryChanged follows the move to "idle").
    function test_a_change_of_picture_refused_inside_the_call_ends_as_one_told_later() {
        var seen = bothRoads(function() {
                                 playing()
                                 verify(sb.heartbeatAnswer({}))
                             },
                             function() { sb.switchSource(sb.availableSources[1].sourceKey) },
                             function() {
                                 sb.switchSource(sb.availableSources[1].sourceKey)
                                 verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                                 verify(sb.failCreate(queueFull.code, queueFull.message, true))
                             })
        compare(JSON.stringify(seen.names),
                JSON.stringify(["stateChanged", "recoveryChanged", "stateChanged", "recoveryChanged", "errorChanged",
                                "recoveryChanged", "recoveryChanged", "playbackCleared", "egressChanged",
                                "sessionChanged", "liveWindowChanged", "observationChanged", "stateChanged",
                                "stateChanged"]))
        compare(record[seen.from].state, "switching_source")
        compare(record[seen.from + 2].state, "refreshing")
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(sb.recovering, true, "a binding on it stays true")
        compare(sb.recoveringNow(), false)
        compare(seen.heard.length, 2)
        verify(/\/failover$/.test(seen.heard[0].endpoint), seen.heard[0].endpoint)
        compare(seen.heard[1].endpoint, "/api/v1/live/sessions")
        compare(sb.requestsOf("create")[1].replay, true)
        compare(sb.requestsOf("end").length, 1)
    }

    // The player's half-second look reports an error of the 401, 403 or 410 kind: the renewal is
    // refused inside its call, the read that follows inside its own: "unavailable".
    function test_a_renewal_refused_inside_the_players_look_ends_as_one_told_later() {
        var broken = { playbackPositionSeconds: 3, error: "HTTP error 401 Unauthorized" }
        var seen = bothRoads(function() {
                                 playing()
                                 verify(sb.heartbeatAnswer({}))
                             },
                             function() { sb.observeMpv(broken) },
                             function() {
                                 sb.observeMpv(broken)
                                 verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                                 verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                             })
        compare(JSON.stringify(seen.names),
                JSON.stringify(["observationChanged", "stateChanged", "recoveryChanged", "recoveryChanged",
                                "errorChanged", "recoveryChanged", "recoveryChanged", "playbackCleared",
                                "egressChanged", "sessionChanged", "liveWindowChanged", "observationChanged",
                                "stateChanged", "stateChanged"]))
        compare(record[seen.from + 1].state, "refreshing")
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(seen.heard.length, 2)
        verify(/\/refresh$/.test(seen.heard[0].endpoint), seen.heard[0].endpoint)
        verify(/^\/api\/v1\/live\/sessions\/[0-9a-f-]{36}$/.test(seen.heard[1].endpoint), seen.heard[1].endpoint)
    }

    // The same look once a renewal was tried for this picture: the automatic move to another
    // picture is refused inside its call, the read that follows inside its own: "unavailable".
    function test_an_automatic_move_refused_inside_the_players_look_ends_as_one_told_later() {
        var broken = { playbackPositionSeconds: 3, error: "HTTP error 403 Forbidden" }
        var seen = bothRoads(function() {
                                 playing()
                                 verify(sb.runOutOfReconnects())
                                 verify(sb.answerRefresh({}))
                                 verify(sb.fileLoaded())
                                 compare(sb.privateState().refreshAttemptedForSource, true)
                             },
                             function() { sb.observeMpv(broken) },
                             function() {
                                 sb.observeMpv(broken)
                                 verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                                 verify(sb.failRecovery(queueFull.code, queueFull.message, true))
                             })
        compare(seen.names.slice(0, 4), ["observationChanged", "stateChanged", "recoveryChanged", "recoveryChanged"])
        compare(record[seen.from + 1].state, "switching_source")
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(seen.heard.length, 2)
        verify(/\/failover$/.test(seen.heard[0].endpoint), seen.heard[0].endpoint)
    }

    // The start replayed after a move answered as a network fault: "refreshing" and
    // recoveryChanged are told first, as the replay's own last lines, then the failure.
    function test_a_replayed_start_refused_inside_its_call_tells_refreshing_first() {
        var seen = bothRoads(function() {
                                 playing()
                                 verify(sb.runOutOfReconnects())
                                 verify(sb.toAnotherPicture())
                             },
                             function() { verify(sb.failRecovery("LIVE_CLIENT_NETWORK", "", true)) },
                             function() {
                                 verify(sb.failRecovery("LIVE_CLIENT_NETWORK", "", true))
                                 verify(sb.failCreate(queueFull.code, queueFull.message, true))
                             })
        compare(seen.names.slice(0, 3), ["stateChanged", "recoveryChanged", "errorChanged"])
        compare(record[seen.from].state, "refreshing")
        compare(record[seen.from + 1].recovering, true)
        compare(sb.state, "unavailable")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(seen.heard.length, 1)
        compare(seen.heard[0].endpoint, "/api/v1/live/sessions")
    }

    // A heartbeat refused for a conflict reads the playback again; that read refused inside its
    // call: "failed".
    function test_a_conflicts_read_refused_inside_its_call_ends_as_one_told_later() {
        var seen = bothRoads(function() { playing() },
                             function() { verify(sb.failHeartbeat("LIVE_SESSION_CONFLICT", "", false)) },
                             function() {
                                 verify(sb.failHeartbeat("LIVE_SESSION_CONFLICT", "", false))
                                 verify(sb.failHeartbeat(queueFull.code, queueFull.message, true))
                             })
        compare(JSON.stringify(seen.names), failureTail)
        compare(sb.state, "failed")
        compare(sb.errorCode, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(sb.requestsOf("session", "failed").length, 1)
        compare(seen.heard.length, 1)
    }
}
