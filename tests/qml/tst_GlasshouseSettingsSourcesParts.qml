import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The add-ons, the sources and the add-on store of the rebuilt Settings screen, with their real
// store, on a stand-in client: what they ask for and when, that a switch waits for the server
// and turning a source off asks first, that a look for new add-ons that reached no list is not
// called done, that "Manage add-ons…" and "Check for new add-ons" are the owner's, and that the
// sources' switches are live for the owner only.
TestCase {
    id: testCase
    name: "GlasshouseSettingsSourcesParts"
    when: windowShown

    Support.SettingsClient { id: apiClient }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A stand-in for the page stack: it notes what was pushed, and its frame notes the places
    // it was asked to open.
    property var pushed: []
    property var opened: []
    Item {
        id: standInFrame
        function open(id) { testCase.opened = testCase.opened.concat([id]) }
    }
    // A frame that cannot open a place. An Item, as the page's `frame` is typed one.
    Item { id: frameThatCannotOpen }
    property var stack: ({
        push: function(page, properties) {
            var all = testCase.pushed.slice()
            all.push({ page: String(page), properties: properties })
            testCase.pushed = all
        },
        frame: standInFrame
    })

    Component {
        id: sourcesGroup
        Settings.SettingsPane {
            groupId: "sources"
            Settings.SourcesAddonsPart {}
            Settings.SourcesStorePart {}
        }
    }
    // The whole group, as the real one is: with where new titles come from, which reads the same record.
    Component {
        id: wholeGroup
        Settings.SettingsPane {
            groupId: "sources"
            Settings.SourcesAddonsPart {}
            Settings.SourcesRoutingPart {}
            Settings.SourcesStorePart {}
        }
    }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "sources"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": sourcesGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    // Fixed "now" for the time words: 2026-11-20 18:00 UTC.
    readonly property double now: Date.parse("2026-11-20T18:00:00Z")

    // The source in the stand-in's find/preferences answer (fixtures S15/preferences.json).
    function torrentio(change) {
        return Object.assign({
            providerId: "5e52fad5-8e15-533d-941c-b93f880adb32",
            extensionId: "elx:standinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/torrentio-source",
            extensionName: "Torrentio",
            instanceId: "d98c6e9c-0fd3-54d7-80d2-1d1719911a70",
            instanceName: "Torrentio",
            capability: "acquisition.candidate_provider",
            implementation: "torrentio_stremio",
            healthState: "healthy",
            enabled: true, extensionEnabled: true, instanceEnabled: true,
            mediaTypes: ["movie", "series", "anime"],
            actions: ["search"],
            label: "Torrentio (torrentio_stremio)",
            lastHealthcheckAt: "2026-11-20T17:45:00Z",
            readinessPhase: "driver_ready", readinessDetail: null, lastReadinessCheckedAt: "2026-11-20T17:45:00Z",
            lastError: null,
            sourceModules: []
        }, change || ({}))
    }
    // A source of a streams add-on.
    function streams(change) {
        return Object.assign(torrentio({
            providerId: "11111111-2222-3333-4444-555555555555",
            extensionId: "elixir.cloudstream", extensionName: "CloudStream",
            instanceId: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", instanceName: "default",
            capability: "acquisition.stream_candidate_provider",
            mediaTypes: ["movie", "series"], label: "default (cloudstream)"
        }), change || ({}))
    }
    function sourcesAre(list) { return { preferences: {}, sourceSuiteProviders: list } }
    readonly property string torrentioId: "d98c6e9c-0fd3-54d7-80d2-1d1719911a70"
    readonly property string streamsId: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.mediaManagerPreferences = ({})
        apiClient.extensionsLastRefreshedAt = ""
        apiClient.extensionsLastRefreshSuccessAt = ""
        apiClient.extensionsLastRefreshError = ""
        pushed = []
        opened = []
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The page with the group open. Unless `waiting`, the sources are in (these, or Torrentio)
    // and so is when Elixir last looked (two hours ago, and it worked).
    function makePage(list, waiting) {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        page.sources.clock = function() { return testCase.now }
        // The group's own request and the page's are one: one request for the sources.
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(apiClient.outsideTickets, 0)
        if (waiting !== true) {
            apiClient.says({ mediaManagerPreferences: sourcesAre(list === undefined ? [torrentio()] : list) })
            apiClient.settleFacts()
            lookIs("2026-11-20T16:00:00Z", "2026-11-20T16:00:00Z", "")
        }
        waitForRendering(page)
        return page
    }
    // A catalogue answer: its three times, then the ticket's own answer.
    function lookIs(tried, worked, error) {
        apiClient.extensionsLastRefreshedAt = tried
        apiClient.extensionsLastRefreshSuccessAt = worked
        apiClient.extensionsLastRefreshError = error || ""
        return apiClient.answer(undefined, apiClient.ticketOf("fetchExtensionsCatalog"))
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:sources").item }
    function row(page, name) { return child(group(page), "setting:" + name) }
    function line(page, id) { return child(group(page), "sourceLine:" + id) }
    function bring(page, name) {
        verify(group(page).reveal(name))
        waitForRendering(page)
    }
    function sheetUp(page) { tryVerify(function() { return page.sheet.opened }) }
    function sheetDown(page) { tryVerify(function() { return !page.sheet.visible }) }

    function test_every_row_of_the_index_is_built_with_its_words_in_order() {
        var page = makePage()
        var names = ["sources.manage", "sources.check", "sources.list", "sources.store"]
        var sections = page.index.group("sources").sections
        var listed = []
        for (var s = 0; s < sections.length; ++s) {
            if (sections[s].id !== "where-new-titles-come-from") {      // another part's rows
                listed = listed.concat(sections[s].rows)
            }
        }
        // the add-on store's other rows show once the store has answered (their own test)
        compare(listed, names.concat(["sources.store-vpn", "sources.store-help", "sources.store-limit", "sources.store-paid",
                                      "sources.store-file", "sources.store-details"]))
        for (var i = 0; i < names.length; ++i) {
            var one = row(page, names[i])
            verify(one.visible, names[i] + " is shown")
            compare(one.title, page.index.row(names[i]).title)
            compare(one.help, page.index.row(names[i]).help)
        }
        // the sections come in the index's order, top to bottom
        var top = function(name) { return child(group(page), "section:" + name).mapToItem(group(page).contentItem, 0, 0).y }
        verify(top("add-ons") < top("your-sources"))
        verify(top("your-sources") < top("the-add-on-store"))
        compare(child(group(page), "paneTitle").text, "Add-ons & sources")
        compare(child(row(page, "sources.manage"), "manageAddOns").text, "Open…")
        compare(child(row(page, "sources.check"), "lookNow").text, "Look now")
        compare(apiClient.sent("setExtensionInstanceEnabled"), 0)       // showing changes nothing
        compare(apiClient.sent("refreshExtensionsCatalog"), 0)
    }

    function test_an_admin_who_is_not_the_owner_gets_no_store_block() {
        apiClient.homeRole = "admin"
        var page = makePage()
        verify(row(page, "sources.list").visible)
        verify(!row(page, "sources.check").visible)                      // looking for add-ons is the owner's
        verify(!row(page, "sources.manage").visible)                     // Add-ons is the owner's
        verify(!row(page, "sources.store").visible)
        verify(!child(group(page), "section:the-add-on-store").visible)
        verify(!page.storeSettings.active)                               // nothing is read for the store's rows
        verify(!child(group(page), "storeSettingsNotice").visible)
    }

    function test_check_for_new_add_ons_is_the_owners() {
        apiClient.homeRole = "admin"
        var page = makePage()
        compare(page.index.row("sources.check").who, "owner")
        verify(!row(page, "sources.check").visible)
        verify(!child(group(page), "section:add-ons").visible)
        compare(apiClient.sent("refreshExtensionsCatalog"), 0)
        apiClient.homeRole = "owner"
        verify(row(page, "sources.check").visible)
    }

    // The line under the list for anyone but the owner is the sources' store's, with its other words.
    function test_the_owner_only_line_is_the_sources_stores() {
        apiClient.homeRole = "admin"
        var page = makePage([torrentio()])
        compare(page.sources.ownerOnlyWords, "Only the person who runs this server can change this.")
        compare(row(page, "sources.list").detail, page.sources.ownerOnlyWords)
    }

    function test_the_sources_switches_are_live_for_the_owner_only() {
        apiClient.homeRole = "admin"
        var page = makePage([torrentio(), streams({ enabled: false, instanceEnabled: false, extensionEnabled: false })])
        var list = row(page, "sources.list")
        compare(list.detail, "Only the person who runs this server can change this.")
        var on = child(line(page, torrentioId), "sourceSwitch:" + torrentioId)
        var off = child(line(page, streamsId), "sourceSwitch:" + streamsId)
        verify(on.checked)                                              // each shows how it is
        verify(!off.checked)
        verify(!on.enabled)                                             // and is not live
        verify(!off.enabled)
        bring(page, "sources.list")
        mouseClick(on)
        mouseClick(off)
        wait(20)
        verify(!page.sheet.visible)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 0)
        // no words point at a row the admin does not see
        compare(child(line(page, streamsId), "subRowDetail").text, "Finds streams of movies and TV shows")
        // the owner gets them live, with no such line
        apiClient.homeRole = "owner"
        verify(on.enabled)
        compare(list.detail, "")
        compare(child(line(page, streamsId), "subRowDetail").text, "Finds streams of movies and TV shows\nTurn its add-on on in Manage add-ons first.")
    }

    function test_someone_who_may_not_change_settings_does_not_get_the_group() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        waitForRendering(page)
        verify(findChild(page, "settingsGroup:sources") === null)
        verify(page.opened !== "sources")
        compare(apiClient.sent("fetchManagerPreferences"), 0)
        compare(apiClient.sent("fetchExtensionsCatalog"), 0)
    }

    function test_the_sources_wait_for_the_server_and_a_failed_load_can_be_tried_again() {
        var page = makePage(undefined, true)
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.visible && child(notice, "loadNoticeLoading").visible })
        compare(child(notice, "loadNoticeLoading").text, "Loading your sources…")
        verify(!row(page, "sources.list").visible)            // no made-up list meanwhile
        verify(!child(group(page), "section:your-sources").visible)
        verify(row(page, "sources.check").visible)            // the rest of the group can be used
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchManagerPreferences"))
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not load your sources. The server did not answer.")
        verify(!row(page, "sources.list").visible)
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        mouseClick(child(notice, "loadNoticeAgain"))           // busy: a second press asks for nothing
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.answer(undefined, apiClient.ticketOf("fetchManagerPreferences"))
        verify(!notice.visible)
        verify(row(page, "sources.list").visible)
    }

    function test_no_sources_says_so_in_one_line() {
        var page = makePage([])
        var list = row(page, "sources.list")
        verify(list.visible)
        verify(child(list, "sourcesEmpty").visible)
        compare(child(list, "sourcesEmpty").text, "No sources yet. Add-ons you install can add some.")
        verify(findChild(list, "sourceLine:" + torrentioId) === null)
    }

    function test_each_source_has_a_line_with_what_it_finds_its_state_and_a_switch() {
        var page = makePage([
            torrentio(),
            streams({ healthState: "unhealthy", lastError: "Missing required secrets: instance:aaaa:api_key." })
        ])
        var list = row(page, "sources.list")
        verify(!child(list, "sourcesEmpty").visible)
        var good = line(page, torrentioId), bad = line(page, streamsId)
        // by name: CloudStream comes before Torrentio
        verify(bad.mapToItem(list, 0, 0).y < good.mapToItem(list, 0, 0).y)
        compare(child(good, "subRowTitle").text, "Torrentio")
        compare(child(good, "subRowDetail").text, "Finds downloads of movies, TV shows and anime")
        compare(child(good, "statusWord").text, "Working")
        compare(child(good, "sourceState").tone, "good")
        verify(!child(good, "subRowProblem").visible)
        verify(child(good, "sourceSwitch:" + torrentioId).checked)
        verify(child(good, "sourceSwitch:" + torrentioId).enabled)
        compare(child(bad, "subRowTitle").text, "CloudStream")
        compare(child(bad, "subRowDetail").text, "Finds streams of movies and TV shows")
        compare(child(bad, "statusWord").text, "Needs an account")
        compare(child(bad, "sourceState").tone, "attention")
        verify(child(bad, "subRowProblem").visible)
        compare(child(bad, "subRowProblem").text, "It needs an account or a key before it can look for anything.")
        compare(child(good, "sourceSwitch:" + torrentioId).label, "Use Torrentio")
    }

    function test_a_source_the_switch_cannot_change_says_why_and_sends_nothing() {
        var page = makePage([torrentio({ extensionEnabled: false, enabled: false })])
        var one = line(page, torrentioId)
        var toggle = child(one, "sourceSwitch:" + torrentioId)
        verify(!toggle.enabled)
        compare(child(one, "statusWord").text, "Off")
        compare(child(one, "subRowDetail").text, "Finds downloads of movies, TV shows and anime\nTurn its add-on on in Manage add-ons first.")
        compare(child(one, "subRowProblem").text, "Its add-on is turned off.")
        bring(page, "sources.list")
        mouseClick(toggle)
        wait(20)
        verify(!page.sheet.visible)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 0)
    }

    function test_turning_a_source_off_asks_first_and_waits_for_the_server() {
        var page = makePage([torrentio(), streams()])
        var one = line(page, torrentioId)
        var toggle = child(one, "sourceSwitch:" + torrentioId)
        bring(page, "sources.list")
        mouseClick(toggle)
        sheetUp(page)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 0)        // nothing before the answer
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Turn off Torrentio?")
        compare(child(page.sheet.contentItem, "confirmMessage").text,
                "Elixir will stop using Torrentio to find downloads of movies, TV shows and anime, for everyone on this server. You can turn it back on here at any time.")
        compare(child(page.sheet.contentItem, "confirmAccept").text, "Turn off")
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        sheetDown(page)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 0)        // refusing sends nothing
        verify(toggle.checked)
        waitForRendering(page)
        mouseClick(toggle)
        sheetUp(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetDown(page)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        compare(JSON.stringify(apiClient.last("setExtensionInstanceEnabled").args), JSON.stringify([torrentioId, false]))
        compare(apiClient.outsideTickets, 0)
        verify(toggle.checked)                                            // not flipped by the click
        verify(toggle.busy)
        waitForRendering(page)
        mouseClick(toggle)                                                // busy: nothing, not even a question
        wait(20)
        verify(!page.sheet.visible)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        verify(!child(one, "subRowSaved").visible)
        // the client asks for the sources again under the same ticket; then the ticket is answered
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio({ enabled: false, instanceEnabled: false }), streams()]) })
        apiClient.answer()
        verify(!toggle.checked)
        verify(!toggle.busy)
        compare(child(one, "statusWord").text, "Off")
        verify(child(one, "subRowSaved").visible)
        verify(!child(line(page, streamsId), "subRowSaved").visible)    // "Saved" beside the line that changed
        verify(!child(row(page, "sources.list"), "rowSaved").visible)
    }

    function test_turning_a_source_on_asks_nothing_and_a_refusal_is_said_in_plain_words() {
        var page = makePage([torrentio({ enabled: false, instanceEnabled: false })])
        var one = line(page, torrentioId)
        var toggle = child(one, "sourceSwitch:" + torrentioId)
        verify(!toggle.checked)
        bring(page, "sources.list")
        mouseClick(toggle)
        wait(20)
        verify(!page.sheet.visible)
        compare(JSON.stringify(apiClient.last("setExtensionInstanceEnabled").args), JSON.stringify([torrentioId, true]))
        apiClient.answer("missing required secrets: instance:d98c6e9c:api_key")
        verify(!toggle.checked)
        verify(!toggle.busy)
        compare(child(one, "subRowFailureText").text, "Could not turn this source on. It needs an account or a key first. Add it in Manage add-ons.")
        verify(!child(one, "subRowSaved").visible)
        // a failure the store has no words for is given as the server's, marked as such
        waitForRendering(page)
        mouseClick(child(one, "subRowTryAgain"))
        wait(20)
        verify(!page.sheet.visible)                                       // turning on asks nothing, again
        compare(apiClient.sent("setExtensionInstanceEnabled"), 2)
        compare(JSON.stringify(apiClient.last("setExtensionInstanceEnabled").args), JSON.stringify([torrentioId, true]))
        apiClient.answer("database is locked")
        compare(child(one, "subRowFailureText").text, "Could not turn this source on. The server said: \u201Cdatabase is locked\u201D.")
        waitForRendering(page)
        mouseClick(child(one, "subRowTryAgain"))
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.answer()
        verify(toggle.checked)
        verify(!child(one, "subRowFailure").visible)
        verify(!child(one, "subRowTryAgain").visible)
        verify(child(one, "subRowSaved").visible)
    }

    function test_trying_again_to_turn_a_source_off_asks_again() {
        var page = makePage([torrentio()])
        var one = line(page, torrentioId)
        bring(page, "sources.list")
        mouseClick(child(one, "sourceSwitch:" + torrentioId))
        sheetUp(page)
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetDown(page)
        apiClient.answer("database is locked")
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        waitForRendering(page)
        mouseClick(child(one, "subRowTryAgain"))
        sheetUp(page)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)        // nothing before the answer
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Turn off Torrentio?")
        mouseClick(child(page.sheet.contentItem, "confirmAccept"))
        sheetDown(page)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 2)
        compare(JSON.stringify(apiClient.last("setExtensionInstanceEnabled").args), JSON.stringify([torrentioId, false]))
    }

    function test_a_sources_line_says_its_problem_in_plain_words_and_the_servers_quietly() {
        var page = makePage([torrentio({ healthState: "unhealthy", lastError: "error sending request for url (https://example.test/manifest.json)" })])
        var one = line(page, torrentioId)
        compare(child(one, "subRowProblem").text, "It is not working right now.")
        verify(child(one, "subRowFine").visible)
        compare(child(one, "subRowFine").text, "The server said: \u201Cerror sending request for url (https://example.test/manifest.json)\u201D.")
        verify(child(one, "subRowProblem").text.indexOf("https") < 0)
        // nothing more to say: no grey line
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio({ healthState: "unhealthy", lastError: "Provider health is unhealthy." })]) })
        verify(!child(line(page, torrentioId), "subRowFine").visible)
    }

    function test_looking_for_new_add_ons_is_busy_once_and_says_when_it_looked() {
        var page = makePage()
        var check = row(page, "sources.check")
        compare(child(check, "rowDetail").text, "Last looked 2 hours ago.")
        compare(check.detailTone, "")
        var button = child(check, "lookNow")
        var ask = child(group(page), "lookAsk")
        compare(ask.patience, 45000)
        compare(ask.stillGoing, "Still looking. This can take a minute.")
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 1)
        compare(apiClient.outsideTickets, 0)
        verify(button.busy)
        compare(button.text, "Looking…")
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 1)          // a second press asks nothing
        apiClient.extensionsLastRefreshedAt = "2026-11-20T18:00:00Z"
        apiClient.extensionsLastRefreshSuccessAt = "2026-11-20T18:00:00Z"
        apiClient.answer()
        verify(!button.busy)
        compare(button.text, "Done")
        compare(child(check, "rowDetail").text, "Last looked just now.")
        verify(!child(check, "rowProblem").visible)
        verify(!child(check, "rowSaved").visible)                       // the button says it once
    }

    function test_a_look_that_reached_no_list_is_not_called_done() {
        var page = makePage()
        var check = row(page, "sources.check")
        var button = child(check, "lookNow")
        mouseClick(button)
        apiClient.extensionsLastRefreshedAt = "2026-11-20T18:00:00Z"
        apiClient.extensionsLastRefreshError = "registry unreachable"
        apiClient.answer()                                               // a good answer all the same
        verify(!button.done)
        compare(button.text, "Look now")
        verify(child(check, "rowProblem").visible)
        compare(child(check, "rowProblemText").text, "The last look just now could not reach the add-on list.")   // the store's words alone
        compare(child(check, "rowDetail").text, "Last looked 2 hours ago.")   // said once, as the problem
        waitForRendering(page)
        mouseClick(child(check, "rowTryAgain"))
        compare(apiClient.sent("refreshExtensionsCatalog"), 2)
        // a plain failure keeps the store's words and the reason
        apiClient.answer("Connection refused")
        compare(child(check, "rowProblemText").text, "Could not look for new add-ons. The server did not answer.")
    }

    function test_an_earlier_failed_look_is_said_under_the_row() {
        var page = makePage(undefined, true)
        apiClient.settleFacts()
        lookIs("2026-11-20T17:00:00Z", "2026-11-18T09:00:00Z", "registry unreachable")
        var check = row(page, "sources.check")
        compare(child(check, "rowDetail").text, "Last looked 2 days ago. The last look 1 hour ago could not reach the add-on list.")
        compare(check.detailTone, "attention")
        verify(!child(check, "rowProblem").visible)
    }

    function test_when_it_last_looked_is_not_asked_while_a_look_is_running() {
        var page = makePage()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        mouseClick(child(row(page, "sources.check"), "lookNow"))
        verify(page.find.lookBusy)                                      // the find store is told too
        page.openGroup("people")
        page.openGroup("sources")
        compare(apiClient.sent("fetchManagerPreferences"), 1)           // the page's first was settled away; this is the return
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)            // not while the look is out
        verify(child(row(page, "sources.check"), "lookNow").busy)
        apiClient.extensionsLastRefreshedAt = "2026-11-20T18:00:00Z"
        apiClient.extensionsLastRefreshSuccessAt = "2026-11-20T18:00:00Z"
        apiClient.answer(undefined, apiClient.ticketOf("refreshExtensionsCatalog"))
        verify(!page.find.lookBusy)
        page.openGroup("people")
        page.openGroup("sources")
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)            // after it, back in sight: it asks
    }

    function test_a_hidden_group_asks_for_nothing_and_keeps_its_rows_when_shown_again() {
        var page = makePage()
        page.visible = false
        wait(20)
        compare(apiClient.sent("fetchManagerPreferences"), 0)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        page.visible = true
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
        verify(row(page, "sources.list").visible)                       // shown meanwhile
        verify(!child(group(page), "loadNotice").visible)
        apiClient.answer("The server did not answer", apiClient.ticketOf("fetchManagerPreferences"))
        verify(row(page, "sources.list").visible)                       // a failed refresh takes nothing away
        verify(!child(group(page), "loadNotice").visible)
    }

    function test_manage_add_ons_opens_the_add_ons_place() {
        var page = makePage()
        compare(page.index.row("sources.manage").who, "owner")
        var button = child(row(page, "sources.manage"), "manageAddOns")
        verify(!button.enabled)                                         // nowhere to open it yet
        page.stackView = ({ push: function() {} })
        verify(!button.enabled)                                         // a stack with no frame
        page.stackView = ({ push: function() {}, frame: frameThatCannotOpen })
        verify(!button.enabled)                                         // a frame that cannot open a place
        page.stackView = testCase.stack
        verify(button.enabled)
        mouseClick(button)
        compare(opened, ["extensions"])                                 // the Add-ons place, through the frame
        compare(pushed.length, 0)                                       // nothing goes on Settings' own stack
        compare(apiClient.calls.length, 1)                              // opening it asks nothing (the first look's ticket was answered)
    }

    // The row goes by who runs the server as the app knows it; an admin who is not the owner
    // does not get it, and gets it back if the app learns otherwise.
    function test_manage_add_ons_is_shown_to_the_owner_only() {
        var page = makePage()
        page.stackView = testCase.stack
        verify(row(page, "sources.manage").visible)
        apiClient.homeRole = "admin"
        verify(!row(page, "sources.manage").visible)
        verify(!row(page, "sources.check").visible)                     // looking for add-ons is the owner's too
        verify(row(page, "sources.list").visible)                       // the list stays the admin's
        apiClient.homeRole = "owner"
        verify(row(page, "sources.manage").visible)
        compare(opened, [])
    }

    function test_look_now_keeps_one_width() {
        var page = makePage()
        var button = child(row(page, "sources.check"), "lookNow")
        var before = button.width
        mouseClick(button)
        compare(button.text, "Looking…")
        compare(button.width, before)
    }

    // Opening the whole group asks for the record once and the list of add-ons once, though
    // three parts want them.
    function test_opening_the_whole_group_asks_once_for_each() {
        var page = createTemporaryObject(pageComponent, host, { open: "people", groupSources: ({
            "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": wholeGroup,
            "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup }) })
        verify(page !== null)
        compare(apiClient.sent("fetchManagerPreferences"), 1)          // the page's own line
        compare(apiClient.sent("fetchExtensionsCatalog"), 0)
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.settleFacts()
        apiClient.calls = []
        page.openGroup("sources")
        waitForRendering(page)
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(apiClient.outsideTickets, 0)
        // and again when it comes back: the record, and when Elixir last looked
        apiClient.answer(undefined, apiClient.ticketOf("fetchManagerPreferences"))
        apiClient.answer(undefined, apiClient.ticketOf("fetchExtensionsCatalog"))
        page.openGroup("people")
        page.openGroup("sources")
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
    }

    // "Look now" and the list of add-ons are never out together: the client keeps only the
    // newer answer.
    function test_look_now_waits_while_the_list_of_add_ons_is_on_its_way() {
        var page = makePage(undefined, true)
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.settleFacts()
        var button = child(row(page, "sources.check"), "lookNow")
        verify(page.find.catalogTicket !== 0)
        verify(!button.enabled)
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 0)
        lookIs("2026-11-20T16:00:00Z", "2026-11-20T16:00:00Z", "")
        verify(button.enabled)
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 1)
        verify(button.enabled)                                           // busy, not shut, while it runs
        verify(button.busy)
    }

    function test_with_no_add_on_lists_look_now_is_shut_and_says_it_once() {
        var page = makePage(undefined, true)
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.settleFacts()
        lookIs("", "", "")
        var check = row(page, "sources.check")
        var button = child(check, "lookNow")
        compare(child(check, "rowDetail").text, "This server has no add-on lists to look in.")
        verify(!button.enabled)
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 0)
    }

    function test_a_look_that_finds_no_add_on_lists_says_it_once_with_no_try_again() {
        var page = makePage()
        var check = row(page, "sources.check")
        var button = child(check, "lookNow")
        verify(button.enabled)
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 1)
        apiClient.extensionsLastRefreshedAt = ""                       // the lists were taken away meanwhile
        apiClient.extensionsLastRefreshSuccessAt = ""
        apiClient.answer(undefined, apiClient.ticketOf("refreshExtensionsCatalog"))
        verify(!page.sources.hasLists)
        compare(child(check, "rowProblemText").text, "This server has no add-on lists to look in.")
        verify(!child(check, "rowDetail").visible)                      // said once
        verify(!child(check, "rowTryAgain").visible)                    // looking again would find the same
        verify(!button.enabled)
    }

    function test_a_switch_waits_while_a_save_of_the_shared_record_is_out() {
        var page = makePage([torrentio({ enabled: false, instanceEnabled: false })])
        page.find.load()
        apiClient.answer(undefined, page.find.loadTicket)
        verify(page.find.loaded)
        var toggle = child(line(page, torrentioId), "sourceSwitch:" + torrentioId)
        verify(page.find.setRoute("movie", "manager:x"))
        verify(toggle.busy)
        bring(page, "sources.list")
        mouseClick(toggle)
        wait(20)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 0)
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        verify(!toggle.busy)
        mouseClick(toggle)
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        verify(page.find.recordBusy)                                    // and no save of the record meanwhile
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.answer(undefined, apiClient.ticketOf("setExtensionInstanceEnabled"))
        verify(!page.find.recordBusy)
    }

    // ---- requests that never answer ----

    // The Ask of a source's line, to shorten how long it waits.
    function switchAskOf(one) {
        for (var i = 0; i < one.children.length; ++i) {
            if (one.children[i].gaveUpWords !== undefined) {
                return one.children[i]
            }
        }
        verify(false, "no Ask on the line")
        return null
    }

    function test_a_switch_that_never_answers_lets_the_records_saves_go_again() {
        var page = makePage([torrentio({ enabled: false, instanceEnabled: false })])
        var one = line(page, torrentioId)
        var toggle = child(one, "sourceSwitch:" + torrentioId)
        var ask = switchAskOf(one)
        ask.limit = 50
        bring(page, "sources.list")
        mouseClick(toggle)                                              // turning on asks nothing first
        compare(apiClient.sent("setExtensionInstanceEnabled"), 1)
        var lost = apiClient.ticketOf("setExtensionInstanceEnabled")
        compare(page.find.switching, 1)
        verify(page.find.recordBusy)
        tryCompare(toggle, "busy", false)
        compare(child(one, "subRowFailureText").text, "No answer came. Check whether it happened before you try again.")
        compare(page.find.switching, 0)
        verify(page.find.behind)                                        // the switch's own copy may still come
        var asked = apiClient.sent("fetchManagerPreferences")
        verify(page.find.loadTicket !== 0)
        apiClient.answer(undefined, page.find.loadTicket)
        verify(!page.find.recordBusy)
        verify(page.find.setRoute("movie", "manager:x"))                // a save of the record is taken again
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        // the switch answers at last, after a save: counted once, and the record held until
        // asked for again; the late answer asks for nothing itself
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.answer(undefined, lost)
        compare(page.find.switching, 0)
        verify(page.find.behind)
        verify(page.find.checkFailed)
        compare(apiClient.sent("fetchManagerPreferences"), asked)
        page.find.refresh()                                             // "Try again"
        compare(apiClient.sent("fetchManagerPreferences"), asked + 1)
        apiClient.answer(undefined, page.find.loadTicket)
        verify(!page.find.recordBusy)
        verify(!toggle.busy)
    }

    function test_a_list_of_add_ons_that_never_answers_lets_look_now_open_and_says_so() {
        var page = makePage(undefined, true)
        page.find.loadLimit = 50
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.settleFacts()
        var check = row(page, "sources.check")
        var button = child(check, "lookNow")
        verify(!button.enabled)                                         // the list is on its way
        tryCompare(page.find, "catalogTicket", 0)
        compare(page.sources.lookTicket, 0)
        verify(button.enabled)
        compare(child(check, "rowDetail").text, "Could not find out when Elixir last looked.")
        compare(check.detailTone, "attention")
        mouseClick(button)
        compare(apiClient.sent("refreshExtensionsCatalog"), 1)
    }

    // A list of add-ons the server refused: the row says the refusal in place of its "Could
    // not" line, once, also after "Look now" is refused the same way. Any other failure keeps
    // its line.
    function test_a_refused_list_of_add_ons_says_the_refusal_once_data() {
        return [
            { tag: "not the one who runs it", said: "Only the person who runs this server can do that.",
              detail: "Only the person who runs this server can do that.", refused: true },
            { tag: "needs setting up", said: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
              detail: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it.", refused: true },
            { tag: "any other failure", said: "Connection refused", detail: "Could not find out when Elixir last looked.", refused: false }
        ]
    }
    function test_a_refused_list_of_add_ons_says_the_refusal_once(data) {
        var page = makePage(undefined, true)
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.settleFacts()
        apiClient.answer(data.said, apiClient.ticketOf("fetchExtensionsCatalog"))
        var check = row(page, "sources.check")
        compare(child(check, "rowDetail").text, data.detail)
        compare(check.detailTone, "attention")
        var button = child(check, "lookNow")
        verify(button.enabled)                                          // nothing is shut
        mouseClick(button)
        apiClient.answer(data.said, apiClient.ticketOf("refreshExtensionsCatalog"))
        if (data.refused) {
            compare(child(check, "rowProblemText").text, "Could not look for new add-ons. " + data.detail)
            verify(!child(check, "rowDetail").visible)                  // said once
        } else {
            compare(child(check, "rowDetail").text, data.detail)
        }
    }

    // On a server with no add-on lists the look answers with no times, as the client already
    // holds: that is still an answer, and not "Done".
    function test_a_look_after_a_failed_first_list_on_a_server_with_no_lists_is_not_called_done() {
        var page = makePage(undefined, true)
        apiClient.says({ mediaManagerPreferences: sourcesAre([torrentio()]) })
        apiClient.settleFacts()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchExtensionsCatalog"))
        var check = row(page, "sources.check")
        var button = child(check, "lookNow")
        compare(child(check, "rowDetail").text, "Could not find out when Elixir last looked.")
        verify(button.enabled)
        mouseClick(button)
        apiClient.answer(undefined, apiClient.ticketOf("refreshExtensionsCatalog"))   // no time changes
        verify(!button.done)
        compare(button.text, "Look now")
        compare(child(check, "rowProblemText").text, "This server has no add-on lists to look in.")
        verify(!child(check, "rowDetail").visible)                      // said once
        verify(!child(check, "rowTryAgain").visible)
        verify(!button.enabled)
    }
}
