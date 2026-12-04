import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The rebuilt Settings screen: its list of groups, who sees which, one group open at a time and
// built only when opened, and the search. The groups here are stand-ins made of the index's own
// rows, so this test is about the page; each real group has a test of its own.
TestCase {
    id: testCase
    name: "GlasshouseSettings"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
    }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 720
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A group made of every row the index gives it, with nothing behind the rows.
    Component {
        id: standInGroup
        Settings.SettingsPane {
            id: pane
            property int shownTimes: 0
            onShown: shownTimes += 1
            Repeater {
                model: pane.group !== null ? pane.group.sections : []
                Settings.SettingsSection {
                    id: section
                    required property var modelData
                    name: modelData.id
                    Repeater {
                        model: section.modelData.rows
                        Settings.Setting {
                            required property var modelData
                            name: modelData
                        }
                    }
                }
            }
        }
    }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            groupSources: ({
                "library": standInGroup, "playback": standInGroup, "privacy": standInGroup, "sources": standInGroup,
                "people": standInGroup, "server": standInGroup, "advanced": standInGroup
            })
        }
    }

    readonly property var ownerCan: ["settings_view", "settings_manage", "library_scan", "live_manage", "secrets_manage"]
    readonly property var viewerCan: ["devices_manage_own", "library_read", "media_play", "live_browse", "live_play"]

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ownerCan
        apiClient.activeProfileName = "Sam"
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makePage(properties, waiting) {
        var page = createTemporaryObject(pageComponent, host, properties || ({}))
        verify(page !== null)
        if (waiting !== true) {
            apiClient.settleFacts()                          // what the page asks for its own list
        }
        waitForRendering(page)
        return page
    }
    // What the server says of download protection when the built-in VPN is up, trimmed.
    function protectedByBuiltIn() {
        var active = { id: "cloudflare-warp", name: "Cloudflare WARP", kind: "cloudflare_warp", enabled: true, strict: true,
                       scope: "managed_downloaders", provider: null, gateway_runtime: "", status: "protected" }
        return { mode: "cloudflare_warp", state: "protected", strict: true, protected_apps: ["qbittorrent", "nzbget"],
                 active_profile: active, checks: [], blocker: null,
                 managed_downloaders: { qbittorrent: true, nzbget: true, external_count: 0 },
                 torrent_reachability: { state: "no_forwarded_port", can_accept_inbound: false, listen_port: null, forwarded_port: null, detail: "" } }
    }

    Component {
        id: watchComponent
        Settings.LoadWatch {
            property var gone: []
            limit: 60
            onGaveUp: function(ticket) { gone.push(ticket) }
        }
    }
    // The watch a store puts on a request for a list: it lets go when nothing came in time, has
    // the whole limit again for a new request, and says nothing about one that was answered.
    function test_a_watch_lets_go_of_a_request_that_never_answers() {
        var watch = createTemporaryObject(watchComponent, testCase)
        verify(!watch.running)
        watch.ticket = 7
        verify(watch.running)
        tryCompare(watch, "running", false, 1000)
        compare(JSON.stringify(watch.gone), "[7]")
        // answered in time: the store clears the ticket, and the watch says nothing
        watch.ticket = 0
        watch.ticket = 8
        watch.ticket = 0
        wait(150)
        compare(JSON.stringify(watch.gone), "[7]")
        // a second request straight after the first has its own full limit
        watch.limit = 200
        watch.ticket = 9
        wait(120)
        watch.ticket = 10
        wait(120)
        compare(JSON.stringify(watch.gone), "[7]")      // 240 ms since 9 began, but only 120 of 10's
        tryVerify(function() { return watch.gone.length === 2 }, 1000)
        compare(watch.gone[1], 10)
        compare(watch.said, "The request timed out.")
    }

    function test_opening_asks_only_for_what_the_list_itself_says() {
        var page = makePage(undefined, true)
        // two requests, each in a ticket of its own: how downloads are protected, and the sources
        compare(apiClient.calls.map(function(call) { return call.name }).sort(), ["fetchManagerPreferences", "fetchNetworkProtectionStatus"])
        compare(apiClient.outsideTickets, 0)
        verify(apiClient.calls[0].ticket !== apiClient.calls[1].ticket)
        // until the answers are in, a line says what its group is for, never a made-up fact
        compare(child(entry(page, "privacy"), "listRowSummary").text, "How downloads stay private")
        compare(child(entry(page, "sources"), "listRowSummary").text, "What Elixir can find, and where it looks")
        compare(child(entry(page, "privacy"), "statusWord").text, "Checking")
        apiClient.says({ networkProtectionStatus: protectedByBuiltIn() })
        apiClient.answer(undefined, apiClient.ticketOf("fetchNetworkProtectionStatus"))
        compare(child(entry(page, "privacy"), "listRowSummary").text, "Protected by the built-in VPN")
        compare(child(entry(page, "privacy"), "statusWord").text, "On")
        compare(entry(page, "privacy").statusTone, "good")
        apiClient.mediaManagerPreferences = { preferences: {}, sourceSuiteProviders: [] }
        apiClient.answer(undefined, apiClient.ticketOf("fetchManagerPreferences"))
        compare(child(entry(page, "sources"), "listRowSummary").text, page.sources.summaryWords)
        verify(page.sources.summaryWords !== "")
        // coming back to the page asks for the light one again, and not for the slow check
        page.visible = false
        page.visible = true
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        // the server's line is the address the app talks to
        verify(child(entry(page, "server"), "listRowSummary").text.indexOf("192.168.1.20") === 0)
    }

    function test_opening_asks_for_nothing_on_behalf_of_someone_who_may_not_see_it() {
        apiClient.homeRole = "viewer"
        apiClient.capabilities = viewerCan
        var page = makePage(undefined, true)
        compare(apiClient.calls.length, 0)
        page.visible = false
        page.visible = true
        compare(apiClient.calls.length, 0)
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function groupIds(page) {
        return page.shownGroups.map(function(group) { return group.id })
    }
    function entry(page, id) { return findChild(page, "settingsGroup:" + id) }
    function pane(page, id) { return findChild(page, "settingsLoader:" + id).item }

    function test_the_owner_sees_seven_groups_most_used_first() {
        var page = makePage()
        compare(groupIds(page), ["library", "playback", "privacy", "sources", "people", "server", "advanced"])
        compare(child(entry(page, "playback"), "listRowTitle").text, "Playback")
        compare(child(entry(page, "playback"), "listRowSummary").text, "Quality, skipping and the next episode")
        compare(child(entry(page, "people"), "listRowSummary").text, "Signed in as Sam")
        compare(page.pageTitle, "Settings")
        compare(page.searchPlaceholder, "Search settings")
        // the first group is open, and only that one has been built
        compare(page.opened, "library")
        verify(entry(page, "library").selected)
        verify(pane(page, "library") !== null)
        verify(pane(page, "library").visible)
        compare(child(pane(page, "library"), "paneTitle").text, "Library & folders")
        compare(child(pane(page, "library"), "paneSubtitle").text, "Find what you have added")
        verify(pane(page, "playback") === null)
        verify(pane(page, "advanced") === null)
        // Advanced sits apart, last
        verify(entry(page, "advanced").chevron)
        verify(entry(page, "advanced").mapToItem(page, 0, 0).y > entry(page, "server").mapToItem(page, 0, 0).y + 60)
    }

    function test_one_group_is_open_at_a_time_and_a_group_is_built_once() {
        var page = makePage()
        mouseClick(entry(page, "playback"))
        compare(page.opened, "playback")
        var playback = pane(page, "playback")
        verify(playback !== null)
        verify(playback.visible)
        verify(!pane(page, "library").visible)              // the other group is out of sight, not gone
        verify(entry(page, "playback").selected)
        verify(!entry(page, "library").selected)
        compare(playback.shownTimes, 1)
        mouseClick(entry(page, "library"))
        mouseClick(entry(page, "playback"))
        compare(pane(page, "playback"), playback)           // the same one, not built again
        compare(playback.shownTimes, 2)                     // and told each time it comes back into sight
    }

    function test_a_group_is_told_when_the_page_comes_back_into_sight() {
        var page = makePage()
        var library = pane(page, "library")
        compare(library.shownTimes, 1)
        verify(library.showing)
        page.visible = false
        verify(!library.showing)
        page.visible = true
        compare(library.shownTimes, 2)
    }

    function test_a_person_who_may_not_change_settings_sees_only_what_is_theirs() {
        apiClient.homeRole = "viewer"
        apiClient.capabilities = viewerCan
        var page = makePage()
        compare(groupIds(page), ["playback", "people", "server", "advanced"])
        verify(entry(page, "privacy") === null)
        verify(entry(page, "sources") === null)
        compare(page.opened, "playback")
        // inside a group they see, the rows that are not for them are not shown
        mouseClick(entry(page, "server"))
        var server = pane(page, "server")
        verify(child(server, "setting:server.address").visible)
        verify(!child(server, "setting:server.graphics").visible)
        verify(!child(server, "setting:server.live-setup").visible)
        verify(child(server, "section:connection").visible)
        verify(!child(server, "section:what-this-server-can-do").visible)   // a section with no row for them goes too
        verify(!child(server, "section:live-tv").visible)
        mouseClick(entry(page, "advanced"))
        var advanced = pane(page, "advanced")
        verify(child(advanced, "setting:advanced.playing").visible)
        verify(!child(advanced, "setting:advanced.repair").visible)
        verify(!page.openGroup("privacy"))                  // and a group that is not theirs cannot be opened
        compare(page.opened, "advanced")
    }

    function test_each_kind_of_person_sees_the_rows_meant_for_them() {
        var page = makePage()
        verify(page.can("you") && page.can("admin") && page.can("owner") && page.can("live") && page.can("live-owner") && page.can("scan"))
        verify(page.can("live-setup"))
        apiClient.homeRole = "admin"                         // an admin is not the owner
        verify(page.can("admin") && !page.can("owner") && !page.can("live-owner") && page.can("live"))
        verify(page.can("live-setup"))
        apiClient.capabilities = ["settings_manage"]
        verify(page.can("admin") && !page.can("live") && !page.can("scan"))
        verify(!page.can("live-setup"))
        compare(groupIds(page), ["playback", "privacy", "sources", "people", "server", "advanced"])
        apiClient.capabilities = ["secrets_manage"]          // Live TV set-up's security keys alone
        verify(page.can("live-setup") && !page.can("live") && !page.can("live-owner"))
        apiClient.authToken = ""
        verify(!page.can("you") && !page.can("admin"))
        compare(groupIds(page), [])
        verify(!page.can("nobody"))
    }

    function test_the_last_row_of_a_section_has_no_line_under_it() {
        var page = makePage()
        page.openGroup("playback")
        var playback = pane(page, "playback")
        verify(!child(playback, "setting:playback.quality").last)
        verify(child(playback, "setting:playback.max-speed").last)
        verify(child(playback, "setting:playback.skip-outro").last)
        compare(child(child(playback, "section:skipping"), "sectionTitle").text, "Skipping")
        compare(child(child(playback, "section:skipping"), "sectionNote").text, "Yours, on every device you sign in on.")
        // when the last row goes, the one before it becomes the last
        page.openGroup("server")
        var server = pane(page, "server")
        verify(child(server, "setting:server.live-protect").last)
        apiClient.homeRole = "admin"
        verify(!child(server, "setting:server.live-protect").visible)
        verify(child(server, "setting:server.live-setup").last)
    }

    function test_search_finds_rows_by_their_words_and_by_the_old_names() {
        var page = makePage()
        page.setSearchQuery("intro")
        verify(page.searching)
        var names = page.matches.map(function(match) { return match.name })
        verify(names.indexOf("playback.skip-intro") >= 0)
        verify(names.indexOf("playback.lookup-shows") >= 0)  // "TheIntroDB", in its help line
        verify(names.indexOf("playback.quality") < 0)
        verify(child(page, "settingsMatches").visible)
        verify(!pane(page, "library").visible)               // the matches take the open group's place
        compare(child(page, "settingsMatchesTitle").text, "Settings found")
        // the classic screen's words still find the row that replaced them
        page.setSearchQuery("outro")
        compare(page.matches.map(function(match) { return match.name }), ["playback.skip-outro"])
        page.setSearchQuery("warp")
        verify(page.matches.map(function(match) { return match.name }).indexOf("privacy.way") >= 0)
        page.setSearchQuery("clear auth")
        compare(page.matches[0].name, "people.sign-out")
        page.setSearchQuery("Open Live administration")
        verify(page.matches.map(function(match) { return match.name }).indexOf("server.live-setup") >= 0)
        page.setSearchQuery("egress")
        verify(page.matches.map(function(match) { return match.name }).indexOf("server.live-protect") >= 0)
        // every word must be there
        page.setSearchQuery("next episode zebra")
        compare(page.matches.length, 0)
        compare(child(page, "settingsMatchesTitle").text, "No settings found")
        compare(child(page, "settingsMatchesCount").text, "Nothing in Settings matches “next episode zebra”. Try another word.")
        page.setSearchQuery("   ")
        verify(!page.searching)
        verify(pane(page, "library").visible)
    }

    function test_a_match_opens_its_group_at_the_row() {
        var page = makePage()
        page.setSearchQuery("anime matching")
        var match = child(page, "settingsMatch:server.anime")
        waitForRendering(page)
        mouseClick(match)
        compare(page.searchQuery, "")                        // the search is over
        compare(page.opened, "server")
        var row = child(pane(page, "server"), "setting:server.anime")
        verify(row.flashing)                                 // lit for a moment, so the eye finds it
        verify(pane(page, "server").visible)
        tryVerify(function() { return !row.flashing }, 3000)
        // a row far down a long group is scrolled into sight
        verify(page.openRow("advanced.formats"))
        var advanced = pane(page, "advanced")
        var formats = child(advanced, "setting:advanced.formats")
        var top = formats.mapToItem(advanced, 0, 0).y
        verify(top >= 0 && top + formats.height <= advanced.height, "the row is in sight")
    }

    // A found row that has not shown yet is waited for, but not after the person has left the
    // page: when they come back later, the pane must not jump under their hands.
    function test_a_found_row_is_not_waited_for_after_the_page_was_left() {
        var page = makePage()
        verify(page.openGroup("advanced"))
        waitForRendering(page)
        var advanced = pane(page, "advanced")
        var formats = child(advanced, "setting:advanced.formats")
        formats.when = false                                 // not there yet, as before its group's first answer
        verify(page.openRow("advanced.formats"))
        compare(advanced.wantedRow, "advanced.formats")      // waited for
        page.visible = false                                 // the person goes elsewhere in the app
        compare(advanced.wantedRow, "")
        page.visible = true
        formats.when = true                                  // the row shows, long after
        wait(400)
        compare(advanced.contentY, 0)
        verify(!formats.flashing)
        // while the page stays in sight, a row that shows late is still gone to
        formats.when = false
        verify(page.openRow("advanced.formats"))
        formats.when = true
        tryVerify(function() { return formats.flashing }, 2000)
    }

    // A group whose rows come with answers, as Add-ons & sources' do: the store's rows show only
    // once their own read has answered, and the list above them grows with an answer of its own
    // that can come later still. The group says it is settled once both are in.
    Component {
        id: lateGroup
        Settings.SettingsPane {
            id: late
            property bool rowsAnswered: false
            property bool listAnswered: false
            Item { objectName: "lateList"; width: 10; height: late.listAnswered ? 1500 : 120 }
            Settings.SettingsSection {
                name: "the-add-on-store"
                Settings.Setting { name: "sources.store"; when: late.rowsAnswered }
                Settings.Setting { name: "sources.store-limit"; when: late.rowsAnswered }
            }
            Component.onCompleted: {
                if (late.settled !== undefined) {
                    late.settled = Qt.binding(function() { return late.rowsAnswered && late.listAnswered })
                }
            }
        }
    }
    function makeLatePage() {
        return makePage({ groupSources: ({
            "library": standInGroup, "playback": standInGroup, "privacy": standInGroup, "sources": lateGroup,
            "people": standInGroup, "server": standInGroup, "advanced": standInGroup
        }) })
    }
    function inSight(pane, row) {
        var top = row.mapToItem(pane, 0, 0).y
        return row.visible && row.height > 0 && top >= 0 && top + row.height <= pane.height
    }

    // The wanted row shows after its group has opened, and the group grows above it after that:
    // the row is held until the group has all it waits for and is laid out, then brought into
    // sight once and lit.
    function test_a_row_that_shows_after_its_group_is_brought_into_sight_once_it_is_laid_out() {
        var page = makeLatePage()
        verify(page.openRow("sources.store-limit"))
        var group = pane(page, "sources")
        var row = child(group, "setting:sources.store-limit")
        compare(group.wantedRow, "sources.store-limit")      // not there yet: held
        wait(300)
        group.rowsAnswered = true                            // the rows' own answer
        wait(300)
        group.listAnswered = true                            // the list above them, later
        waitForRendering(group)
        tryVerify(function() { return inSight(group, row) }, 2000, "the row is in sight")
        verify(row.flashing, "lit once it is brought into sight")
        compare(group.wantedRow, "")
        var put = group.contentY
        verify(put > 1000)
        wait(400)
        compare(group.contentY, put)                         // once, and left there
    }

    // The wait for a row ends after five seconds, when the person scrolls, and when another row
    // is wanted; nothing moves afterwards.
    function test_the_wait_for_a_row_ends_after_five_seconds_or_at_the_persons_own_scroll() {
        var page = makeLatePage()
        verify(page.openRow("sources.store-limit"))
        var group = pane(page, "sources")
        var row = child(group, "setting:sources.store-limit")
        wait(4500)
        compare(group.wantedRow, "sources.store-limit", "still waited for")
        tryCompare(group, "wantedRow", "", 1200)              // given up after five seconds
        group.rowsAnswered = true
        group.listAnswered = true
        wait(400)
        compare(group.contentY, 0)
        verify(!row.flashing)

        // the person's own scroll of the group ends the wait: here the list is in, and the
        // rows are not yet
        group.rowsAnswered = false
        waitForRendering(group)
        verify(group.contentHeight > group.height)
        verify(page.openRow("sources.store-limit"))
        compare(group.wantedRow, "sources.store-limit")
        mouseWheel(group, group.width / 2, group.height / 2, 0, -120)
        tryCompare(group, "wantedRow", "", 1000)
        var scrolled = group.contentY
        group.rowsAnswered = true
        wait(400)
        compare(group.contentY, scrolled)
        verify(!row.flashing)

        // another wanted row ends it too
        group.rowsAnswered = false
        group.listAnswered = false
        group.contentY = 0
        verify(page.openRow("sources.store-limit"))
        verify(page.openRow("advanced.formats"))
        compare(group.wantedRow, "")
        page.openGroup("sources")
        group.rowsAnswered = true
        group.listAnswered = true
        wait(400)
        verify(!row.flashing)
    }

    function test_search_never_shows_what_the_person_may_not_see() {
        apiClient.homeRole = "viewer"
        apiClient.capabilities = viewerCan
        var page = makePage()
        page.setSearchQuery("vpn")
        compare(page.matches.length, 0)
        page.setSearchQuery("graphics")
        compare(page.matches.length, 0)
        page.setSearchQuery("server")
        var names = page.matches.map(function(match) { return match.name })
        verify(names.indexOf("server.address") >= 0)
        verify(names.indexOf("server.graphics") < 0)
        verify(!page.openRow("privacy.way"))
    }

    function test_the_index_names_every_row_once_and_every_row_has_its_words() {
        var page = makePage()
        var seen = ({}), count = 0
        var groups = page.index.groups
        for (var g = 0; g < groups.length; ++g) {
            verify(groups[g].title !== "" && groups[g].subtitle !== "" && groups[g].summary !== "")
            for (var s = 0; s < groups[g].sections.length; ++s) {
                var section = groups[g].sections[s]
                verify(section.title !== "")
                for (var r = 0; r < section.rows.length; ++r) {
                    var name = section.rows[r]
                    verify(seen[name] === undefined, name + " is listed twice")
                    seen[name] = true
                    count += 1
                    var row = page.index.row(name)
                    compare(row.group, groups[g].id)
                    compare(row.section, section.id)
                    verify(row.title !== "" && row.help !== "", name + " has a title and a help line")
                    verify(row.title.length <= 40, name + ": a title is short")
                    verify(["you", "admin", "owner", "live", "live-owner", "live-setup", "scan"].indexOf(row.who) >= 0, name + " says who it is for")
                }
            }
        }
        compare(count, 59)
        compare(Object.keys(page.index.rows).length, 59)
        compare(page.index.row("nothing.here").who, "nobody")
    }

    function test_the_page_asks_the_person_before_something_drastic() {
        var page = makePage()
        var done = 0
        page.confirm({ title: "Stop this video?", message: "It stops for whoever is watching.", confirmText: "Stop", destructive: true,
                       accepted: function() { done += 1 } })
        tryVerify(function() { return page.sheet.opened })
        compare(child(page.sheet.contentItem, "confirmTitle").text, "Stop this video?")
        mouseClick(child(page.sheet.contentItem, "confirmCancel"))
        tryVerify(function() { return !page.sheet.visible })
        compare(done, 0)
    }
}
