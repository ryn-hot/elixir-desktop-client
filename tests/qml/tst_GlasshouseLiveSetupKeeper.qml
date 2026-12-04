import QtQuick
import QtTest
import "../../src/qml/glasshouse/live" as Live
import "support" as Support

// The Settings page's keeper of Live TV set-up, alone: the word of the row "Protect Live TV",
// whether Live TV is switched off, and the "Set just now" notes the set-up page writes into it.
// It has no tie to the Live connection: no liveApiClient exists anywhere in this file, and its
// one read goes through apiClient only, when it is told to read.
TestCase {
    id: testCase
    name: "GlasshouseLiveSetupKeeper"

    property var apiClient: null

    Component { id: settingsMaker; Support.SettingsClient {} }
    Component { id: bareMaker; Support.TicketClient {} }
    Component { id: keeperMaker; Live.LiveSetupKeeper {} }
    // A client that refuses the read inside the call, as the real one can.
    Component {
        id: refusingMaker
        Support.SettingsClient {
            property bool refuse: true
            function fetchLiveEgressStatus() {
                note("fetchLiveEgressStatus", [])
                egressReadsOut += 1
                liveEgressLoading = true
                if (refuse) {
                    egressFail()
                }
            }
        }
    }
    Live.LiveSetupText { id: setupWords }

    readonly property string egressPath: "/api/v1/live/admin/egress"
    readonly property string providerId: "c73b56e8-4bc0-55af-ae3f-54de82a88137"
    readonly property string profileId: "60718293-a4b5-4fc6-a0e7-f8091a2b3c4d"

    function init() {
        apiClient = createTemporaryObject(settingsMaker, testCase)
    }
    function make() {
        keeperNow = createTemporaryObject(keeperMaker, testCase)
        return keeperNow
    }
    // A status as the server sends it: the server's own default, and a saved rule for everyone
    // when `saved` is given.
    function status(mode, saved) {
        return apiClient.egressStatus(mode, saved)
    }
    // The keeper reads, and the client answers as the real one does: the busy mark falls, and a
    // change is told only when the answer differs from what the client held.
    function readAnswered(value) {
        keeperNow.read()
        apiClient.egressAnswer(value)
        wait(0)
    }
    // The keeper reads, and the server refuses as one with Live TV switched off refuses.
    function readRefused() {
        keeperNow.read()
        apiClient.egressFail()
        wait(0)
    }
    property var keeperNow: null
    // The client reads again by itself after a change made on the set-up page.
    function changedOnThePage(value) {
        apiClient.egressAnswer(value)
    }

    function test_the_keeper_asks_only_when_told() {
        var keeper = make()
        wait(0)
        compare(apiClient.calls.length, 0, "making it sends nothing")
        verify(!keeper.reading)
        keeper.read()
        compare(apiClient.sent("fetchLiveEgressStatus"), 1)
        compare(apiClient.outsideTickets, 1, "outside any ticket, as the Settings part always read")
        verify(keeper.reading)
        verify(keeper.isOwner)
        verify(keeper.mayProtect)
    }

    function test_the_keeper_lives_with_a_client_that_has_no_live_parts() {
        apiClient = createTemporaryObject(bareMaker, testCase)
        var keeper = make()
        keeper.read()
        compare(apiClient.calls.length, 0, "a client without the read is asked nothing")
        verify(!keeper.reading)
        compare(keeper.protectWord, "")
        verify(!keeper.liveOff)
    }

    function test_reading_ends_at_any_end_of_the_read() {
        var keeper = make()
        keeper.read()
        verify(keeper.reading)
        verify(apiClient.liveEgressLoading, "the client's busy mark is up")
        apiClient.egressAnswer(status("off"))
        verify(!keeper.reading, "a status told")
        keeper.read()
        verify(keeper.reading)
        apiClient.egressAnswer(status("off"))
        verify(!keeper.reading, "the busy flag lowered (an equal answer tells no change)")
        keeper.read()
        apiClient.requestFailed("/api/v1/profiles", "Unexpected profiles response.")
        verify(keeper.reading, "another road's failure is not this read's")
        apiClient.egressInvalid()
        verify(!keeper.reading, "its own failure")
        keeper.read()
        apiClient.egressFail("The Live egress service is unavailable.", { status: 503, code: "LIVE_EGRESS_UNAVAILABLE", retryable: true })
        verify(!keeper.reading, "a refusal")
    }

    function test_the_word_is_the_rule_for_everyone() {
        var keeper = make()
        keeper.read()
        compare(keeper.protectWord, "Checking…")
        compare(keeper.protectTone, "busy")
        apiClient.egressAnswer(status("prefer_protected"))
        compare(keeper.everyoneMode, "prefer_protected")
        compare(keeper.protectWord, "Use the VPN when it works")
        compare(keeper.protectTone, "good")
        readAnswered(status("off", "require_protected"))
        compare(keeper.everyoneMode, "require_protected", "a stronger rule saved for everyone stands")
        compare(keeper.protectWord, "Always use the VPN")
        compare(keeper.protectTone, "good")
        readAnswered(status("off", "off"))
        compare(keeper.everyoneMode, "off")
        compare(keeper.protectWord, "Off")
        compare(keeper.protectTone, "quiet")
        // A failed read with nothing known says nothing.
        apiClient.liveEgressStatus = ({})
        var other = make()
        other.read()
        apiClient.egressFail("The Live egress service is unavailable.", { status: 503, code: "LIVE_EGRESS_UNAVAILABLE", retryable: true })
        compare(other.protectWord, "")
        compare(other.protectTone, "")
    }

    // The server takes the stronger of its own default and the rule saved for everyone, so the
    // row says that one, with its own tone; equally strong, the saved one.
    function test_the_word_is_the_rule_in_force_when_the_servers_own_default_is_stronger() {
        var keeper = make()
        readAnswered(status("require_protected", "off"))
        compare(keeper.everyoneMode, "require_protected", "a saved Off never weakens the server's own default")
        compare(keeper.protectWord, "Always use the VPN")
        compare(keeper.protectTone, "good")
        readAnswered(status("prefer_protected", "off"))
        compare(keeper.everyoneMode, "prefer_protected")
        compare(keeper.protectWord, "Use the VPN when it works")
        compare(keeper.protectTone, "good")
        readAnswered(status("require_protected", "prefer_protected"))
        compare(keeper.everyoneMode, "require_protected")
        compare(keeper.protectWord, "Always use the VPN")
        // The same reckoning as the words file's one function, on the status the keeper holds.
        compare(keeper.everyoneMode, setupWords.everyoneRuleOf(keeper.status).mode)
        readAnswered(status("off"))
        compare(keeper.everyoneMode, "off")
        compare(keeper.protectWord, "Off")
        compare(keeper.protectTone, "quiet")
    }

    // While the server says its VPN is not ready, a rule for everyone that needs it reads in the
    // "needs you" tone, as the set-up page's orange line says; Off, or a ready VPN, as before.
    function test_the_word_needs_you_while_the_rule_for_everyone_needs_a_vpn_that_is_not_ready() {
        var keeper = make()
        var given = status("prefer_protected")
        given.ready = false
        readAnswered(given)
        compare(keeper.protectWord, "Use the VPN when it works")
        compare(keeper.protectTone, "attention")
        given = status("off", "require_protected")
        given.ready = false
        readAnswered(given)
        compare(keeper.protectWord, "Always use the VPN")
        compare(keeper.protectTone, "attention", "the saved rule for everyone stands, and needs the VPN")
        given = status("require_protected", "off")
        given.ready = false
        readAnswered(given)
        compare(keeper.protectWord, "Always use the VPN")
        compare(keeper.protectTone, "attention", "the server's own default stands over a saved Off")
        given = status("off", "off")
        given.ready = false
        readAnswered(given)
        compare(keeper.protectWord, "Off")
        compare(keeper.protectTone, "quiet", "Off needs no VPN")
        readAnswered(status("require_protected"))
        compare(keeper.protectTone, "good", "a ready VPN")
        given = status("require_protected")
        delete given.ready
        readAnswered(given)
        compare(keeper.protectTone, "good", "a status that says nothing of it is not taken as not ready")
        // A change made on the page that leaves the VPN not ready is heard too.
        given = status("prefer_protected")
        given.ready = false
        changedOnThePage(given)
        compare(keeper.protectTone, "attention")
        // Switched off says nothing, in no tone.
        readRefused()
        compare(keeper.protectWord, "")
        compare(keeper.protectTone, "")
    }

    function test_the_word_follows_a_change_made_on_the_page() {
        var keeper = make()
        readAnswered(status("prefer_protected"))
        compare(keeper.protectWord, "Use the VPN when it works")
        changedOnThePage(status("prefer_protected", "require_protected"))
        compare(keeper.protectWord, "Always use the VPN")
        compare(keeper.protectTone, "good")
        var kept = keeper.status
        apiClient.liveEgressStatus.assignments[0].mode = "off"
        compare(kept.assignments[0].mode, "require_protected", "a copy, not the client's own value")
    }

    function test_live_switched_off_reads_from_its_own_read_or_the_pages() {
        var keeper = make()
        readRefused()
        verify(keeper.liveOff)
        verify(!keeper.reading)
        compare(keeper.protectWord, "")
        compare(keeper.offText, "Live TV is switched off on this server.")
        compare(keeper.offLine, "It is switched on in the server's own settings, not from the app.")
        readAnswered(status("off"))
        verify(!keeper.liveOff, "a good read says it is on")
        keeper.liveFound(true)
        verify(keeper.liveOff, "the set-up page found it off")
        compare(keeper.protectWord, "")
        keeper.liveFound(false)
        verify(!keeper.liveOff)
        apiClient.homeRole = "admin"
        compare(keeper.offLine, "", "only the owner is told where it is switched on")
        verify(!keeper.isOwner)
    }

    // The client tells no change when an answer equals the one it holds, and keeps its old
    // answer through a refusal: Live TV switched off and on again answers the same status, and
    // only the busy mark falls. The keeper hears its own read end well all the same.
    function test_live_switched_on_again_is_heard_when_the_answer_is_the_same() {
        var keeper = make()
        readAnswered(status("prefer_protected"))
        verify(!keeper.liveOff)
        compare(keeper.protectWord, "Use the VPN when it works")
        readRefused()
        verify(keeper.liveOff, "the refusal comes after the busy mark fell, and is heard")
        compare(keeper.protectWord, "")
        compare(Object.keys(apiClient.liveEgressStatus).length, 7, "the client kept its old answer")
        var told = 0
        apiClient.liveEgressChanged.connect(function() { told += 1 })
        readAnswered(status("prefer_protected"))
        compare(told, 0, "an equal answer tells no change")
        verify(!keeper.liveOff, "its own read ended well")
        compare(keeper.protectWord, "Use the VPN when it works")
        compare(keeper.protectTone, "good")
    }

    // A read that does not end well leaves "switched off" as it was: an answer of the wrong
    // shape, another refusal, or a read the keeper did not ask for.
    function test_only_its_own_read_that_ends_well_says_live_tv_is_on() {
        var keeper = make()
        readAnswered(status("prefer_protected"))
        readRefused()
        verify(keeper.liveOff)
        keeper.read()
        apiClient.egressInvalid()
        wait(0)
        verify(keeper.liveOff, "an answer of the wrong shape says nothing of Live TV")
        keeper.read()
        apiClient.egressFail("The Live egress service is unavailable.", { status: 503, code: "LIVE_EGRESS_UNAVAILABLE", retryable: true })
        wait(0)
        verify(keeper.liveOff, "a refusal of another kind says nothing of it either")
        apiClient.fetchLiveEgressStatus()                    // someone else's read
        apiClient.egressAnswer(status("prefer_protected"))
        wait(0)
        verify(keeper.liveOff, "a read the keeper did not ask for")
        readAnswered(status("prefer_protected"))
        verify(!keeper.liveOff)
    }

    // The client can refuse a read inside the call itself: the busy mark rises and falls, and
    // the failure is told, all before the call returns.
    function test_a_refusal_told_inside_the_call_is_heard() {
        apiClient = createTemporaryObject(refusingMaker, testCase)
        var keeper = make()
        keeper.read()
        verify(keeper.liveOff)
        verify(!keeper.reading)
        wait(0)
        verify(keeper.liveOff, "still off a turn later")
        apiClient.refuse = false
        readAnswered(status("off"))
        verify(!keeper.liveOff)
    }

    // A sign-out on the way empties what the client held; a read's end after it says nothing.
    function test_a_read_that_ends_in_a_sign_out_says_nothing() {
        var keeper = make()
        readAnswered(status("off"))
        readRefused()
        verify(keeper.liveOff)
        keeper.read()
        apiClient.authToken = ""
        apiClient.liveEgressStatus = ({})
        apiClient.egressAnswer(status("off"))
        verify(!keeper.liveOff, "forgotten at the sign-out")
        compare(keeper.everyoneMode, "off")
    }

    function test_notes_go_at_a_sign_out_a_new_server_or_profile() {
        var keeper = make()
        var told = 0
        keeper.notesChanged.connect(function() { told += 1 })
        keeper.setNote(providerId, profileId, true, false)
        compare(keeper.noteOf(providerId, profileId), "browse")
        verify(told > 0)
        apiClient.authToken = ""
        compare(keeper.noteOf(providerId, profileId), "", "a sign-out")
        apiClient.authToken = "token"
        keeper.setNote(providerId, profileId, true, true)
        compare(keeper.noteOf(providerId, profileId), "watch")
        apiClient.baseUrl = "http://192.168.1.21:44301"
        compare(keeper.noteOf(providerId, profileId), "", "another server")
        keeper.setNote(providerId, profileId, false, false)
        compare(keeper.noteOf(providerId, profileId), "none")
        apiClient.activeProfileId = "profile-2"
        compare(keeper.noteOf(providerId, profileId), "", "another profile")
    }

    function test_a_change_of_rights_alone_keeps_the_notes() {
        var keeper = make()
        keeper.setNote(providerId, profileId, true, false)
        apiClient.capabilities = ["settings_view"]
        verify(!keeper.mayProtect)
        compare(keeper.noteOf(providerId, profileId), "browse")
        apiClient.homeRole = "admin"
        compare(keeper.noteOf(providerId, profileId), "browse")
    }

    // A keeper made after the client already holds the status (Live TV's own page read it
    // first): the client tells no change for an equal answer, so the keeper takes what it finds.
    function test_a_keeper_made_after_the_status_was_read_shows_its_word() {
        apiClient.liveEgressStatus = status("prefer_protected")
        var keeper = make()
        keeper.read()
        apiClient.liveEgressLoading = true
        apiClient.liveEgressLoading = false
        verify(!keeper.reading)
        compare(keeper.everyoneMode, "prefer_protected", "the status already held is taken")
        verify(keeper.protectWord !== "", "the row has its word")
        apiClient.liveEgressStatus = status("off")
        compare(keeper.everyoneMode, "prefer_protected", "a copy, not a window onto the client")
    }
}
