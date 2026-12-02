import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The store behind the add-on store's rows in Settings and the first start, alone, on the
// stand-in client of the add-on pages: it reads by the light read only and keeps its own copy,
// reads again only in sight and one read at a time, stops at a refusal, sends one change as one
// request under the pressed control's own ticket and hears its end by that ticket, puts the
// client's answer back after a failed save, turns the safe connection on in one press, sends a
// VPN file once and keeps it nowhere, says a saved VPN file for this visit only, and asks nothing
// while the client empties what it holds. Every timer is triggered by
// hand.
TestCase {
    id: testCase
    name: "GlasshouseStoreSettingsStore"
    when: windowShown

    // A fresh stand-in for each test; the store and the Asks find it by this name.
    property var apiClient: null
    property var store: null
    property var words: null

    Component { id: clientMaker; Support.AddonsClient {} }
    Component { id: storeMaker; Addons.StoreSettingsStore {} }
    Component { id: textMaker; Addons.StoreText {} }
    Component { id: askMaker; Glasshouse.Ask { failWords: "Could not save." } }
    // What the store reads of the VPN file sheet's field: its words and a way to empty it.
    Component {
        id: fieldMaker
        QtObject {
            property string text: ""
            function empty() { text = "" }
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    SignalSpy { id: forgetSpy; signalName: "forgetTyped" }

    readonly property var ownerRights: ["settings_view", "settings_manage", "extensions_manage", "server_admin",
                                        "library_scan", "live_manage", "secrets_manage"]
    readonly property string onSaid: "VPN consent saved. The server will connect using its retained marketplace identity; wait for protected status."
    readonly property string offSaid: "Disconnect requested. The marketplace identity is retained for reconnecting; stopped is not confirmed yet."
    readonly property string conflictSaid: "marketplace preferences changed; reload before retrying"
    readonly property string secretLine: "PrivateKey = kept-nowhere-4f1c"

    function init() {
        failOnWarning(/.?/)
        apiClient = createTemporaryObject(clientMaker, testCase)
        words = createTemporaryObject(textMaker, testCase)
        forgetSpy.clear()
    }
    function cleanup() {
        store = null
    }

    // ---- helpers ----

    function make(props) {
        store = createTemporaryObject(storeMaker, host, props || ({}))
        forgetSpy.target = store
        return store
    }
    // In sight: the store reads by itself.
    function open(props) {
        make(props)
        store.active = true
        pass()
        return store
    }
    // A turn passes: the client's posted ends, then whatever the store left for later.
    function pass() {
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
    }
    // In sight and shown, from the store's own first read.
    function shown(answer, props) {
        open(props)
        verify(apiClient.storeSettingsArrive(answer === undefined ? apiClient.sampleStoreSettings() : answer) !== 0)
        pass()
        compare(store.phase, "shown")
        return store
    }
    function ask(props) {
        return createTemporaryObject(askMaker, testCase, props || ({}))
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        return found
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    // The running sample with some of it changed.
    function sample(change) {
        var answer = apiClient.sampleStoreSettings()
        if (typeof change === "function") {
            change(answer)
        }
        return answer
    }
    function withPreferences(fields, revision) {
        return sample(function(answer) {
            for (var name in fields) {
                answer.settings.preferences[name] = fields[name]
            }
            if (revision !== undefined) {
                answer.settings.revision = revision
            }
        })
    }
    // A store whose safe connection is offered and off.
    function vpnOff(revision) {
        return sample(function(answer) {
            answer.settings.revision = revision === undefined ? 7 : revision
            answer.provider_setup.enabled = false
            answer.provider_setup.consent_current = false
            answer.runtime_status = "not_connected"
            answer.runtime = { phase: "not_connected", participation: null }
            answer.participation_applied = false
        })
    }
    // A store that is not connected and that the server tries to connect again.
    function retryable() {
        return sample(function(answer) {
            answer.runtime_status = "failed"
            answer.runtime = { phase: "failed", participation: null }
            answer.participation_applied = false
            answer.startup = { configured: true, retry_owner_present: true, retry_after_seconds: 30 }
        })
    }
    function plainCopy(value) {
        return JSON.parse(JSON.stringify(value))
    }

    // ---- reading ----

    function test_reads_by_the_light_read_never_the_one_that_empties() {
        make()
        pass()
        compare(store.phase, "loading")
        compare(apiClient.sent("pollMarketplaceSettings"), 0, "nothing is read out of sight")
        store.active = true
        pass()
        compare(apiClient.sent("pollMarketplaceSettings"), 1)
        compare(apiClient.sent("fetchMarketplaceSettings"), 0)
        compare(count("storeSettings"), 1)
        compare(apiClient.lastRequest("storeSettings").polling, true)
        verify(store.readTicket !== 0)
        compare(apiClient.lastRequest("storeSettings").ticket, store.readTicket)
    }

    function test_nothing_is_shown_before_its_own_first_answer() {
        // What the client holds from another screen's read is not this visit's answer.
        apiClient.setStore({ marketplaceSettings: apiClient.sampleStoreSettings() })
        open()
        compare(store.phase, "loading")
        compare(store.settings, null)
        // The answer is told in its own turn; the store waits for its ticket.
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettingsFresh()) !== 0)
        compare(store.settings, null)
        compare(store.phase, "loading")
        pass()
        compare(store.phase, "shown")
        compare(store.settings.revision, 0)
        compare(store.contribution, "auto")
    }

    function test_reads_every_ten_seconds_only_in_sight_and_one_at_a_time() {
        shown(undefined, { repeats: true })
        var clock = timer("storeSettingsTimer")
        compare(clock.interval, 10000)
        verify(clock.running)
        clock.triggered()
        pass()
        compare(count("storeSettings"), 2)
        // A second tick while that read is out sends nothing.
        clock.triggered()
        pass()
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        verify(clock.running, "restarted at the end of the read")
        // Out of sight: nothing.
        store.active = false
        pass()
        verify(!clock.running)
        clock.triggered()
        pass()
        compare(count("storeSettings"), 2)
        // Back in sight: one read at once.
        store.active = true
        pass()
        compare(count("storeSettings"), 3)
    }

    function test_reads_once_when_it_does_not_repeat() {
        shown(undefined, { repeats: false })
        var clock = timer("storeSettingsTimer")
        verify(!clock.running)
        clock.triggered()
        pass()
        compare(count("storeSettings"), 1)
    }

    function test_keeps_its_copy_when_the_client_strips_the_running_state() {
        shown()
        verify(store.fresh)
        verify(apiClient.settingsRunOut())
        pass()
        verify(apiClient.marketplaceSettings.provider_setup === undefined, "the client stripped it")
        compare(store.fresh, false)
        compare(store.phase, "stale")
        verify(store.vpn !== null)
        compare(store.vpn.enabled, true)
        verify(store.startup !== null)
        compare(store.startup.configured, true)
        compare(store.running, "running")
        verify(store.runtime !== null)
        compare(store.settings.revision, 7)
        compare(store.vpnOn, true)
    }

    function test_an_emptied_answer_is_never_taken() {
        shown()
        // Another screen's read that empties the client's answer and tells every screen.
        apiClient.fetchMarketplaceSettings()
        verify(apiClient.marketplaceSettings.settings === undefined)
        pass()
        verify(store.settings !== null)
        compare(store.settings.revision, 7)
        compare(store.vpn.enabled, true)
        compare(store.phase, "shown")
        // The client's emptying of its store slots is not taken either.
        apiClient.emptyStoreSlots("", false)
        pass()
        compare(store.settings.revision, 7)
    }

    function test_refused_by_the_owner_check_says_so_and_stops() {
        open({ repeats: true })
        verify(apiClient.refuseNotOwner("storeSettings") !== 0)
        pass()
        compare(store.phase, "notOwner")
        var clock = timer("storeSettingsTimer")
        verify(!clock.running)
        for (var i = 0; i < 3; ++i) {
            clock.triggered()
            pass()
        }
        compare(count("storeSettings"), 1)
        verify(!store.checkAgain(), "only a server that cannot tell who runs it is asked again")
        pass()
        compare(count("storeSettings"), 1)
    }

    function test_the_set_up_refusal_asks_once_from_check_again() {
        open({ repeats: true })
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        compare(store.phase, "ownerNotTold")
        var clock = timer("storeSettingsTimer")
        clock.triggered()
        pass()
        compare(count("storeSettings"), 1, "the clock does not read after a refusal")
        verify(store.checkAgain())
        verify(!store.checkAgain(), "a second press while the first is out sends nothing")
        pass()
        compare(count("storeSettings"), 2)
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        compare(store.phase, "ownerNotTold")
        clock.triggered()
        pass()
        compare(count("storeSettings"), 2)
        // Told now: the next "Check again" shows the choices.
        verify(store.checkAgain())
        pass()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
    }

    function test_someone_the_client_cannot_ask_for_gets_nothing_sent_data() {
        return [
            { tag: "a managed profile", type: "managed", role: "owner", rights: ownerRights },
            { tag: "a member", type: "account", role: "member", rights: ownerRights },
            { tag: "without the right to manage add-ons", type: "account", role: "owner",
              rights: ["settings_view", "settings_manage", "server_admin", "secrets_manage"] }
        ]
    }
    function test_someone_the_client_cannot_ask_for_gets_nothing_sent(data) {
        apiClient.activeProfileType = data.type
        apiClient.homeRole = data.role
        apiClient.setCapabilities(data.rights)
        open()
        compare(store.canAsk, false)
        compare(store.phase, "notForThisAccount")
        compare(apiClient.requests.length, 0)
        compare(apiClient.sent("pollMarketplaceSettings"), 0)
        verify(!store.checkAgain())
        pass()
        compare(apiClient.requests.length, 0)
    }

    // ---- one change, one request ----

    function test_one_change_is_one_request_with_only_that_change_data() {
        return [
            { tag: "help off", start: { contribution: "auto", contribution_disclosure_version: 1 }, what: "help", value: "off",
              want: { contribution: "off", contribution_disclosure_version: 1 } },
            { tag: "help automatic, with the agreement's version",
              start: { contribution: "off", contribution_disclosure_version: null }, what: "help", value: "auto",
              want: { contribution: "auto", contribution_disclosure_version: 1 } },
            { tag: "limit not sure", start: {}, what: "limit", value: 0, want: { metering: "unknown" } },
            { tag: "limit no", start: { metering: "metered" }, what: "limit", value: 1, want: { metering: "unmetered" } },
            { tag: "limit yes", start: {}, what: "limit", value: 2, want: { metering: "metered" } },
            { tag: "paid support on, with the issuer's version",
              start: { paid_support_consent: false, issuer_disclosure_version: null }, what: "paid", value: true,
              want: { paid_support_consent: true, issuer_disclosure_version: 1 } },
            { tag: "paid support off", start: { paid_support_consent: true, issuer_disclosure_version: 1 }, what: "paid",
              value: false, want: { paid_support_consent: false, issuer_disclosure_version: 1 } }
        ]
    }
    function test_one_change_is_one_request_with_only_that_change(data) {
        var answer = withPreferences(data.start)
        shown(answer)
        var before = plainCopy(answer.settings.preferences)
        var pressed = ask()
        verify(store.change(pressed, data.what, data.value))
        compare(count("storeSave"), 1)
        compare(apiClient.sent("saveMarketplaceSettings"), 1)
        var request = apiClient.lastRequest("storeSave")
        compare(request.ticket, pressed.ticket)
        compare(request.body.expected_revision, 7)
        var sentPrefs = plainCopy(request.body.preferences)
        var wanted = plainCopy(before)
        for (var name in data.want) {
            wanted[name] = data.want[name]
        }
        compare(sentPrefs, wanted)
        compare(Object.keys(sentPrefs).length, 6)
    }

    function test_a_change_ends_by_its_ticket_a_turn_later_when_its_answer_refeeds_every_row() {
        shown()
        var pressed = ask()
        verify(store.change(pressed, "limit", 2))
        verify(store.writing)
        verify(pressed.busy)
        compare(store.limitIndex, 1, "busy on its old value")
        var saved = withPreferences({ metering: "metered" }, 8)
        verify(apiClient.storeSaved(saved) !== 0)
        // Told in the answer's own turn; the end is the ticket's, a turn later.
        verify(store.writing)
        pass()
        compare(store.writing, false)
        compare(store.writeTicket, 0)
        verify(pressed.done)
        compare(pressed.error, "")
        compare(store.settings.revision, 8)
        compare(store.limitIndex, 2)
        verify(store.canWrite)
    }

    function test_a_change_that_never_answers_ends_at_its_limit() {
        shown(undefined, { writeLimit: 60000 })
        var pressed = ask()
        verify(store.change(pressed, "limit", 2))
        var watch = timer("storeSettingsWriteWatch")
        compare(watch.ticket, store.writeTicket)
        watch.triggered()
        pass()
        compare(store.writing, false)
        verify(store.canWrite)
        // A late good answer is still taken.
        verify(apiClient.storeSaved(withPreferences({ metering: "metered" }, 8)) !== 0)
        pass()
        compare(store.settings.revision, 8)
    }

    function test_a_conflict_is_said_on_the_row_and_the_newest_choices_are_shown() {
        shown()
        var pressed = ask()
        verify(store.change(pressed, "limit", 2))
        verify(apiClient.storeSaveFails(conflictSaid, undefined, { status: 409, code: "conflict" }) !== 0)
        verify(apiClient.marketplaceSettings.settings === undefined, "the client emptied its answer")
        pass()
        compare(store.writing, false)
        compare(count("storeSettings"), 2, "one read to fill it again")
        verify(store.refilling)
        compare(pressed.error, words.changedElsewhere)
        compare(store.settings.revision, 7, "the old copy is shown meanwhile")
        compare(store.limitIndex, 1)
        verify(!store.canWrite)
        verify(apiClient.storeSettingsArrive(withPreferences({ metering: "metered", paid_support_consent: true,
                                                               issuer_disclosure_version: 1 }, 9)) !== 0)
        pass()
        compare(store.refilling, false)
        compare(store.settings.revision, 9)
        compare(store.limitIndex, 2)
        compare(store.paidOn, true)
        compare(count("storeSettings"), 2)
        verify(store.canWrite)
    }

    function test_any_failed_save_fills_the_shared_answer_again_for_every_screen() {
        shown()
        var pressed = ask()
        verify(store.change(pressed, "help", "off"))
        verify(apiClient.storeSaveFails("marketplace settings are unavailable", undefined, { status: 500 }) !== 0)
        pass()
        verify(apiClient.marketplaceSettings.settings === undefined)
        verify(pressed.error.indexOf(words.couldNotSave) === 0)
        verify(pressed.error.indexOf("marketplace") < 0, "never the server's sentence with a word of the never-list")
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(typeof apiClient.marketplaceSettings.settings.revision, "number")
        compare(store.phase, "shown")
    }

    // A refused person is told once: no read follows the refusal.
    function test_a_refused_save_asks_nothing_more_data() {
        return [
            { tag: "not the one who runs it", how: "change", status: 403, phase: "notOwner" },
            { tag: "a server that cannot tell who runs it", how: "change", status: 409, phase: "ownerNotTold" },
            { tag: "the step before the safe connection, not the one who runs it", how: "vpn", status: 403,
              phase: "notOwner" },
            { tag: "the step before the safe connection, cannot tell", how: "vpn", status: 409, phase: "ownerNotTold" }
        ]
    }
    function test_a_refused_save_asks_nothing_more(data) {
        shown(data.how === "vpn" ? apiClient.sampleStoreSettingsFresh() : undefined, { repeats: true })
        var pressed = ask()
        if (data.how === "vpn") {
            verify(store.turnVpnOn(pressed))
        } else {
            verify(store.change(pressed, "help", "off"))
        }
        if (data.status === 403) {
            verify(apiClient.refuseNotOwner("storeSave") !== 0)
        } else {
            verify(apiClient.refuseOwnerNotTold("storeSave") !== 0)
        }
        pass()
        compare(count("storeSettings"), 1)
        compare(store.phase, data.phase)
        compare(store.refilling, false)
        verify(!timer("storeSettingsTimer").running)
    }

    // "Try again" on a failed save builds it anew from the copy as it is now: a change made
    // elsewhere meanwhile is kept.
    function test_try_again_after_a_failed_save_builds_it_anew() {
        shown()
        var pressed = ask()
        verify(store.change(pressed, "limit", 2))
        verify(apiClient.storeSaveFails(conflictSaid, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        verify(pressed.offersRetry)
        // While the answer is put back: nothing is sent, and the row says so.
        verify(!pressed.retry())
        compare(pressed.error, words.couldNotSave + " " + words.tryInAMoment)
        compare(count("storeSave"), 1)
        verify(apiClient.storeSettingsArrive(withPreferences({ contribution: "off", paid_support_consent: true,
                                                               issuer_disclosure_version: 1 }, 8)) !== 0)
        pass()
        verify(pressed.retry())
        compare(count("storeSave"), 2)
        var request = apiClient.lastRequest("storeSave")
        compare(request.body.expected_revision, 8)
        compare(request.body.preferences.contribution, "off")
        compare(request.body.preferences.paid_support_consent, true)
        compare(request.body.preferences.metering, "metered")
    }

    function test_a_save_not_sent_says_try_in_a_moment() {
        shown()
        // Another screen's save is out: the client sends no second save.
        apiClient.saveMarketplaceSettings(apiClient.sampleStoreSettings().settings.preferences)
        compare(count("storeSave"), 1)
        var pressed = ask()
        verify(store.change(pressed, "limit", 2))
        pass()
        compare(count("storeSave"), 1)
        compare(pressed.error, words.couldNotSave + " " + words.tryInAMoment)
        compare(store.writing, false)
    }

    function test_only_one_write_at_a_time() {
        shown(retryable())
        var first = ask(), second = ask(), third = ask(), fourth = ask()
        verify(store.change(first, "limit", 2))
        verify(!store.canWrite)
        verify(!store.change(second, "help", "off"))
        verify(!store.turnVpnOff(third))
        verify(!store.canRetry)
        verify(store.retryOffered, "the retry stays offered, not live")
        verify(!store.retry(fourth))
        pass()
        compare(count("storeSave"), 1)
        compare(count("storeProvider"), 0)
        compare(count("storeRetry"), 0)
        compare(second.busy || third.busy || fourth.busy, false)
    }

    function test_the_first_start_saves_its_choices_in_one_request_data() {
        return [
            { tag: "off, not sure", start: {}, help: 0, limit: 0,
              want: { contribution: "off", metering: "unknown", contribution_disclosure_version: null } },
            { tag: "automatic, no limit", start: {}, help: 1, limit: 1,
              want: { contribution: "auto", metering: "unmetered", contribution_disclosure_version: 1 } },
            { tag: "automatic keeps always on", start: { contribution: "on" }, help: 1, limit: 2,
              want: { contribution: "on", metering: "metered", contribution_disclosure_version: 1 } }
        ]
    }
    function test_the_first_start_saves_its_choices_in_one_request(data) {
        var answer = apiClient.sampleStoreSettingsFresh()
        for (var name in data.start) {
            answer.settings.preferences[name] = data.start[name]
        }
        shown(answer, { repeats: false })
        var before = plainCopy(answer.settings.preferences)
        var pressed = ask()
        verify(store.saveFirst(pressed, { help: data.help, limit: data.limit }))
        compare(count("storeSave"), 1)
        var request = apiClient.lastRequest("storeSave")
        compare(request.ticket, pressed.ticket)
        compare(request.body.expected_revision, 0)
        var wanted = plainCopy(before)
        for (var key in data.want) {
            wanted[key] = data.want[key]
        }
        compare(plainCopy(request.body.preferences), wanted)
        verify(!store.saveFirst(ask(), { help: data.help, limit: data.limit }), "one write at a time")
        compare(count("storeSave"), 1)
    }

    function test_always_on_is_shown_as_automatic_and_left_alone() {
        shown(withPreferences({ contribution: "on", contribution_disclosure_version: 1 }))
        compare(store.contribution, "on")
        compare(store.helpIndex, 1)
        verify(store.change(ask(), "limit", 2))
        compare(apiClient.lastRequest("storeSave").body.preferences.contribution, "on")
    }

    function test_the_choices_count_as_made_data() {
        return [
            { tag: "off", prefs: { contribution: "off", contribution_disclosure_version: null }, made: true },
            { tag: "automatic, agreed", prefs: { contribution: "auto", contribution_disclosure_version: 1 }, made: true },
            { tag: "automatic, not agreed", prefs: { contribution: "auto", contribution_disclosure_version: null }, made: false },
            { tag: "always on, agreed", prefs: { contribution: "on", contribution_disclosure_version: 1 }, made: true }
        ]
    }
    function test_the_choices_count_as_made(data) {
        shown(withPreferences(data.prefs))
        compare(store.decisionSaved, data.made)
    }

    function test_the_worked_out_values_follow_the_copy() {
        shown(apiClient.sampleStoreSettingsFresh())
        compare(store.helpIndex, 0, "Automatic, not agreed, is shown as Off")
        compare(store.helpAgreed, false)
        compare(store.limitIndex, 0)
        compare(store.paidOn, false)
        compare(store.configured, true)
        compare(store.offersFreeVpn, true)
        compare(store.vpnOn, false)
        compare(store.vpnAgreed, false)
        compare(store.decisionSaved, false)
        compare(store.retryOffered, true)
        compare(store.mayConnect, true)
        compare(store.agreement.version, 1)
        verify(store.agreement.text.length > 0)
        compare(store.issuer.version, 1)
    }

    // ---- helping others, before the agreement ----

    // Until the server's agreement is recorded, helping shows Off, and every save that is not the
    // help row's own choice of Automatic sends helping off: the server would take Automatic with
    // no agreement, and then refuse the owner's own store work.
    function test_a_change_before_the_agreement_sends_helping_off_data() {
        return [
            { tag: "limit no", how: "limit", value: 1, field: "metering", want: "unmetered" },
            { tag: "paid support on", how: "paid", value: true, field: "paid_support_consent", want: true },
            { tag: "the step before the safe connection", how: "vpn", field: "metering", want: "unknown" }
        ]
    }
    function test_a_change_before_the_agreement_sends_helping_off(data) {
        shown(apiClient.sampleStoreSettingsFresh())
        compare(store.helpAgreed, false)
        compare(store.helpIndex, 0, "shown as Off until agreed")
        compare(store.contribution, "auto", "the stored choice is still told as it is")
        var pressed = ask()
        if (data.how === "vpn") {
            verify(store.turnVpnOn(pressed))
        } else {
            verify(store.change(pressed, data.how, data.value))
        }
        compare(count("storeSave"), 1)
        var sent = apiClient.lastRequest("storeSave").body.preferences
        compare(sent.contribution, "off")
        compare(sent[data.field], data.want)
    }

    function test_automatic_with_the_agreement_is_shown_and_kept() {
        shown(apiClient.sampleStoreSettingsFresh())
        var pressed = ask()
        verify(store.change(pressed, "help", "auto"))
        var sent = apiClient.lastRequest("storeSave").body.preferences
        compare(sent.contribution, "auto")
        compare(sent.contribution_disclosure_version, 1)
        var saved = apiClient.sampleStoreSettingsFresh()
        saved.settings.revision = 1
        saved.settings.preferences.contribution_disclosure_version = 1
        verify(apiClient.storeSaved(saved) !== 0)
        pass()
        compare(store.helpAgreed, true)
        compare(store.helpIndex, 1)
        verify(store.change(ask(), "limit", 2))
        compare(apiClient.lastRequest("storeSave").body.preferences.contribution, "auto", "agreed: kept")
    }

    function test_a_server_not_set_up_and_one_without_the_free_vpn() {
        shown(apiClient.sampleStoreSettingsNotSetUp())
        compare(store.configured, false)
        compare(store.vpn, null)
        compare(store.offersFreeVpn, false)
    }

    // ---- the safe connection ----

    function test_the_safe_connection_on_a_server_never_saved_saves_first_then_turns_on() {
        shown(apiClient.sampleStoreSettingsFresh())
        var pressed = ask()
        verify(store.turnVpnOn(pressed))
        verify(store.preparing)
        verify(store.writing)
        compare(count("storeSave"), 1)
        compare(count("storeProvider"), 0)
        // The choices as they are, but helping off: Automatic is never saved without the agreement.
        var wanted = plainCopy(apiClient.sampleStoreSettingsFresh().settings.preferences)
        wanted.contribution = "off"
        compare(plainCopy(apiClient.lastRequest("storeSave").body.preferences), wanted)
        var saved = apiClient.sampleStoreSettingsFresh()
        saved.settings.revision = 1
        verify(apiClient.storeSaved(saved) !== 0)
        pass()
        compare(store.preparing, false)
        compare(count("storeProvider"), 1)
        verify(pressed.busy)
        var request = apiClient.lastRequest("storeProvider")
        compare(request.ticket, pressed.ticket)
        compare(request.body.enabled, true)
        compare(request.body.consent_version, "elixir-marketplace-warp-v1")
        var answer = apiClient.sampleStoreSettingsFresh()
        answer.settings.revision = 1
        answer.provider_setup = { schema_version: 1, revision: 1, enabled: true, consent_current: true,
                                  consent_version: "elixir-marketplace-warp-v1" }
        apiClient.storeProviderSaved(answer)
        compare(apiClient.marketplaceConnectionNotice, onSaid)
        verify(apiClient.storeSettingsArrive(answer) !== 0)
        pass()
        verify(pressed.done)
        compare(pressed.error, "")
        compare(store.vpnOn, true)
        compare(store.vpnAgreed, true)
        compare(store.writing, false)
    }

    function test_the_safe_connection_when_stale_reads_first() {
        shown(vpnOff())
        verify(apiClient.settingsRunOut())
        pass()
        compare(store.fresh, false)
        var pressed = ask()
        verify(store.turnVpnOn(pressed))
        verify(store.preparing)
        compare(count("storeSettings"), 2)
        compare(count("storeProvider"), 0)
        compare(count("storeSave"), 0)
        verify(apiClient.storeSettingsArrive(vpnOff()) !== 0)
        pass()
        compare(store.preparing, false)
        compare(count("storeProvider"), 1)
        compare(apiClient.lastRequest("storeProvider").ticket, pressed.ticket)
    }

    function test_a_failed_step_before_the_safe_connection_is_said_on_its_row() {
        shown(apiClient.sampleStoreSettingsFresh())
        var pressed = ask()
        verify(store.turnVpnOn(pressed))
        verify(apiClient.storeSaveFails("marketplace settings deadline", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.preparing, false)
        compare(count("storeProvider"), 0)
        verify(pressed.error.indexOf(words.vpnCouldNot) === 0)
        compare(count("storeSettings"), 2, "the failed save is filled again")
    }

    function test_a_failed_step_before_the_safe_connection_offers_try_again() {
        shown(apiClient.sampleStoreSettingsFresh())
        var pressed = ask()
        verify(store.turnVpnOn(pressed))
        verify(apiClient.storeSaveFails("marketplace settings deadline", undefined, { status: 500 }) !== 0)
        pass()
        verify(pressed.offersRetry)
        // While the answer is put back, "Try again" sends nothing and says so.
        verify(store.refilling)
        verify(!pressed.retry())
        compare(pressed.error, words.vpnCouldNot + " " + words.tryInAMoment)
        compare(count("storeSave"), 1)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettingsFresh()) !== 0)
        pass()
        verify(pressed.retry())
        compare(count("storeSave"), 2, "the step before the press, again")
    }

    function test_a_press_turned_away_at_once_offers_try_again() {
        shown(apiClient.sampleStoreSettingsFresh())
        var first = ask(), pressed = ask()
        verify(store.change(first, "limit", 2))
        verify(!store.turnVpnOn(pressed))
        verify(pressed.offersRetry)
    }

    function test_the_safe_connection_not_confirmed_is_said_on_its_row() {
        shown(vpnOff())
        var pressed = ask()
        verify(store.turnVpnOn(pressed))
        compare(count("storeProvider"), 1)
        var answer = vpnOff()
        answer.provider_setup.revision = 4
        apiClient.storeProviderSaved(answer)
        compare(apiClient.marketplaceConnectionNotice, "VPN choice was not confirmed. Reload status before retrying.")
        verify(apiClient.storeSettingsArrive(vpnOff()) !== 0)
        pass()
        compare(pressed.error, words.vpnNotConfirmed)
        verify(!pressed.done)
    }

    function test_turning_the_safe_connection_off_sends_no_version() {
        shown()
        var pressed = ask()
        verify(store.turnVpnOff(pressed))
        var request = apiClient.lastRequest("storeProvider")
        compare(request.body.enabled, false)
        compare(request.body.consent_version, null)
        var call = apiClient.calls.filter(function(one) { return one.name === "saveMarketplaceProviderSetup" })
        compare(call.length, 1)
        compare(call[0].args[1], "")
        var answer = sample(function(given) {
            given.provider_setup.revision = 4
            given.provider_setup.enabled = false
            given.provider_setup.consent_current = false
        })
        apiClient.storeProviderSaved(answer)
        compare(apiClient.marketplaceConnectionNotice, offSaid)
        verify(apiClient.storeSettingsArrive(answer) !== 0)
        pass()
        verify(pressed.done)
        compare(store.vpnOn, false)
    }

    // ---- trying the connection again ----

    function test_try_connecting_again_says_what_the_server_said_data() {
        return [
            { tag: "the server will try", odd: false, requested: true, error: "" },
            { tag: "nothing to try with", odd: false, requested: false, error: "nothingToRetry" },
            { tag: "an answer it could not read", odd: true, requested: true, error: "retryNotConfirmed" }
        ]
    }
    function test_try_connecting_again_says_what_the_server_said(data) {
        shown(retryable())
        verify(store.retryOffered)
        verify(store.canRetry)
        var pressed = ask()
        verify(store.retry(pressed))
        verify(store.writing)
        verify(store.retryOffered, "still offered through its own press")
        if (data.odd) {
            verify(apiClient.succeed(apiClient.pick(["storeRetry"]), ({ requested: true })) === 0)
        } else {
            verify(apiClient.storeRetryAnswers(data.requested) === 0)
        }
        verify(apiClient.storeSettingsArrive(retryable()) !== 0, "the client's own read, under the same ticket")
        pass()
        compare(pressed.error, data.error === "" ? "" : words[data.error])
        compare(pressed.done, data.error === "")
        compare(store.writing, false)
    }

    function test_try_connecting_again_waits_while_the_answer_is_put_back() {
        shown(retryable())
        verify(store.canRetry)
        verify(store.change(ask(), "limit", 2))
        verify(apiClient.storeSaveFails("marketplace settings are unavailable", undefined, { status: 500 }) !== 0)
        pass()
        verify(store.refilling)
        compare(store.writing, false)
        verify(!store.canRetry, "not live while the answer is put back")
        verify(!store.vpnFree())
        verify(apiClient.storeSettingsArrive(retryable()) !== 0)
        pass()
        verify(store.canRetry)
        verify(store.vpnFree())
    }

    function test_a_missing_right_to_try_again_is_said_plainly() {
        shown(retryable())
        var pressed = ask()
        verify(store.retry(pressed))
        verify(apiClient.refuseLacksRight("storeRetry") !== 0)
        pass()
        compare(pressed.error, words.retryCouldNot + " You are not allowed to do this.")
    }

    // ---- the VPN file ----

    function test_the_vpn_file_is_sent_once_and_kept_nowhere() {
        shown()
        var field = createTemporaryObject(fieldMaker, testCase)
        field.text = "[Interface]\n" + secretLine + "\nAddress = 10.0.0.2/32\n\n[Peer]\nPublicKey = abc\n"
        var pressed = ask()
        verify(store.saveFile(pressed, field))
        compare(field.text, "", "emptied at the press")
        compare(count("storeWireguard"), 1)
        compare(apiClient.lastRequest("storeWireguard").body.config, "<hidden>")
        compare(apiClient.lastRequest("storeWireguard").ticket, pressed.ticket)
        // No property of the store holds the text.
        for (var name in store) {
            var value
            try {
                value = store[name]
            } catch (e) {
                continue
            }
            if (typeof value === "string") {
                verify(value.indexOf("kept-nowhere") < 0, name)
            } else if (value !== null && typeof value === "object" && typeof value.objectName !== "string") {
                var said = ""
                try {
                    said = JSON.stringify(value) || ""
                } catch (e2) {
                    said = ""
                }
                verify(said.indexOf("kept-nowhere") < 0, name)
            }
        }
        apiClient.storeWireguardSaved()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        verify(pressed.done)
        verify(store.fileSaved)
        compare(store.writing, false)
    }

    function test_a_vpn_file_the_server_cannot_take_is_never_sent_data() {
        return [
            { tag: "spaces only", given: "   \n  ", said: "fileEmpty" },
            { tag: "too large", given: "x".repeat(262145), said: "fileTooLarge" },
            // The sheet's field holds at most 32767 characters and cuts a longer paste without a
            // word: a text that long may be cut, and is refused as too large.
            { tag: "cut by its field", given: "x".repeat(70000), said: "fileTooLarge" },
            { tag: "as long as its field holds", given: "x".repeat(32767), said: "fileTooLarge" },
            { tag: "holding a null", given: "[Interface]\u0000", said: "fileCannotUse" }
        ]
    }
    function test_a_vpn_file_the_server_cannot_take_is_never_sent(data) {
        shown()
        var field = createTemporaryObject(fieldMaker, testCase)
        field.text = data.given
        var pressed = ask()
        verify(!store.saveFile(pressed, field))
        compare(field.text, "")
        compare(pressed.error, words[data.said])
        pass()
        compare(count("storeWireguard"), 0)
        compare(store.writing, false)
    }

    function test_a_vpn_file_not_confirmed_is_said_on_its_sheet() {
        shown()
        var field = createTemporaryObject(fieldMaker, testCase)
        field.text = "[Interface]\n" + secretLine
        var pressed = ask()
        verify(store.saveFile(pressed, field))
        var answer = { profile: { id: "marketplace-network", scope: "marketplace_network", kind: "wireguard_config",
                                  strict: true, enabled: true }, checks: [], blocker: { code: "no_peer" } }
        apiClient.storeWireguardSaved(answer)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(pressed.error, words.fileNotConfirmed)
        compare(store.fileSaved, false)
    }

    function test_every_sentence_of_the_client_is_known_data() {
        return [
            { tag: "turned on", notice: onSaid, outcome: "on" },
            { tag: "turned off", notice: offSaid, outcome: "off" },
            { tag: "retried", notice: "Retry requested. Existing cleanup and protection checks must finish first.", outcome: "retried" },
            { tag: "nothing to retry", notice: "No configured connection recovery task is running. Check the server's startup configuration.",
              outcome: "nothingToRetry" },
            { tag: "file saved", notice: "Configuration saved. Connection readiness is shown above; the server must select this saved "
                + "marketplace profile. Downloader and extension-HTTP profiles are unchanged.", outcome: "fileSaved" },
            { tag: "vpn not confirmed", notice: "VPN choice was not confirmed. Reload status before retrying.", outcome: "notConfirmed" },
            { tag: "retry not confirmed", notice: "Connection retry was not confirmed. Check live status.", outcome: "notConfirmed" },
            { tag: "file not confirmed", notice: "Connection configuration was not confirmed. Check the server before retrying.",
              outcome: "notConfirmed" },
            { tag: "choices first", notice: "Save marketplace choices and review current VPN consent before continuing.", outcome: "precheck" },
            { tag: "a bounded file", notice: "Paste a bounded, dedicated WireGuard configuration.", outcome: "precheck" },
            { tag: "saving", notice: "Saving VPN choice; protection is not confirmed.", outcome: "" },
            { tag: "nothing", notice: "", outcome: "" }
        ]
    }
    function test_every_sentence_of_the_client_is_known(data) {
        make()
        compare(store.outcomeOf(data.notice), data.outcome)
    }

    // ---- "Saved" for the VPN file: this visit only ----

    // A save that worked shows "Saved" until the rows leave sight or the store starts anew. The
    // server's list of protection profiles leaves the store's own profile out, so nothing is read
    // to know it on a later visit, and nothing of a saved file is said then.
    function saveAFile() {
        var field = createTemporaryObject(fieldMaker, testCase)
        field.text = "[Interface]\n" + secretLine
        var pressed = ask()
        verify(store.saveFile(pressed, field))
        apiClient.storeWireguardSaved()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        verify(pressed.done)
        verify(store.fileSaved)
    }

    function test_a_saved_vpn_file_is_said_until_the_rows_leave_sight() {
        shown(undefined, { repeats: true })
        compare(store.fileSaved, false, "nothing of a saved file before a save")
        saveAFile()
        // Later reads and news change nothing of it.
        apiClient.networkProtectionChanged()
        timer("storeSettingsTimer").triggered()
        pass()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        verify(store.fileSaved)
        // The rows leave sight: it is forgotten, and a new sight says nothing of it.
        store.active = false
        pass()
        compare(store.fileSaved, false)
        store.active = true
        pass()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
        compare(store.fileSaved, false)
        compare(count("profiles"), 0, "the profiles list is never read")
    }

    function test_a_save_that_ends_after_the_rows_left_sight_is_not_said_later() {
        shown(undefined, { repeats: true })
        var field = createTemporaryObject(fieldMaker, testCase)
        field.text = "[Interface]\n" + secretLine
        verify(store.saveFile(ask(), field))
        store.active = false
        pass()
        apiClient.storeWireguardSaved()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.fileSaved, false)
        store.active = true
        pass()
        compare(store.fileSaved, false)
    }

    function test_a_saved_vpn_file_is_forgotten_when_the_store_starts_anew_data() {
        return [
            { tag: "a sign-out", how: "signOut" },
            { tag: "another person", how: "person" }
        ]
    }
    function test_a_saved_vpn_file_is_forgotten_when_the_store_starts_anew(data) {
        shown(undefined, { repeats: true })
        saveAFile()
        if (data.how === "signOut") {
            apiClient.signOut()
        } else {
            apiClient.changeSession({ session_id: "s2", home_id: "home-1", active_profile_id: "profile-2",
                                      active_profile_name: "Riley", active_profile_type: "account", role: "owner",
                                      capabilities: ownerRights, capability_revision: 1 })
        }
        pass()
        compare(store.fileSaved, false)
    }

    function test_the_profiles_list_is_never_read() {
        open({ repeats: true })
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        store.active = false
        pass()
        store.active = true
        pass()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(count("profiles"), 0)
        compare(apiClient.sent("fetchNetworkProtectionProfiles"), 0)
        // Nothing to set: the store has no switch for reading it, nor a ticket or a watch for it.
        compare(store.readsFile, undefined)
        compare(store.fileTicket, undefined)
        compare(findChild(store, "storeVpnFileReadWatch"), null)
    }

    // ---- a sign-out, another person, the client's emptying ----

    function test_a_sign_out_forgets_and_a_sign_in_starts_anew() {
        shown()
        apiClient.signOut()
        pass()
        compare(store.phase, "signedOut")
        compare(store.settings, null)
        compare(store.vpn, null)
        compare(store.startup, null)
        compare(store.readTicket, 0)
        verify(forgetSpy.count >= 1)
        compare(count("storeSettings"), 1)
        var forgotten = forgetSpy.count
        apiClient.changeSession({ session_id: "s2", home_id: "home-1", active_profile_id: "profile-1",
                                  active_profile_name: "Sam", active_profile_type: "account", role: "owner",
                                  capabilities: ownerRights, capability_revision: 1 })
        apiClient.authToken = "token-2"
        pass()
        verify(forgetSpy.count > forgotten)
        compare(store.phase, "loading")
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
    }

    function test_another_person_starts_anew() {
        shown()
        apiClient.changeSession({ session_id: "s2", home_id: "home-1", active_profile_id: "profile-2",
                                  active_profile_name: "Riley", active_profile_type: "account", role: "owner",
                                  capabilities: ownerRights, capability_revision: 1 })
        pass()
        verify(forgetSpy.count >= 1)
        compare(store.phase, "loading")
        compare(store.settings, null)
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
        // The same person with new rights: nothing here; the next read decides.
        var forgotten = forgetSpy.count
        apiClient.changeSession({ session_id: "s2", home_id: "home-1", active_profile_id: "profile-2",
                                  active_profile_name: "Riley", active_profile_type: "account", role: "owner",
                                  capabilities: ownerRights, capability_revision: 2 })
        pass()
        compare(forgetSpy.count, forgotten)
        compare(store.phase, "shown")
        compare(count("storeSettings"), 2)
    }

    // A change of person the client did not cut its requests for: the old person's save ends,
    // and then the new person's read goes out.
    function test_another_person_while_a_save_is_out_reads_when_it_ends() {
        shown(undefined, { repeats: true })
        verify(store.change(ask(), "limit", 2))
        apiClient.changeSession({ session_id: "s2", home_id: "home-1", active_profile_id: "profile-2",
                                  active_profile_name: "Riley", active_profile_type: "account", role: "owner",
                                  capabilities: ownerRights, capability_revision: 1 })
        pass()
        compare(store.phase, "loading")
        compare(count("storeSettings"), 1)
        verify(apiClient.storeSaved(sample()) !== 0)
        pass()
        compare(store.writing, false)
        compare(count("storeSettings"), 2, "the new person's read")
        compare(store.settings, null, "the old person's answer is not taken")
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
    }

    // The same person, whose rights arrive later: read then.
    function test_rights_given_later_read_again() {
        apiClient.setCapabilities(["settings_view", "settings_manage", "extensions_manage", "secrets_manage"])
        open()
        compare(store.phase, "notForThisAccount")
        compare(count("storeSettings"), 0)
        apiClient.setCapabilities(ownerRights)
        pass()
        compare(count("storeSettings"), 1)
        compare(store.phase, "loading")
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
    }

    function test_nothing_is_asked_while_the_client_empties_its_store() {
        shown(undefined, { repeats: true })
        var sent = apiClient.requests.length
        // The client's own emptying, inside its window: a request asked for there is turned away.
        apiClient.emptyStoreSlots("Signed out.", false)
        compare(apiClient.refused.length, 0)
        compare(apiClient.requests.length, sent)
        pass()
        compare(apiClient.refused.length, 0)
        compare(apiClient.requests.length, sent)
        // The whole sign-out road.
        apiClient.signOut()
        compare(apiClient.refused.length, 0)
        compare(apiClient.requests.length, sent)
        pass()
        compare(apiClient.refused.length, 0)
        compare(apiClient.requests.length, sent)
    }

    // ---- reads that do not end well ----

    // A read the client turned away because another screen's read was out waits for that read
    // to end, and is not counted as a failure.
    function test_a_read_turned_away_by_another_screens_read_waits_for_it() {
        apiClient.pollMarketplaceSettings()
        open()
        compare(count("storeSettings"), 1, "only the other screen's read")
        compare(store.readTicket, 0)
        timer("storeSettingsRetryTimer").triggered()
        pass()
        compare(store.phase, "loading")
        compare(count("storeSettings"), 1)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) === 0, "the other screen's read had no ticket")
        pass()
        compare(count("storeSettings"), 2, "its own read, once the other ended")
        verify(store.readTicket !== 0)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
    }

    function test_a_read_waiting_for_another_screens_read_gives_up_at_its_limit() {
        // Another screen's read that empties is out, so the client sends no poll.
        apiClient.fetchMarketplaceSettings()
        open()
        compare(count("storeSettings"), 1, "only the other screen's read")
        compare(store.readTicket, 0)
        compare(store.phase, "loading")
        compare(timer("storeSettingsRetryTimer").running, false)
        var limit = timer("storeSettingsClientWait")
        compare(limit.interval, store.readLimit)
        verify(limit.running)
        limit.triggered()
        pass()
        compare(store.phase, "failed")
        compare(store.failure, "")
        // The other screen's read ends (it had no ticket); then "Try again" asks once.
        apiClient.storeSettingsArrive(apiClient.sampleStoreSettings())
        compare(apiClient.out.length, 0)
        pass()
        verify(store.checkAgain())
        pass()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
    }

    function test_a_first_read_that_fails_says_why_and_a_later_one_keeps_what_is_shown() {
        open({ repeats: true })
        verify(apiClient.storeRequestFails("storeSettings", "Operation canceled", { status: 0 }) !== 0)
        pass()
        compare(store.phase, "failed")
        compare(store.failure, "The server did not answer.")
        verify(store.checkAgain())
        pass()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
        timer("storeSettingsTimer").triggered()
        pass()
        verify(apiClient.storeRequestFails("storeSettings", "marketplace settings are unavailable", { status: 500 }) !== 0)
        pass()
        compare(store.phase, "stale")
        compare(store.settings.revision, 7)
    }

    function test_a_read_that_never_answers_is_let_go_at_its_limit() {
        open({ readLimit: 60000 })
        var watch = timer("storeSettingsReadWatch")
        compare(watch.ticket, store.readTicket)
        watch.triggered()
        pass()
        compare(store.readTicket, 0)
        compare(store.phase, "failed")
        compare(store.failure, "The server did not answer.")
        // Its late answer is taken as news.
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(store.phase, "shown")
        compare(store.settings.revision, 7)
    }
}
