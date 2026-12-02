import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The first start, for the person who runs the server, on the stand-in client of the add-on pages
// and a stand-in for the frame's page stack: it waits on its ground, shows its card only when the
// server runs the add-on store and the choices are not made yet, and otherwise goes to the library
// at once; Continue saves the choices (asking for the server's agreement first) and then turns
// the safe connection on when it was chosen; Not now sends nothing; the refusals; it starts no
// search; the keyboard; going to the library waits for the stack.
TestCase {
    id: testCase
    name: "GlasshouseFirstStart"
    when: windowShown

    // A fresh stand-in for each test; the page and its store find it by this name.
    property var apiClient: null
    property var page: null
    property var stack: null

    Component { id: clientMaker; Support.AddonsClient {} }
    // The frame's page stack: it names its library page, says when it is busy, and notes what
    // replaced the first start.
    Component {
        id: stackMaker
        QtObject {
            property bool busy: false
            property var libraryPage: "LibraryStandIn.qml"
            property var replaced: []
            function replace(item, properties) {
                replaced = replaced.concat([{ item: String(item), properties: properties }])
            }
        }
    }
    Component { id: pageMaker; Addons.FirstStartPage { anchors.fill: parent } }

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    readonly property string conflictSaid: "marketplace preferences changed; reload before retrying"

    function init() {
        apiClient = createTemporaryObject(clientMaker, testCase)
        stack = createTemporaryObject(stackMaker, testCase)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        // The first start never searches the store, whatever the test did.
        if (apiClient !== null) {
            compare(count("storeSearch"), 0, "no search")
            compare(apiClient.sent("startMarketplaceSearch"), 0, "no search")
        }
        if (page !== null) {
            page.destroy()
            page = null
            wait(0)
        }
    }

    // ---- helpers ----

    function pass() {
        for (var i = 0; i < 3; ++i) {
            apiClient.turn()
            wait(0)
        }
    }
    function makePage() {
        page = createTemporaryObject(pageMaker, host, { stackView: stack })
        verify(page !== null)
        pass()
        return page
    }
    // The page, with its one read answered.
    function answered(answer) {
        makePage()
        compare(count("storeSettings"), 1)
        verify(apiClient.storeSettingsArrive(answer === undefined ? apiClient.sampleStoreSettingsFresh() : answer) !== 0)
        pass()
        waitForRendering(page)
        return page
    }
    function child(name) {
        var found = findChild(page, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function shows(name) {
        var found = findChild(page, name)
        return found !== null && found.visible
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function fresh(change) {
        var answer = apiClient.sampleStoreSettingsFresh()
        if (typeof change === "function") {
            change(answer)
        }
        return answer
    }
    // The server's answer to the first start's save: the choices kept, one revision on.
    function savedAnswer(contribution, metering) {
        return fresh(function(answer) {
            answer.settings.revision = 1
            answer.settings.preferences.contribution = contribution
            answer.settings.preferences.metering = metering
            answer.settings.preferences.contribution_disclosure_version = contribution === "off" ? null : 1
        })
    }
    function wentHome() {
        tryVerify(function() { return stack.replaced.length === 1 }, 2000, "went to the library")
        compare(stack.replaced[0].item, "LibraryStandIn.qml")
        compare(stack.replaced[0].properties.sectionFilter, "all")
        compare(stack.replaced[0].properties.stackView, stack)
    }
    function stayed() {
        wait(20)
        compare(stack.replaced.length, 0, "stayed")
    }
    function terms() { return page.termsSheet }
    function up(sheet) { tryVerify(function() { return sheet !== null && sheet.opened }) }
    function down(sheet) { tryVerify(function() { return !sheet.visible }) }

    // ---- when it shows ----

    function test_waits_on_its_ground_with_no_card_before_the_answer() {
        apiClient.setStore({ marketplaceSettings: apiClient.sampleStoreSettingsFresh() })   // another screen's answer
        makePage()
        compare(page.objectName, "marketplaceSetupView")
        verify(shows("welcomeGround"))
        verify(!shows("firstStartCard"), "nothing drawn from the shared answer")
        verify(!shows("marketplaceSetupLoading"))
        var late = child("firstStartLate")
        compare(late.interval, 800)
        late.triggered()
        verify(shows("marketplaceSetupLoading"))
        compare(findChild(child("marketplaceSetupLoading"), "firstStartLoadingWords").text, "Checking the add-on store…")
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettingsFresh()) !== 0)
        pass()
        verify(shows("firstStartCard"))
        verify(!shows("marketplaceSetupLoading"))
    }

    function test_choices_already_made_go_home_without_a_card_data() {
        return [
            { tag: "off", contribution: "off", version: null },
            { tag: "automatic, agreed", contribution: "auto", version: 1 }
        ]
    }
    function test_choices_already_made_go_home_without_a_card(data) {
        answered(fresh(function(answer) {
            answer.settings.revision = 2
            answer.settings.preferences.contribution = data.contribution
            answer.settings.preferences.contribution_disclosure_version = data.version
        }))
        verify(!shows("firstStartCard"))
        wentHome()
        compare(count("storeSettings"), 1)
        compare(count("storeSave"), 0)
    }

    function test_a_server_that_does_not_run_the_store_goes_home() {
        answered(apiClient.sampleStoreSettingsNotSetUp())
        verify(!shows("firstStartCard"))
        wentHome()
    }

    function test_a_fresh_server_shows_the_drawn_card() {
        answered()
        verify(shows("firstStartCard"))
        compare(child("firstStartTitle").text, "Add-ons")
        compare(child("firstStartLine").text, "Elixir can find and download more with add-ons. Choose how the add-on store works for you. You can change this later in Settings.")
        verify(shows("firstStartVpn"))
        verify(!child("firstStartVpnSwitch").checked)
        compare(child("firstStartVpn").title, "Connect the store safely")
        compare(child("firstStartHelpChoice").index, 1, "Automatic")
        compare(child("firstStartHelpChoice").options, ["Off", "Automatic"])
        compare(child("firstStartLimitChoice").index, 0, "Not sure")
        compare(child("firstStartHelpMeans").text, "What this means")
        compare(child("firstStartNothingInstalled").text, "Nothing is installed without you.")
        compare(child("firstStartContinue").text, "Continue")
        compare(child("marketplaceSetupLater").text, "Not now")
        var card = child("firstStartCard")
        compare(card.width, 560)
        verify(card.y >= 24)
        stayed()
    }

    function test_the_safe_connection_row_only_where_the_server_uses_it_data() {
        return [
            { tag: "no safe connection on this server", change: function(answer) { delete answer.provider_setup } },
            { tag: "already on", change: function(answer) {
                answer.provider_setup = { schema_version: 1, revision: 2, enabled: true, consent_current: true,
                                          consent_version: "elixir-marketplace-warp-v1" }
                answer.settings.revision = 1
            } }
        ]
    }
    function test_the_safe_connection_row_only_where_the_server_uses_it(data) {
        answered(fresh(data.change))
        verify(shows("firstStartCard"))
        verify(!shows("firstStartVpn"))
        verify(shows("firstStartHelp"))
    }

    function test_not_now_goes_home_and_sends_nothing() {
        answered()
        mouseClick(child("marketplaceSetupLater"))
        wentHome()
        pass()
        compare(apiClient.requests.length, 1, "the one read only")
    }

    // ---- Continue ----

    function test_continue_with_automatic_asks_for_the_agreement_first() {
        answered()
        mouseClick(child("firstStartContinue"))
        up(terms())
        compare(count("storeSave"), 0, "nothing before the agreement")
        compare(findChild(terms().contentItem, "storeTermsBody").text, apiClient.disclosureWords().contribution)
        compare(findChild(terms().contentItem, "storeTermsAgree").text, "Agree and continue")
        mouseClick(findChild(terms().contentItem, "storeTermsCancel"))
        down(terms())
        pass()
        compare(count("storeSave"), 0, "Cancel sends nothing")
        stayed()
        waitForRendering(page)
        mouseClick(child("firstStartContinue"))
        up(terms())
        mouseClick(findChild(terms().contentItem, "storeTermsAgree"))
        down(terms())
        pass()
        compare(count("storeSave"), 1)
        var sent = apiClient.lastRequest("storeSave").body.preferences
        compare(sent.contribution, "auto")
        compare(sent.contribution_disclosure_version, 1)
        compare(sent.metering, "unknown")
        verify(child("firstStartContinue").busy)
        compare(child("firstStartContinue").text, "Saving…")
        verify(!child("marketplaceSetupLater").enabled)
        verify(apiClient.storeSaved(savedAnswer("auto", "unknown")) !== 0)
        pass()
        wentHome()
        compare(count("storeProvider"), 0)
    }

    function test_continue_with_off_saves_at_once() {
        answered()
        child("firstStartHelpChoice").picked(0)
        compare(child("firstStartHelpChoice").index, 0)
        child("firstStartLimitChoice").picked(2)
        compare(child("firstStartLimitChoice").index, 2)
        compare(count("storeSave"), 0, "a choice alone sends nothing")
        mouseClick(child("firstStartContinue"))
        pass()
        verify(terms() === null || !terms().visible)
        compare(count("storeSave"), 1)
        var sent = apiClient.lastRequest("storeSave").body.preferences
        compare(sent.contribution, "off")
        compare(sent.metering, "metered")
        verify(apiClient.storeSaved(savedAnswer("off", "metered")) !== 0)
        pass()
        wentHome()
    }

    function test_the_switch_asks_for_cloudflares_terms_and_sends_nothing_until_continue() {
        answered()
        child("firstStartHelpChoice").picked(0)
        var toggle = child("firstStartVpnSwitch")
        mouseClick(toggle)
        up(terms())
        compare(findChild(terms().contentItem, "storeTermsAgree").text, "Agree")
        mouseClick(findChild(terms().contentItem, "storeTermsAgree"))
        down(terms())
        pass()
        verify(toggle.checked)
        compare(apiClient.requests.length, 1, "nothing sent")
        // Off again asks nothing.
        waitForRendering(page)
        mouseClick(toggle)
        verify(!toggle.checked)
        verify(!terms().visible)
        mouseClick(toggle)
        up(terms())
        mouseClick(findChild(terms().contentItem, "storeTermsAgree"))
        down(terms())
        waitForRendering(page)
        mouseClick(child("firstStartContinue"))
        pass()
        compare(count("storeSave"), 1)
        verify(apiClient.storeSaved(savedAnswer("off", "unknown")) !== 0)
        pass()
        compare(count("storeProvider"), 1, "then the safe connection")
        compare(apiClient.lastRequest("storeProvider").body.enabled, true)
        stayed()
        var on = savedAnswer("off", "unknown")
        on.provider_setup = { schema_version: 1, revision: 1, enabled: true, consent_current: true,
                              consent_version: "elixir-marketplace-warp-v1" }
        verify(apiClient.storeProviderSaved(on) === 0)
        pass()
        verify(apiClient.storeSettingsArrive(on) !== 0)
        pass()
        wentHome()
    }

    function test_a_failed_turning_on_stays_with_the_reason_and_continue_without_it() {
        answered()
        child("firstStartHelpChoice").picked(0)
        mouseClick(child("firstStartVpnSwitch"))
        up(terms())
        mouseClick(findChild(terms().contentItem, "storeTermsAgree"))
        down(terms())
        waitForRendering(page)
        mouseClick(child("firstStartContinue"))
        pass()
        verify(apiClient.storeSaved(savedAnswer("off", "unknown")) !== 0)
        pass()
        compare(count("storeProvider"), 1)
        verify(apiClient.storeRequestFails("storeProvider", "Provider choice outcome is unconfirmed. Reload before retrying.",
                                           undefined, { status: 500 }) === 0)
        pass()
        verify(apiClient.storeSettingsArrive(savedAnswer("off", "unknown")) !== 0)
        pass()
        stayed()
        compare(child("firstStartVpn").problem,
                "Could not change the safe connection. The server could not say whether it worked. This shows how it is now.")
        compare(child("firstStartContinue").text, "Continue without it")
        waitForRendering(page)
        mouseClick(child("firstStartContinue"))
        wentHome()
        compare(count("storeSave"), 1, "the choices were saved once")
    }

    function test_a_conflict_on_continue_says_look_again() {
        answered()
        child("firstStartHelpChoice").picked(0)
        mouseClick(child("firstStartContinue"))
        pass()
        verify(apiClient.storeSaveFails(conflictSaid, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        stayed()
        compare(child("firstStartFoot").said, "Your choices were changed somewhere else. Look again before saving.")
        var again = child("firstStartLookAgain")
        verify(again.visible)
        compare(again.text, "Look again")
        // The store's own read after a failed save, then "Look again": one read more.
        verify(apiClient.storeSettingsArrive(fresh()) !== 0)
        pass()
        var reads = count("storeSettings")
        waitForRendering(page)
        mouseClick(again)
        pass()
        compare(count("storeSettings"), reads + 1)
        // Someone else made the choices meanwhile: there is nothing left to choose.
        verify(apiClient.storeSettingsArrive(savedAnswer("off", "metered")) !== 0)
        pass()
        wentHome()
    }

    // ---- refusals and failures ----

    function test_a_refused_owner_data() {
        return [
            { tag: "not the one who runs it", status: 403 },
            { tag: "a server that cannot tell who runs it", status: 409 }
        ]
    }
    function test_a_refused_owner(data) {
        makePage()
        if (data.status === 403) {
            verify(apiClient.refuseNotOwner("storeSettings") !== 0)
            pass()
            wentHome()
            verify(!shows("firstStartCard"))
            verify(findChild(page, "addonsPanel") === null || !shows("addonsPanel"))
            compare(apiClient.requests.length, 1)
            return
        }
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        waitForRendering(page)
        verify(shows("firstStartCard"))
        verify(shows("addonsPanel"))
        compare(child("addonsPanel").kind, "ownerNotTold")
        verify(!shows("firstStartChoices"))
        var again = child("firstStartPanelButton")
        mouseClick(again)
        pass()
        compare(count("storeSettings"), 2)
        mouseClick(again)
        pass()
        compare(count("storeSettings"), 2, "once while out")
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        waitForRendering(page)
        mouseClick(child("marketplaceSetupLater"))
        wentHome()
    }

    // A refused Continue asks nothing more; after "Check again" and a good answer the card is back.
    function test_a_refused_continue_then_check_again_shows_the_card() {
        answered()
        child("firstStartHelpChoice").picked(0)
        mouseClick(child("firstStartContinue"))
        pass()
        compare(count("storeSave"), 1)
        verify(apiClient.refuseOwnerNotTold("storeSave") !== 0)
        pass()
        compare(page.form, "refused")
        compare(count("storeSettings"), 1, "no read after the refusal")
        page.checkAgain()
        pass()
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(fresh()) !== 0)
        pass()
        compare(page.form, "card")
        stayed()
    }

    function test_a_continue_refused_as_not_the_owner_goes_home_and_asks_nothing_more() {
        answered()
        child("firstStartHelpChoice").picked(0)
        mouseClick(child("firstStartContinue"))
        pass()
        verify(apiClient.refuseNotOwner("storeSave") !== 0)
        pass()
        wentHome()
        pass()
        compare(count("storeSettings"), 1)
    }

    function test_a_failed_read_offers_try_again_and_not_now() {
        makePage()
        verify(apiClient.storeRequestFails("storeSettings", "database is locked", undefined, { status: 500 }) !== 0)
        pass()
        waitForRendering(page)
        verify(shows("firstStartCard"))
        compare(child("marketplaceSetupFailure").text, "Could not check the add-on store.")
        compare(child("firstStartFailureReason").text, "The server said: “database is locked”.")
        compare(child("marketplaceSetupRetry").text, "Try again")
        verify(shows("marketplaceSetupLater"))
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        compare(count("storeSettings"), 2)
        verify(apiClient.storeSettingsArrive(fresh()) !== 0)
        pass()
        verify(shows("firstStartChoices"))
        stayed()
    }

    // An answer that is not fresh: the client took it, and its live part ran out in the answer's
    // own turn (an answer 30 seconds late), before the request's end.
    function notFreshArrives(answer) {
        verify(apiClient.storeSettingsArrive(answer === undefined ? fresh() : answer) !== 0)
        verify(apiClient.settingsRunOut(), "the live part ran out")
        pass()
        waitForRendering(page)
    }
    function showsFailedForm() {
        verify(shows("firstStartCard"))
        compare(page.form, "failed")
        verify(shows("marketplaceSetupFailure"))
        compare(child("marketplaceSetupFailure").text, "Could not check the add-on store.")
        verify(!shows("firstStartFailureReason"), "no reason to give")
        verify(shows("marketplaceSetupRetry"))
        compare(child("marketplaceSetupRetry").text, "Try again")
        verify(shows("marketplaceSetupLater"))
        compare(child("marketplaceSetupLater").text, "Not now")
        verify(!shows("firstStartChoices"))
    }

    function test_an_answer_that_is_not_fresh_shows_the_failed_form_data() {
        return [
            { tag: "choices not made" },
            { tag: "choices made", made: true }
        ]
    }
    function test_an_answer_that_is_not_fresh_shows_the_failed_form(data) {
        makePage()
        notFreshArrives(data.made === true ? savedAnswer("off", "metered") : fresh())
        stayed()
        showsFailedForm()
        compare(count("storeSettings"), 1)
        compare(count("storeSave"), 0)
        // Not now goes to the library and sends nothing.
        mouseClick(child("marketplaceSetupLater"))
        wentHome()
        pass()
        compare(apiClient.requests.length, 1)
    }

    function test_try_again_after_an_answer_that_is_not_fresh_reads_once_more() {
        makePage()
        notFreshArrives()
        showsFailedForm()
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        compare(count("storeSettings"), 2)
        verify(child("marketplaceSetupRetry").busy)
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        compare(count("storeSettings"), 2, "once while out")
        // Not fresh again: the same form, and nothing more is read by itself.
        notFreshArrives()
        stayed()
        showsFailedForm()
        verify(!child("marketplaceSetupRetry").busy)
        wait(50)
        pass()
        compare(count("storeSettings"), 2)
        // Fresh: the card with its choices.
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        compare(count("storeSettings"), 3)
        verify(apiClient.storeSettingsArrive(fresh()) !== 0)
        pass()
        waitForRendering(page)
        compare(page.form, "card")
        verify(shows("firstStartChoices"))
        compare(child("firstStartHelpChoice").index, 1, "Automatic")
        verify(shows("firstStartVpn"))
        stayed()
    }

    function test_try_again_after_an_answer_that_is_not_fresh_goes_home_when_the_choices_are_made() {
        makePage()
        notFreshArrives()
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        verify(apiClient.storeSettingsArrive(savedAnswer("off", "metered")) !== 0)
        pass()
        wentHome()
        verify(!shows("firstStartChoices"))
    }

    // The reason of a read that failed earlier is not said for an answer that is not fresh.
    function test_a_failed_read_then_an_answer_that_is_not_fresh_says_no_old_reason() {
        makePage()
        verify(apiClient.storeRequestFails("storeSettings", "database is locked", undefined, { status: 500 }) !== 0)
        pass()
        waitForRendering(page)
        compare(child("firstStartFailureReason").text, "The server said: “database is locked”.")
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        notFreshArrives()
        stayed()
        showsFailedForm()
    }

    // "Look again" after a conflict, answered with an answer that is not fresh: the failed form,
    // not the library; "Try again" with a fresh answer brings the card back with the newest draft.
    function test_look_again_answered_not_fresh_shows_the_failed_form() {
        answered()
        child("firstStartHelpChoice").picked(0)
        mouseClick(child("firstStartContinue"))
        pass()
        verify(apiClient.storeSaveFails(conflictSaid, undefined, { status: 409, code: "conflict" }) !== 0)
        pass()
        verify(apiClient.storeSettingsArrive(fresh()) !== 0)
        pass()
        waitForRendering(page)
        mouseClick(child("firstStartLookAgain"))
        pass()
        notFreshArrives()
        stayed()
        showsFailedForm()
        mouseClick(child("marketplaceSetupRetry"))
        pass()
        verify(apiClient.storeSettingsArrive(fresh(function(answer) { answer.settings.revision = 3 })) !== 0)
        pass()
        waitForRendering(page)
        compare(page.form, "card")
        compare(child("firstStartHelpChoice").index, 1, "the draft from the newest answer")
        verify(!shows("firstStartLookAgain"))
        stayed()
        compare(count("storeSave"), 1)
    }

    function test_a_person_the_client_does_not_take_for_the_owner_goes_home_with_nothing_sent() {
        apiClient.activeProfileType = "managed"
        makePage()
        wentHome()
        compare(apiClient.requests.length, 0)
        verify(!shows("firstStartCard"))
    }

    // ---- the keyboard, the stack, a change of rights ----

    function test_the_page_holds_the_keyboard_with_no_ring() {
        answered()
        verify(page.activeFocus)
        verify(!child("firstStartVpnSwitch").activeFocus)
        verify(!child("firstStartContinue").activeFocus)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Escape)
        stayed()
        compare(apiClient.requests.length, 1)
        keyClick(Qt.Key_Tab)
        verify(child("firstStartVpnSwitch").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(child("firstStartHelpChoice").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(child("firstStartHelpMeans").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(child("firstStartLimitChoice").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(child("firstStartContinue").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(child("marketplaceSetupLater").activeFocus)
    }

    function test_the_keyboard_goes_to_the_page_when_the_card_turns_into_a_panel() {
        makePage()
        verify(apiClient.storeRequestFails("storeSettings", "database is locked", undefined, { status: 500 }) !== 0)
        pass()
        waitForRendering(page)
        child("marketplaceSetupRetry").forceActiveFocus()
        keyClick(Qt.Key_Return)
        pass()
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        waitForRendering(page)
        verify(shows("addonsPanel"))
        tryVerify(function() { return page.activeFocus })
    }

    function test_going_home_waits_for_the_stack() {
        stack.busy = true
        answered()
        mouseClick(child("marketplaceSetupLater"))
        wait(30)
        compare(stack.replaced.length, 0)
        stack.busy = false
        wentHome()
        // Going twice is going once.
        page.goHome()
        wait(30)
        compare(stack.replaced.length, 1)
    }

    function test_a_change_of_rights_keeps_the_choices() {
        answered()
        child("firstStartLimitChoice").picked(2)
        child("firstStartHelpChoice").picked(0)
        apiClient.setCapabilities(["settings_view", "settings_manage", "extensions_manage", "server_admin", "secrets_manage"])
        apiClient.sessionStateChanged()
        pass()
        compare(child("firstStartLimitChoice").index, 2)
        compare(child("firstStartHelpChoice").index, 0)
        stayed()
        // No longer the one who runs the server: to the library.
        apiClient.setCapabilities(["settings_view", "settings_manage"])
        apiClient.sessionStateChanged()
        pass()
        wentHome()
    }
}
