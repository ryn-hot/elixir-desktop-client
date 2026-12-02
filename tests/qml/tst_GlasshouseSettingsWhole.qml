import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The rebuilt Settings screen with every real group in it: that each row the index lists is
// built once and in its own group, that every group can be opened on a server that says little,
// and that nothing is asked of the server on behalf of someone who may not see it. The two
// classic blocks the screen keeps are stand-ins here; everything else is the real thing.
TestCase {
    id: testCase
    name: "GlasshouseSettingsWhole"
    when: windowShown

    Support.SettingsClient { id: apiClient }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 800
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // The group that holds a classic block, put together as its own file puts it together, with
    // the block stood in for.
    Component {
        id: serverGroup
        Settings.SettingsPane {
            groupId: "server"
            Settings.ServerConnectionPart {}
            Settings.ServerAbilitiesPart {}
            Settings.ServerLivePart { liveBlockSource: Qt.resolvedUrl("support/ClassicBlock.qml") }
        }
    }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            groupSources: ({
                "library": "LibraryGroup.qml", "playback": "PlaybackGroup.qml", "privacy": "PrivacyGroup.qml",
                "sources": "SourcesGroup.qml", "people": "PeopleGroup.qml", "server": serverGroup, "advanced": "AdvancedGroup.qml"
            })
        }
    }
    readonly property var everyGroup: ["library", "playback", "privacy", "sources", "people", "server", "advanced"]
    readonly property var ownerCan: ["settings_view", "settings_manage", "library_scan", "live_manage", "secrets_manage"]
    readonly property var viewerCan: ["devices_manage_own", "library_read", "media_play", "live_browse", "live_play"]

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ownerCan
        apiClient.activeProfileName = "Sam"
        apiClient.activeProfileId = "profile-1"
        sessionManager.reset()
        serverDiscovery.reset()
        controlPlaneClient.authToken = ""
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function makePage() {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        waitForRendering(page)
        return page
    }
    function pane(page, id) {
        var loader = findChild(page, "settingsLoader:" + id)
        return loader ? loader.item : null
    }
    // Every row of the index that a pane has built, by name.
    function rowsBuilt(item, found) {
        var name = String(item.objectName)
        if (name.indexOf("setting:") === 0) {
            found.push(name.slice(8))
        }
        var kids = item.children
        for (var i = 0; i < kids.length; ++i) {
            rowsBuilt(kids[i], found)
        }
        return found
    }
    // Answers every request still waiting, as a server that works and has nothing to say.
    function answerAll() {
        var guard = 0
        while (apiClient.waiting.length > 0 && guard < 200) {
            apiClient.answer()
            guard += 1
        }
        wait(0)
    }

    function test_every_row_of_the_index_is_built_once_in_its_own_group() {
        var page = makePage()
        var seen = ({})
        for (var g = 0; g < everyGroup.length; ++g) {
            verify(page.openGroup(everyGroup[g]), everyGroup[g] + " opens")
            var group = pane(page, everyGroup[g])
            verify(group !== null, everyGroup[g] + " is built")
            compare(group.groupId, everyGroup[g])
            var listed = []
            var sections = page.index.group(everyGroup[g]).sections
            for (var s = 0; s < sections.length; ++s) {
                listed = listed.concat(sections[s].rows)
                verify(findChild(group, "section:" + sections[s].id) !== null, "section " + sections[s].id)
            }
            var built = rowsBuilt(group.contentItem, [])
            compare(built.slice().sort(), listed.slice().sort(), everyGroup[g] + " builds the rows the index lists, and no others")
            compare(built, listed, everyGroup[g] + " builds them in the index's order")
            for (var b = 0; b < built.length; ++b) {
                verify(seen[built[b]] === undefined, built[b] + " is built twice")
                seen[built[b]] = true
            }
        }
        compare(Object.keys(seen).length, 59)
    }

    function test_every_group_opens_on_a_server_that_says_little() {
        var page = makePage()
        for (var g = 0; g < everyGroup.length; ++g) {
            page.openGroup(everyGroup[g])
            waitForRendering(page)
            answerAll()                                      // each request worked; the answers held nothing
            waitForRendering(page)
            var group = pane(page, everyGroup[g])
            verify(group.visible)
            verify(group.contentHeight > 80, everyGroup[g] + " shows something")
        }
        // Every request the screen itself made was inside a ticket. The one that is not is the
        // state of the classic Live TV block, loaded for it the way the classic screen does.
        var outside = apiClient.calls.filter(function(call) { return call.ticket === 0 }).map(function(call) { return call.name })
        compare(outside, ["fetchLiveEgressStatus"])
    }

    // Every notice a pane shows in place of rows it could not load.
    function notices(item, found) {
        if (item.failedWords !== undefined && item.loadingWords !== undefined) {
            found.push(item)
        }
        var kids = item.children
        for (var i = 0; i < kids.length; ++i) {
            notices(kids[i], found)
        }
        return found
    }

    function test_every_group_says_so_on_a_server_that_answers_nothing_but_failures() {
        apiClient.forget()
        var page = makePage()
        var serverBacked = { "playback": 1, "privacy": 1, "sources": 1, "server": 1, "advanced": 1 }
        for (var g = 0; g < everyGroup.length; ++g) {
            page.openGroup(everyGroup[g])
            wait(0)
            var guard = 0
            while (apiClient.waiting.length > 0 && guard < 200) {
                apiClient.answer("Connection refused")
                guard += 1
                wait(0)
            }
            waitForRendering(page)
            var group = pane(page, everyGroup[g])
            verify(group.contentHeight > 80)
            if (serverBacked[everyGroup[g]] === undefined) {
                continue
            }
            // a group that needs the server says that it could not load, with a way to try again,
            // and shows no row with a made-up value in its place
            var failed = notices(group.contentItem, []).filter(function(notice) { return notice.failed === true && notice.visible })
            verify(failed.length >= 1, everyGroup[g] + " says it could not load")
            for (var n = 0; n < failed.length; ++n) {
                var words = findChild(failed[n], "loadNoticeFailed").text
                verify(words.indexOf("The server did not answer.") > 0, words)
                verify(findChild(failed[n], "loadNoticeAgain").visible)
            }
        }
        // the list of groups claims nothing either
        verify(findChild(findChild(page, "settingsGroup:privacy"), "listRowSummary").text.indexOf("Protected") < 0)
        compare(findChild(findChild(page, "settingsGroup:sources"), "listRowSummary").text, "Could not check your sources")
    }

    // The app's requests have no time limit of their own. On a server that takes every request
    // and answers none, each group's first look must still end up saying that the server did
    // not answer, with a way to try again, and leave no control busy. (A press that never
    // answers, and a later look, are tested store by store.)
    function test_no_group_waits_for_ever_for_its_first_look_on_a_server_that_never_answers() {
        apiClient.forget()
        var page = makePage()
        var stores = [page.playback, page.protection, page.vpnImport, page.routes, page.find, page.sources,
                      page.server, page.abilities, page.playing, page.storeSettings, page.downloadApps]
        var shortened = 0
        for (var s = 0; s < stores.length; ++s) {
            for (var key in stores[s]) {
                // every wait a store has for a list or a state: "loadLimit", "statusLimit", ...
                if (/Limit$/.test(key) && typeof stores[s][key] === "number") {
                    stores[s][key] = 60
                    shortened += 1
                }
            }
        }
        verify(shortened >= 7, "the stores' waits can be shortened: " + shortened)
        page.server.lookingFor = 60                          // the two lists of servers have waits of their own
        page.server.accountFor = 60
        var serverBacked = { "playback": 1, "privacy": 1, "sources": 1, "server": 1, "advanced": 1 }
        for (var g = 0; g < everyGroup.length; ++g) {
            page.openGroup(everyGroup[g])
            waitForRendering(page, 1000)
            wait(700)                                        // nothing is answered; every wait runs out
            var group = pane(page, everyGroup[g])
            var all = notices(group.contentItem, []).filter(function(notice) { return notice.visible })
            for (var n = 0; n < all.length; ++n) {
                var name = everyGroup[g] + ": the notice \"" + all[n].loadingWords + "\""
                verify(!all[n].loading || all[n].failed, name + " is not left saying that it is loading")
                if (all[n].failed) {
                    var words = findChild(all[n], "loadNoticeFailed").text
                    verify(words.indexOf("The server did not answer.") > 0, name + " says: " + words)
                    verify(findChild(all[n], "loadNoticeAgain").visible)
                }
            }
            if (serverBacked[everyGroup[g]] !== undefined) {
                verify(all.filter(function(notice) { return notice.failed }).length >= 1, everyGroup[g] + " says it could not load")
            }
            var found = controls(group.contentItem, [])
            for (var i = 0; i < found.length; ++i) {
                var item = found[i].item
                verify(item.busy !== true, everyGroup[g] + ": the " + found[i].kind + " \"" + (item.objectName || "") + "\" is not left busy")
            }
        }
        // Coming back to a group asks again by itself, and when that wait has run out too,
        // "Try again" sends the request once more: nothing is left holding it back.
        var asked = apiClient.sent("fetchPlaybackInteractionPreferences")
        page.openGroup("playback")
        waitForRendering(page, 1000)
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), asked + 1)
        var again = findChild(pane(page, "playback"), "loadNoticeAgain")
        verify(again !== null)
        tryVerify(function() { return again.visible && !again.busy }, 2000)
        mouseClick(again)
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), asked + 2)
    }

    function test_nothing_is_asked_on_behalf_of_someone_who_may_not_see_it() {
        apiClient.homeRole = "viewer"
        apiClient.capabilities = viewerCan
        var page = makePage()
        compare(page.shownGroups.map(function(group) { return group.id }), ["playback", "people", "server", "advanced"])
        for (var g = 0; g < page.shownGroups.length; ++g) {
            page.openGroup(page.shownGroups[g].id)
            waitForRendering(page)
            answerAll()
        }
        // Their own playback settings and their own videos, and nothing else: no VPN, no download
        // set-up, no sources, no graphics card, no anime matching, no Live TV.
        var asked = ({})
        for (var i = 0; i < apiClient.calls.length; ++i) {
            asked[apiClient.calls[i].name] = true
        }
        compare(Object.keys(asked).sort(), ["fetchPlaybackAdminDiagnostics", "fetchPlaybackInteractionPreferences"])
        compare(serverDiscovery.count("refreshMdns"), 1)     // looking for servers at home is theirs too
        // the rows that are not for them are built into no pane that they can open, or are hidden
        var hidden = ["server.graphics", "server.anime", "server.anime-anyway", "server.live-setup", "server.live-protect",
                      "advanced.checks", "advanced.changes", "advanced.repair", "advanced.port", "advanced.port-match",
                      "advanced.routes", "advanced.default-app", "advanced.graphics-check"]
        for (var h = 0; h < hidden.length; ++h) {
            var row = findChild(page, "setting:" + hidden[h])
            verify(row === null || row.shown === false, hidden[h] + " is not shown")
        }
        verify(findChild(page, "setting:advanced.playing").shown)
        verify(findChild(page, "setting:server.address").shown)
        verify(findChild(page, "setting:people.sign-out").shown)
    }

    // Another profile on the same sign-in, with Advanced open: the last person's videos are not
    // shown to the next, and nothing is asked on the new person's behalf but what is their own.
    function test_a_change_of_profile_forgets_the_last_persons_videos() {
        var page = makePage()
        page.openGroup("advanced")
        waitForRendering(page)
        apiClient.says({ playbackAdminDiagnostics: { generated_at: "2026-11-20T18:00:00.611203+00:00", sessions: [{
            id: "ee5f94e9-c64c-5371-8cc3-79f61e19e254", media_file_id: "8deab8bb-e5cf-5907-aefe-ab1d2b261eee",
            mode: "direct_play", delivery: "direct_file", state: "active", network_type: "lan",
            updated_at: "2026-11-20 17:58:40" }] } })
        answerAll()
        compare(page.playing.count, 1)
        var before = apiClient.calls.length
        // The real client changes all of these and then says so once. Here each says so by itself,
        // so the rights go first: at no moment is the new person taken for someone with more.
        apiClient.capabilities = viewerCan
        apiClient.homeRole = "viewer"
        apiClient.activeProfileName = "Kit"
        apiClient.activeProfileId = "profile-2"
        compare(page.playing.count, 0)
        verify(!page.playing.loaded)
        waitForRendering(page, 1000)
        answerAll()
        var own = ["fetchPlaybackAdminDiagnostics", "fetchPlaybackInteractionPreferences"]
        for (var i = before; i < apiClient.calls.length; ++i) {
            verify(own.indexOf(apiClient.calls[i].name) >= 0, apiClient.calls[i].name + " is not asked for the new person")
        }
        verify(findChild(page, "setting:advanced.playing").shown)
        var gone = ["advanced.checks", "advanced.routes", "advanced.default-app", "advanced.graphics-check"]
        for (var h = 0; h < gone.length; ++h) {
            var row = findChild(page, "setting:" + gone[h])
            verify(row === null || row.shown === false, gone[h] + " is not shown to the new person")
        }
    }

    // A search result in another group: the group that was open is not shown again on the way
    // there, so nothing is asked of the server for it.
    function test_opening_a_found_row_asks_nothing_for_the_group_being_left() {
        var page = makePage()
        page.openGroup("advanced")
        waitForRendering(page)
        answerAll()
        page.setSearchQuery("next episode")
        waitForRendering(page, 1000)
        answerAll()
        var before = apiClient.calls.length
        verify(page.openRow("playback.autoplay"))
        waitForRendering(page, 1000)
        answerAll()
        var asked = []
        for (var i = before; i < apiClient.calls.length; ++i) {
            asked.push(apiClient.calls[i].name)
        }
        compare(asked, ["fetchPlaybackInteractionPreferences"])
        compare(page.opened, "playback")
    }

    function test_an_admin_who_is_not_the_owner_gets_no_owner_only_block() {
        apiClient.homeRole = "admin"
        var page = makePage()
        page.openGroup("sources")
        page.openGroup("server")
        answerAll()
        verify(!findChild(page, "setting:sources.store").shown)
        verify(!findChild(page, "setting:server.live-protect").shown)
        verify(findChild(page, "setting:server.live-setup").shown)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)  // the Live TV block's state is the owner's to ask for
        verify(findChild(page, "classicBlockStandIn") === null)   // and neither classic block is made
    }

    function test_a_part_knows_its_page_when_it_is_told_it_is_in_sight() {
        var page = makePage()
        // The Advanced group asks for the person's videos when its part comes into sight. It can
        // only do that if the part already had the page, and so the store, at that moment.
        page.openGroup("advanced")
        compare(apiClient.sent("fetchPlaybackAdminDiagnostics"), 1)
        page.openGroup("privacy")
        verify(apiClient.sent("fetchNetworkProtectionProfiles") >= 1)
        page.openGroup("sources")
        verify(apiClient.sent("fetchExtensionsCatalog") >= 1)
        page.openGroup("server")
        compare(serverDiscovery.count("refreshMdns"), 1)
        // (these two are asked for a turn of the event loop after the part comes into sight)
        tryVerify(function() { return apiClient.sent("refreshPlaybackHardwareStatus") >= 1 && apiClient.sent("fetchAnimeInferenceSettings") >= 1 })
    }

    // What a control is, by what it can do: the controls of this look are plain items, so a
    // test tells them apart the way the code does.
    function kind(item) {
        if (typeof item.openMenu === "function") return "choice"
        if (typeof item.stepBy === "function") return "number"
        if (item.locked !== undefined && item.checked !== undefined && item.working !== undefined) return "switch"
        if (item.radio !== undefined && item.checked !== undefined) return "tick"
        if (item.variant !== undefined && item.busy !== undefined && item.text !== undefined && item.detail !== undefined) return "button"
        if (item.fieldH !== undefined) return "box"
        if (item.segH !== undefined && item.options !== undefined) return "segments"
        return ""
    }
    function controls(item, found) {
        if (!item.visible) {
            return found
        }
        var what = kind(item)
        if (what !== "") {
            found.push({ item: item, kind: what })
            if (what !== "number" && what !== "box") {
                return found                                 // nothing to look for inside a button or a switch
            }
        }
        var kids = item.children
        for (var i = 0; i < kids.length; ++i) {
            controls(kids[i], found)
        }
        return found
    }

    function test_every_control_in_every_group_has_a_name_and_can_be_reached_by_keyboard() {
        var page = makePage()
        var seen = 0
        for (var g = 0; g < everyGroup.length; ++g) {
            page.openGroup(everyGroup[g])
            waitForRendering(page)
            answerAll()
            waitForRendering(page)
            var all = controls(pane(page, everyGroup[g]).contentItem, [])
            for (var i = 0; i < all.length; ++i) {
                var item = all[i].item, what = all[i].kind
                var where = everyGroup[g] + ": a " + what + " named \"" + (item.objectName || "") + "\""
                if (what === "box" || what === "number") {
                    // the part that takes the keyboard is the text inside: it carries the name
                    var input = null
                    var look = function(inner) {
                        if (input === null && inner.cursorPosition !== undefined && inner.echoMode !== undefined) input = inner
                        for (var k = 0; k < inner.children.length && input === null; ++k) look(inner.children[k])
                    }
                    look(item)
                    verify(input !== null, where + " has a text input")
                    verify(String(input.Accessible.name || "") !== "", where + ": its text says what it is to a screen reader")
                    verify(input.activeFocusOnTab === true, where + ": its text is a Tab stop")
                    seen += 1
                    continue
                }
                var name = String(item.Accessible.name || "")
                verify(name !== "", where + " says what it is to a screen reader")
                verify(item.activeFocusOnTab === true, where + " is a Tab stop")
                seen += 1
            }
        }
        verify(seen > 25, "the walk found the controls: " + seen)
    }

    // A source of the record's answer, the way the server names it.
    function source(n) {
        var hex = ("00000000" + n.toString(16)).slice(-8)
        return {
            providerId: hex + "-1111-2222-3333-444444444444",
            extensionId: "elixir.sample-" + n, extensionName: "Sample source " + n,
            instanceId: hex + "-5555-6666-7777-888888888888", instanceName: "Sample source " + n,
            capability: "acquisition.candidate_provider", implementation: "sample",
            healthState: "healthy", enabled: true, extensionEnabled: true, instanceEnabled: true,
            mediaTypes: ["movie", "series", "anime"], actions: ["search"], label: "Sample source " + n,
            lastHealthcheckAt: "2026-11-20T17:45:00Z", readinessPhase: "driver_ready", readinessDetail: null,
            lastReadinessCheckedAt: "2026-11-20T17:45:00Z", lastError: null, sourceModules: []
        }
    }
    function inSight(pane, row) {
        var top = row.mapToItem(pane, 0, 0).y
        return row.visible && row.height > 0 && top >= 0 && top + row.height <= pane.height
    }
    // The road to the add-on store's rows: Add-ons & sources is opened at the store's row while
    // the group's answers are still out. The sources above it come only with their answer and
    // push the store's rows far down. The row is brought into sight once the group has its
    // answers and is laid out, and stays where it was put.
    function test_a_row_wanted_before_its_group_has_its_answers_is_brought_into_sight_after_them() {
        var page = makePage()
        verify(page.openRow("sources.store"))
        compare(page.opened, "sources")
        var group = pane(page, "sources")
        var row = findChild(group, "setting:sources.store")
        verify(row !== null)
        wait(300)
        var many = []
        for (var i = 1; i <= 16; ++i) {
            many.push(source(i))
        }
        apiClient.says({ mediaManagerPreferences: { preferences: {}, sourceSuiteProviders: many } })
        apiClient.answer(undefined, apiClient.ticketOf("fetchManagerPreferences"))
        answerAll()
        waitForRendering(page)
        verify(group.contentHeight > group.height + 600, "the sources pushed the store's rows far down")
        tryVerify(function() { return inSight(group, row) }, 6000, "the store's row is in sight")
        var put = group.contentY
        wait(400)
        compare(group.contentY, put, "brought into sight once")
        compare(group.wantedRow, "")
    }

    function test_search_takes_the_person_to_any_row_of_any_real_group() {
        var page = makePage()
        var names = Object.keys(page.index.rows)
        for (var i = 0; i < names.length; ++i) {
            page.setSearchQuery(page.index.row(names[i]).title)
            verify(page.matches.some(function(match) { return match.name === names[i] }), names[i] + " is found by its title")
            page.openRow(names[i])
            compare(page.opened, page.index.row(names[i]).group)
            compare(page.searchQuery, "")
        }
    }
}
