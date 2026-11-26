import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// "Where each download goes", in Advanced, alone in its group on the real Settings page with its
// real store, on a stand-in client. What it asks for and when, that every change asks first and
// a refusal sends nothing, what each change sends and that it is sent once, that a choice waits
// for the server before it moves, "Saved" or what went wrong beside the line or row that was
// changed, and who sees the rows.
TestCase {
    id: testCase
    name: "GlasshouseSettingsAdvancedDownloads"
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

    Component { id: myGroup; Settings.SettingsPane { groupId: "advanced"; Settings.AdvancedDownloadsPart {} } }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "advanced"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": myGroup
            })
        }
    }
    Component { id: folderComponent; Glasshouse.FolderLabel {} }

    // ---- the server's answers, in its own shapes (see the store's own test) ----
    readonly property string qb: "f40d6b91-eb45-59c6-b27b-696d6ccb704e"
    readonly property string nzb: "54524143-75d2-5bf3-bc0b-e2ab7cbba029"
    readonly property string streamer: "74d7bfa6-0dd2-4f8a-9e6f-86f43bc6f015"
    readonly property string addOn: "elx:publisher/torrentio-source"
    readonly property string torrentsKey: "downloaders.torrent.default|default"
    readonly property string usenetKey: "downloaders.usenet.default|default"
    readonly property string debridKey: "acquisition.debrid.default|default"
    readonly property string streamsKey: "acquisition.http_stream.default|default"
    readonly property string addOnTorrentsKey: "downloaders.torrent.default|" + addOn
    readonly property string addOnDebridKey: "acquisition.debrid.default|" + addOn

    function candidate(id, kind, ext, impl, health) {
        return { providerId: id, providerKind: kind, extensionId: ext, implementation: impl, healthState: health, selected: true }
    }
    function pass() { return { code: "download_route_provider_selected", status: "pass", detail: "The route resolves to a concrete acquisition provider." } }
    function route(fields) {
        return Object.assign({
            logicalId: "downloaders.torrent.default", ownerId: "default", ownerLabel: "Default", role: "torrent",
            bindingKind: "managed_protected", providerId: null, profileId: "cloudflare-warp", status: "selected", inherited: false,
            selectedProviderId: qb, selectedProviderKind: "managed", selectedExtensionId: "elixir.modules.qbittorrent",
            category: null, downloadPath: null, allowSharedPath: false,
            candidates: [candidate(qb, "managed", "elixir.modules.qbittorrent", "qbittorrent", "healthy")],
            checks: [pass()], blocker: null
        }, fields || ({}))
    }
    // A new server: the built-in VPN is on, no debrid service is set up.
    function fresh() {
        return [
            route(),
            route({ logicalId: "downloaders.usenet.default", role: "usenet", selectedProviderId: nzb, selectedExtensionId: "elixir.modules.nzbget",
                    candidates: [candidate(nzb, "managed", "elixir.modules.nzbget", "nzbget", "unknown")] }),
            route({ logicalId: "acquisition.debrid.default", role: "debrid_resolver", bindingKind: "auto", profileId: null, status: "auto",
                    selectedProviderId: null, selectedProviderKind: null, selectedExtensionId: null, candidates: [],
                    checks: [{ code: "download_route_provider_missing", status: "fail", detail: "Active debrid service is not configured" }],
                    blocker: "Active debrid service is not configured" }),
            route({ logicalId: "acquisition.http_stream.default", role: "http_stream", bindingKind: "auto", profileId: null, status: "auto",
                    selectedProviderId: streamer, selectedExtensionId: "elixir.core.http_stream_materializer",
                    candidates: [candidate(streamer, "managed", "elixir.core.http_stream_materializer", "elixir_http_stream_materializer", "healthy")] })
        ]
    }
    // The same with one add-on whose torrents follow the default and whose debrid has nothing chosen.
    function world() {
        var all = fresh()
        all[1].candidates[0].healthState = "unhealthy"
        all.push(route({ logicalId: "acquisition.debrid.default", ownerId: addOn, ownerLabel: "Torrentio", role: "debrid_resolver",
                         bindingKind: "auto", profileId: null, status: "auto", selectedProviderId: null, selectedProviderKind: null,
                         selectedExtensionId: null, category: "elxpublishertorrentio-source-debrid",
                         downloadPath: "/downloads/elxpublishertorrentio-source-debrid", candidates: [],
                         checks: [{ code: "download_route_provider_missing", status: "fail", detail: "Active debrid service is not configured" }],
                         blocker: "Active debrid service is not configured" }))
        all.push(route({ ownerId: addOn, ownerLabel: "Torrentio", profileId: null, status: "inherited", inherited: true,
                         category: "elxpublishertorrentio-source-torrent", downloadPath: "/downloads/elxpublishertorrentio-source-torrent",
                         checks: [pass(), { code: "download_route_inherits_default", status: "warn", detail: "This extension route inherits the default acquisition provider until an override is selected." }] }))
        return all
    }
    // The same with one debrid service set up. With nothing chosen the server picks it, as it
    // does once one is added.
    readonly property string rd: "c3333333-3333-4333-8333-333333333333"
    readonly property string goneRd: "e5555555-5555-4555-8555-555555555555"
    function withDebrid() {
        var all = world()
        for (var i = 2; i <= 4; i += 2) {
            all[i].candidates = [candidate(rd, "debrid", "elixir.modules.realdebrid", "realdebrid", "healthy")]
            all[i].selectedProviderId = rd
            all[i].selectedProviderKind = "debrid"
            all[i].checks = [pass()]
            all[i].blocker = null
        }
        return all
    }
    // The same, with the debrid kinds pinned to a debrid service that has since gone: they use
    // none, and the one that is set up would be used again once asked for.
    function debridGone() {
        var all = withDebrid()
        for (var i = 2; i <= 4; i += 2) {
            all[i].bindingKind = "debrid"
            all[i].status = "selected"
            all[i].providerId = goneRd
            all[i].selectedProviderId = null
            all[i].selectedProviderKind = null
            all[i].checks = [{ code: "download_route_provider_binding_unmatched", status: "fail", detail: "Active debrid service is not configured" }]
            all[i].blocker = "Active debrid service is not configured"
        }
        return all
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.downloadBrokerRoutes = ({})
        sessionManager.reset()
        testWindow.width = 1280
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The server answers the last request of this name: the list as it now is, then the ticket.
    function serverSays(name, routes) {
        apiClient.says({ downloadBrokerRoutes: { routes: routes } })
        verify(apiClient.answer(undefined, apiClient.ticketOf(name)) !== 0, "nothing waiting for " + name)
    }
    function refuse(name, words) {
        verify(apiClient.answer(words, apiClient.ticketOf(name)) !== 0, "nothing waiting for " + name)
    }

    // The page with Advanced open and, unless `waiting`, the list in.
    function makePage(routes, waiting) {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        apiClient.settleFacts()
        tryVerify(function() { return group(page) !== null })
        if (apiClient.sent("fetchDownloadBrokerRoutes") > 0 && waiting !== true) {
            serverSays("fetchDownloadBrokerRoutes", routes === undefined ? world() : routes)
        }
        waitForRendering(page, 1000)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:advanced").item }
    function row(page, name) { return child(group(page), "setting:" + name) }
    function line(page, key) { return child(group(page), "routeLine:" + key) }
    function sentChanges() { return apiClient.sent("updateDownloadBrokerRouteKeeping") }
    function change() { return apiClient.last("updateDownloadBrokerRouteKeeping").args }
    function bring(page, name) {
        verify(group(page).reveal(name))
        waitForRendering(page, 1000)
    }
    // Every choice sits its menu in the same overlay: the one that is open is the one shown.
    function openPanel(item) {
        if (item.objectName === "selectPanel" && item.visible) {
            return item
        }
        for (var i = 0; i < item.children.length; ++i) {
            var found = openPanel(item.children[i])
            if (found !== null) {
                return found
            }
        }
        return null
    }
    // Opens the choice with a click and picks with the keys, as a person would. (A click on an
    // option would also press whatever lies under the menu: see the report.)
    function pick(page, select, value) {
        mouseClick(select)
        tryVerify(function() { return select.open })
        var panel = openPanel(select.Overlay.overlay)
        verify(panel !== null)
        compare(panel.options, select.labels)
        var at = select.indexOfValue(value)
        verify(at >= 0, "no option " + value)
        tryVerify(function() { return panel.activeFocus })
        var steps = (at - panel.hoveredIndex + panel.options.length) % panel.options.length
        if (panel.hoveredIndex < 0) {
            steps = at + 1
        }
        for (var i = 0; i < steps; ++i) {
            keyClick(Qt.Key_Down)
        }
        compare(panel.hoveredIndex, at)
        keyClick(Qt.Key_Return)
        tryVerify(function() { return !select.menuShowing })
    }
    function sheetOpen(page) {
        tryVerify(function() { return page.sheet.opened })
        return page.sheet.contentItem
    }
    function accept(page) {
        var sheet = sheetOpen(page)
        waitForRendering(page, 1000)
        mouseClick(child(sheet, "confirmAccept"))
        tryVerify(function() { return !page.sheet.visible })
    }
    function cancel(page) {
        var sheet = sheetOpen(page)
        waitForRendering(page, 1000)
        mouseClick(child(sheet, "confirmCancel"))
        tryVerify(function() { return !page.sheet.visible })
    }

    function test_it_asks_once_when_shown_and_shows_nothing_made_up_meanwhile() {
        var page = makePage(undefined, true)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)             // the first time it comes into sight
        compare(apiClient.outsideTickets, 0)
        verify(!row(page, "advanced.routes").visible)
        verify(!row(page, "advanced.default-app").visible)
        verify(!child(group(page), "section:where-each-download-goes").visible)
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.visible })                    // after a moment
        tryVerify(function() { return child(notice, "loadNoticeLoading").visible })
        compare(child(notice, "loadNoticeLoading").text, "Checking where each kind of download goes…")
        serverSays("fetchDownloadBrokerRoutes", world())
        verify(!notice.visible)
        verify(child(group(page), "section:where-each-download-goes").visible)
        verify(row(page, "advanced.routes").visible)
        verify(row(page, "advanced.default-app").visible)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        compare(sentChanges(), 0)                                           // showing changes nothing
    }

    function test_a_failed_first_load_says_so_and_can_be_tried_again() {
        var page = makePage(undefined, true)
        refuse("fetchDownloadBrokerRoutes", "Connection refused")
        var notice = child(group(page), "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not check where each kind of download goes. The server did not answer.")
        verify(!row(page, "advanced.routes").visible)
        waitForRendering(page, 1000)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        mouseClick(child(notice, "loadNoticeAgain"))                        // busy: nothing more
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        serverSays("fetchDownloadBrokerRoutes", fresh())
        verify(!notice.visible)
        verify(row(page, "advanced.routes").visible)
    }

    function test_each_kind_has_a_line_with_its_app_folder_and_problems() {
        var page = makePage(world())
        var lines = child(group(page), "routeLines")
        var keys = [torrentsKey, usenetKey, debridKey, streamsKey, addOnTorrentsKey, addOnDebridKey]
        var titles = ["Torrents", "Usenet", "Debrid", "Streams", "Torrentio: torrents", "Torrentio: debrid"]
        for (var i = 0; i < keys.length; ++i) {
            compare(child(child(line(page, keys[i]), "routeSubRow"), "subRowTitle").text, titles[i])
        }
        var torrents = line(page, torrentsKey)
        compare(child(torrents, "subRowDetail").text, "Elixir's downloader, through the VPN")
        verify(!child(torrents, "subRowProblem").visible)
        verify(!child(torrents, "routeFolder").visible)                     // the app picks the folder: nothing shown
        verify(child(torrents, "routeChoice").visible)
        compare(child(torrents, "selectValue").text, "Elixir's downloader")
        verify(!child(torrents, "routePutBack").visible)
        // a warning is said, with a word for it, but not in red
        var usenet = line(page, usenetKey)
        compare(child(usenet, "subRowDetail").text, "Elixir's downloader, through the VPN · The app did not answer when last checked.")
        verify(!child(usenet, "subRowProblem").visible)
        verify(child(usenet, "routeNeedsLook").visible)
        compare(child(child(usenet, "routeNeedsLook"), "statusWord").text, "Needs a look")
        verify(!child(torrents, "routeNeedsLook").visible)
        // debrid: no choice, no debrid service to put it back to, the problem in plain words
        var debrid = line(page, debridKey)
        // no debrid service at all is a plain fact, said quietly: not red, no "Needs a look"
        compare(child(debrid, "subRowDetail").text, "None set up yet")
        verify(!child(debrid, "subRowProblem").visible)
        verify(!child(debrid, "routeChoice").visible)
        verify(!child(debrid, "routePutBack").visible)
        verify(!child(debrid, "routeNeedsLook").visible)
        // streams: nothing to choose, and nothing chosen is said in the app's words
        var streams = line(page, streamsKey)
        compare(child(streams, "subRowDetail").text, "Elixir's downloader (picked by Elixir)")
        verify(!child(streams, "routeChoice").visible)
        verify(!child(streams, "routePutBack").visible)
        // an add-on's torrents follow the default and go to their own folder
        var addOnTorrents = line(page, addOnTorrentsKey)
        compare(child(addOnTorrents, "subRowDetail").text, "Elixir's downloader, through the VPN · Follows the default")
        var folder = child(addOnTorrents, "routeFolder")
        verify(folder.visible)
        compare(child(folder, "folderName").text, "elxpublishertorrentio-source-torrent")
        compare(child(folder, "folderContainer").text, "in downloads")
        compare(folder.Accessible.name, "Folder /downloads/elxpublishertorrentio-source-torrent")
        verify(!child(line(page, addOnDebridKey), "routePutBack").visible)
        verify(!child(group(page), "routesEmpty").visible)
    }

    function test_a_change_asks_first_and_a_refusal_sends_nothing() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var select = child(line(page, torrentsKey), "routeChoice")
        pick(page, select, "external")
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Change the app for torrents?")
        compare(child(sheet, "confirmMessage").text, "Torrents will use your own download apps. These downloads will no longer go through the VPN."
                + " Their folder stays the same. You can change this back here.")
        compare(child(sheet, "confirmAccept").text, "Change")
        verify(page.sheet.destructive)
        cancel(page)
        compare(sentChanges(), 0)
        compare(child(select, "selectValue").text, "Elixir's downloader")
        verify(!select.busy)
    }

    function test_a_change_is_sent_once_waits_for_the_server_and_says_saved_on_its_line() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var torrents = line(page, torrentsKey)
        var select = child(torrents, "routeChoice")
        pick(page, select, "external")
        accept(page)
        compare(sentChanges(), 1)
        // the kind's VPN goes back with it; nothing worked out from the screen
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", "default", { profileId: "cloudflare-warp" }]))
        compare(apiClient.outsideTickets, 0)
        verify(select.busy)
        compare(child(select, "selectValue").text, "Elixir's downloader")   // not moved by the click
        mouseClick(select)                                                  // busy: offers nothing
        wait(20)
        verify(!select.open)
        compare(sentChanges(), 1)
        tryVerify(function() { return child(torrents, "subRowState").visible })   // the spinner, beside the line
        verify(!child(torrents, "subRowSaved").visible)
        var all = world()
        all[0].bindingKind = "external"
        all[0].selectedProviderKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        verify(!select.busy)
        compare(child(select, "selectValue").text, "My own download apps")
        verify(child(torrents, "subRowSaved").visible)
        verify(!child(torrents, "routeSubRow").asking)
        verify(!child(line(page, usenetKey), "subRowSaved").visible)       // beside the line that changed, and only there
        verify(!child(row(page, "advanced.default-app"), "rowSaved").visible)
        compare(sentChanges(), 1)
        // back to Elixir's downloader: nothing about the VPN to warn of
        pick(page, select, "managed_protected")
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmMessage").text, "Torrents will use Elixir's downloader. Their folder stays the same. You can change this back here.")
        verify(!page.sheet.destructive)
        accept(page)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "managed_protected", "default", { profileId: "cloudflare-warp" }]))
    }

    function test_an_add_ons_kind_that_follows_the_default_says_it_will_stop() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        pick(page, child(line(page, addOnTorrentsKey), "routeChoice"), "external")
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Change the app for Torrentio's torrents?")
        compare(child(sheet, "confirmMessage").text, "Torrentio's torrents will use your own download apps. These downloads will no longer go through the VPN."
                + " From now on they no longer follow the default. Their folder stays the same. You can change this back here.")
        accept(page)
        // following the default, it keeps nothing of its own: the folder is the server's to work out
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", addOn, {}]))
    }

    function test_a_refused_change_is_said_on_its_line_and_can_be_sent_again() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var usenet = line(page, usenetKey)
        pick(page, child(usenet, "routeChoice"), "external")
        accept(page)
        refuse("updateDownloadBrokerRouteKeeping", "The server is busy")
        compare(child(usenet, "selectValue").text, "Elixir's downloader")    // still what the server has
        verify(child(usenet, "subRowFailure").visible)
        compare(child(usenet, "subRowFailureText").text, "Could not change the app. The server said: \u201CThe server is busy\u201D.")
        verify(!child(line(page, torrentsKey), "subRowFailure").visible)
        verify(!child(usenet, "subRowSaved").visible)
        var again = child(usenet, "subRowTryAgain")
        verify(again.visible)
        waitForRendering(page, 1000)
        // the change asked first, so "Try again" asks again, and a no sends nothing
        mouseClick(again)
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Change the app for Usenet?")
        cancel(page)
        compare(sentChanges(), 1)
        mouseClick(again)
        accept(page)
        compare(sentChanges(), 2)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.usenet.default", "external", "default", { profileId: "cloudflare-warp" }]))
        var all = world()
        all[1].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        verify(!child(usenet, "subRowFailure").visible)
        verify(!again.visible)
        compare(child(usenet, "selectValue").text, "My own download apps")
    }

    function test_a_refusal_in_the_servers_terms_is_said_in_plain_words() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var usenet = line(page, usenetKey)
        pick(page, child(usenet, "routeChoice"), "external")
        accept(page)
        refuse("updateDownloadBrokerRouteKeeping", "provider '54524143' does not match binding kind 'external'")
        var words = child(usenet, "subRowFailureText").text
        compare(words, "Could not change the app. That app cannot be used for this kind of download any more.")
        verify(!/binding|provider|route/i.test(words))
    }

    function test_a_change_whose_list_did_not_come_after_it_says_saved() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var torrents = line(page, torrentsKey)
        pick(page, child(torrents, "routeChoice"), "external")
        accept(page)
        verify(apiClient.answer("Connection refused", apiClient.ticketOf("updateDownloadBrokerRouteKeeping"), "/api/v1/download-broker/routes", true) !== 0)
        verify(child(torrents, "subRowSaved").visible)                     // the change was made
        verify(!child(torrents, "subRowFailure").visible)
        verify(child(torrents, "routeSubRow").ask.stale)
        verify(!child(torrents, "routeChoice").busy)
        // the line says it may be out of date, and the list is asked for again to catch up
        verify(child(torrents, "subRowStale").visible)
        compare(child(torrents, "subRowStale").text, "What is shown here may be out of date.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        compare(apiClient.outsideTickets, 0)
        var all = world()
        all[0].bindingKind = "external"
        all[0].selectedProviderKind = "external"
        serverSays("fetchDownloadBrokerRoutes", all)
        compare(child(torrents, "selectValue").text, "My own download apps")
        // caught up: what is shown is current again, so the line no longer says otherwise
        verify(!child(torrents, "routeSubRow").ask.stale)
        verify(!child(torrents, "subRowStale").visible)
        compare(sentChanges(), 1)                                           // nothing sent again
    }

    function test_a_default_change_whose_list_did_not_come_asks_for_it_again() {
        var page = makePage(world())
        bring(page, "advanced.default-app")
        var defaultRow = row(page, "advanced.default-app")
        pick(page, child(defaultRow, "defaultChoice"), "external")
        accept(page)
        verify(apiClient.answer("Connection refused", apiClient.ticketOf("updateDownloadBrokerRouteKeeping"), "/api/v1/download-broker/routes", true) !== 0)
        var all = world()
        all[0].bindingKind = "external"
        all[1].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        verify(child(defaultRow, "rowSaved").visible)
        verify(child(defaultRow, "rowStale").visible)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)             // asked again in the background
        serverSays("fetchDownloadBrokerRoutes", all)
        compare(child(child(defaultRow, "defaultChoice"), "selectValue").text, "My own download apps")
        verify(!child(defaultRow, "rowStale").visible)                      // caught up
        compare(sentChanges(), 2)
    }

    // The answer to a line's change could not be read: it may have been made, so the line says
    // only that, and asks for the list. Once the list shows the app that was asked for, the
    // words go.
    function test_a_change_whose_answer_could_not_be_read_is_settled_by_the_list() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var torrents = line(page, torrentsKey)
        pick(page, child(torrents, "routeChoice"), "external")
        accept(page)
        refuse("updateDownloadBrokerRouteKeeping", "Download broker route response was not an object.")
        compare(child(torrents, "subRowFailureText").text, "The server's answer could not be read, so it is not known whether the app changed.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)             // the list is asked for again
        compare(apiClient.outsideTickets, 0)
        var all = world()
        all[0].bindingKind = "external"
        all[0].selectedProviderKind = "external"
        serverSays("fetchDownloadBrokerRoutes", all)
        compare(child(torrents, "selectValue").text, "My own download apps")
        verify(!child(torrents, "subRowFailure").visible)
        verify(!child(torrents, "subRowSaved").visible)                     // not "Saved": the server did not say so
        compare(sentChanges(), 1)
    }

    // The same, when the list shows the app as it was: the words stay, and "Try again" asks first.
    function test_a_change_whose_answer_could_not_be_read_keeps_its_words_while_the_list_disagrees() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var torrents = line(page, torrentsKey)
        pick(page, child(torrents, "routeChoice"), "external")
        accept(page)
        refuse("updateDownloadBrokerRouteKeeping", "Download broker route response was not an object.")
        serverSays("fetchDownloadBrokerRoutes", world())
        verify(child(torrents, "subRowFailure").visible)
        verify(child(torrents, "subRowTryAgain").visible)
        compare(child(torrents, "selectValue").text, "Elixir's downloader")
    }

    // A default change whose answer could not be read: the reloaded list settles it.
    function test_a_default_change_whose_answer_could_not_be_read_is_settled_by_the_list() {
        var page = makePage(world())
        bring(page, "advanced.default-app")
        var defaultRow = row(page, "advanced.default-app")
        pick(page, child(defaultRow, "defaultChoice"), "external")
        accept(page)
        refuse("updateDownloadBrokerRouteKeeping", "Download broker route response was not an object.")
        var all = world()
        all[1].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        compare(child(defaultRow, "rowProblemText").text, "Usenet changed. It is not known whether torrents changed: the server's answer could not be read.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        all[0].bindingKind = "external"
        serverSays("fetchDownloadBrokerRoutes", all)
        verify(!child(defaultRow, "rowProblem").visible)
        compare(child(child(defaultRow, "defaultChoice"), "selectValue").text, "My own download apps")
        compare(sentChanges(), 2)
    }

    // A line's change with no answer: the Select comes back, the words say it is not known, and
    // the list is asked for; once it shows the app that was asked for, the words go.
    function test_a_change_with_no_answer_lets_go_and_the_list_settles_it() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var torrents = line(page, torrentsKey)
        var ask = child(torrents, "routeSubRow").ask
        ask.limit = 40
        pick(page, child(torrents, "routeChoice"), "external")
        accept(page)
        tryVerify(function() { return !ask.busy })
        verify(!child(torrents, "routeChoice").busy)
        compare(child(torrents, "subRowFailureText").text, ask.gaveUpWords)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        var all = world()
        all[0].bindingKind = "external"
        all[0].selectedProviderKind = "external"
        serverSays("fetchDownloadBrokerRoutes", all)
        verify(!child(torrents, "subRowFailure").visible)
        compare(child(torrents, "selectValue").text, "My own download apps")
        compare(sentChanges(), 1)
    }

    // A line's change given up on after the person has left the group: the list is not asked
    // for while they are away, and once they come back it is asked for once and settles it.
    function test_a_change_given_up_on_out_of_sight_asks_for_nothing_until_back() {
        var page = makePage(world())
        bring(page, "advanced.routes")
        var torrents = line(page, torrentsKey)
        var ask = child(torrents, "routeSubRow").ask
        ask.limit = 1000
        pick(page, child(torrents, "routeChoice"), "external")
        accept(page)
        verify(ask.busy)
        page.openGroup("playback")
        tryVerify(function() { return !ask.busy })
        wait(60)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)             // nothing asked while away
        page.openGroup("advanced")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)             // once, now that it is seen
        compare(child(torrents, "subRowFailureText").text, ask.gaveUpWords)
        var all = world()
        all[0].bindingKind = "external"
        all[0].selectedProviderKind = "external"
        serverSays("fetchDownloadBrokerRoutes", all)
        verify(!child(torrents, "subRowFailure").visible)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        compare(sentChanges(), 1)
    }

    // "Use the debrid service again…" on a kind already set to the debrid service but pinned to
    // one that has gone, and an answer that could not be read: a list that looks as it did before
    // the press settles nothing. Only one that shows the debrid service in use does.
    function test_an_unread_put_back_stays_unsettled_while_the_list_looks_as_before() {
        var page = makePage(debridGone())
        bring(page, "advanced.routes")
        var debrid = line(page, debridKey)
        waitForRendering(page, 1000)
        mouseClick(child(debrid, "routePutBack"))
        accept(page)
        refuse("updateDownloadBrokerRouteKeeping", "Download broker route response was not an object.")
        var words = "The server's answer could not be read, so it is not known whether the app changed."
        compare(child(debrid, "subRowFailureText").text, words)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        serverSays("fetchDownloadBrokerRoutes", debridGone())               // as it was before the press
        verify(child(debrid, "subRowFailure").visible)
        compare(child(debrid, "subRowFailureText").text, words)
        // the next look shows the debrid service in use: now it is settled
        page.openGroup("playback")
        page.openGroup("advanced")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 3)
        var all = debridGone()
        all[2] = withDebrid()[2]
        all[2].bindingKind = "debrid"
        all[2].status = "selected"
        serverSays("fetchDownloadBrokerRoutes", all)
        verify(!child(debrid, "subRowFailure").visible)
        verify(!child(debrid, "subRowSaved").visible)                       // not "Saved": the server did not say so
        compare(sentChanges(), 1)
    }

    // A first look that never answers: the notice says so and offers "Try again".
    function test_a_first_load_that_never_answers_can_be_tried_again() {
        var page = makePage(undefined, true)
        page.routes.loadLimit = 50
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.failed })
        compare(child(notice, "loadNoticeFailed").text, "Could not check where each kind of download goes. The server did not answer.")
        verify(!row(page, "advanced.routes").visible)
        waitForRendering(page, 1000)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        serverSays("fetchDownloadBrokerRoutes", world())
        verify(!notice.visible)
        verify(row(page, "advanced.routes").visible)
    }

    function test_a_narrow_line_still_reads() {
        testWindow.width = 980                                             // the page at its narrowest
        var page = makePage(world())
        bring(page, "advanced.routes")
        var addOnTorrents = line(page, addOnTorrentsKey)
        var sub = child(addOnTorrents, "routeSubRow")
        verify(sub.narrow)                                                 // the controls go under the words
        var title = child(sub, "subRowTitle")
        verify(!title.truncated)
        verify(child(sub, "subRowDetail").lineCount <= 2)
        var folder = child(addOnTorrents, "routeFolder")
        verify(folder.width <= Math.round(addOnTorrents.width * 0.3))
        verify(child(folder, "folderName").width >= 90)                    // the folder's name still reads
    }

    function test_debrid_in_use_offers_nothing_to_put_back() {
        var page = makePage(withDebrid())
        bring(page, "advanced.routes")
        var debrid = line(page, debridKey)
        compare(child(debrid, "subRowDetail").text, "Your debrid service: Real-Debrid (picked by Elixir)")
        verify(!child(debrid, "routePutBack").visible)                     // pressing it would change nothing
        verify(!child(line(page, addOnDebridKey), "routePutBack").visible)
    }

    function test_debrid_is_put_back_after_asking() {
        var page = makePage(debridGone())
        bring(page, "advanced.routes")
        var debrid = line(page, debridKey)
        compare(child(debrid, "subRowProblem").text, "The debrid service chosen here is no longer set up.")
        var button = child(debrid, "routePutBack")
        verify(button.visible)
        compare(button.text, "Use the debrid service again…")
        verify(child(line(page, addOnDebridKey), "routePutBack").visible)
        verify(!child(line(page, torrentsKey), "routePutBack").visible)
        waitForRendering(page, 1000)
        mouseClick(button)
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Use your debrid service for debrid downloads again?")
        compare(child(sheet, "confirmMessage").text, "Downloads that need a debrid service will go to your debrid service again. The folder stays the same.")
        compare(child(sheet, "confirmAccept").text, "Use again")
        cancel(page)
        compare(sentChanges(), 0)
        mouseClick(button)
        accept(page)
        compare(sentChanges(), 1)
        compare(JSON.stringify(change()), JSON.stringify(["acquisition.debrid.default", "debrid", "default", {}]))
        verify(button.busy)
        mouseClick(button)                                                  // busy: no second question, nothing sent
        wait(20)
        verify(!page.sheet.opened)
        compare(sentChanges(), 1)
        var all = debridGone()
        all[2] = withDebrid()[2]
        all[2].bindingKind = "debrid"
        all[2].status = "selected"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        verify(!button.visible)                                             // on the debrid service now: nothing to put back
        verify(child(debrid, "subRowSaved").visible)
    }

    // An add-on's debrid that follows a default pinned to a debrid service that has gone, with one
    // other set up: putting it back gives it a choice of its own, and the question says so.
    function test_putting_back_a_debrid_that_follows_the_default_says_it_will_stop_following() {
        var all = debridGone()
        all[4] = Object.assign({}, all[4], { status: "inherited", inherited: true, providerId: null })
        var page = makePage(all)
        bring(page, "advanced.routes")
        var debrid = line(page, addOnDebridKey)
        verify(child(debrid, "subRowDetail").text.indexOf("Follows the default") >= 0)
        var button = child(debrid, "routePutBack")
        verify(button.visible)
        waitForRendering(page, 1000)
        mouseClick(button)
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Use your debrid service for Torrentio's debrid downloads again?")
        compare(child(sheet, "confirmMessage").text, "Downloads that need a debrid service will go to your debrid service again."
                + " From now on they no longer follow the default. The folder stays the same.")
        accept(page)
        compare(JSON.stringify(change()), JSON.stringify(["acquisition.debrid.default", "debrid", addOn, {}]))
        // the default's own line says nothing of following
        refuse("updateDownloadBrokerRouteKeeping", "The server is busy")
        mouseClick(child(line(page, debridKey), "routePutBack"))
        sheet = sheetOpen(page)
        compare(child(sheet, "confirmMessage").text, "Downloads that need a debrid service will go to your debrid service again. The folder stays the same.")
        cancel(page)
    }

    function test_an_add_ons_debrid_is_put_back_after_asking_and_try_again_asks_again() {
        var page = makePage(debridGone())
        bring(page, "advanced.routes")
        var debrid = line(page, addOnDebridKey)
        var button = child(debrid, "routePutBack")
        waitForRendering(page, 1000)
        mouseClick(button)
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Use your debrid service for Torrentio's debrid downloads again?")
        accept(page)
        compare(JSON.stringify(change()), JSON.stringify(["acquisition.debrid.default", "debrid", addOn, {}]))
        refuse("updateDownloadBrokerRouteKeeping", "The server is busy")
        var again = child(debrid, "subRowTryAgain")
        verify(again.visible)
        waitForRendering(page, 1000)
        mouseClick(again)
        sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Use your debrid service for Torrentio's debrid downloads again?")
        cancel(page)
        compare(sentChanges(), 1)                                           // nothing sent without a yes
    }

    function test_the_default_app_asks_first_then_changes_both() {
        var page = makePage(world())
        bring(page, "advanced.default-app")
        var defaultRow = row(page, "advanced.default-app")
        var select = child(defaultRow, "defaultChoice")
        compare(child(select, "selectValue").text, "Elixir's downloader")
        verify(!child(defaultRow, "rowDetail").visible)
        pick(page, select, "external")
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Change the default app for torrents and Usenet?")
        compare(child(sheet, "confirmMessage").text, "Torrents and Usenet will both use your own download apps. They will no longer go through the VPN."
                + " Their folders stay the same. You can change this back here.")
        verify(page.sheet.destructive)
        cancel(page)
        compare(sentChanges(), 0)
        pick(page, select, "external")
        accept(page)
        compare(sentChanges(), 1)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", "default", { profileId: "cloudflare-warp" }]))
        verify(select.busy)
        compare(child(select, "selectValue").text, "Elixir's downloader")
        var all = world()
        all[0].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        compare(sentChanges(), 2)                                           // then Usenet
        compare(change()[0], "downloaders.usenet.default")
        verify(select.busy)
        verify(!child(defaultRow, "rowSaved").visible)
        all[1].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        verify(!select.busy)
        compare(child(select, "selectValue").text, "My own download apps")
        verify(child(defaultRow, "rowSaved").visible)
        verify(!child(line(page, torrentsKey), "subRowSaved").visible)      // the lines' own words stay quiet
        compare(sentChanges(), 2)
    }

    function test_the_default_app_says_which_kind_did_not_change() {
        var page = makePage(world())
        bring(page, "advanced.default-app")
        var defaultRow = row(page, "advanced.default-app")
        pick(page, child(defaultRow, "defaultChoice"), "external")
        accept(page)
        var all = world()
        all[0].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        refuse("updateDownloadBrokerRouteKeeping", "No")
        verify(child(defaultRow, "rowProblem").visible)
        compare(child(defaultRow, "rowProblemText").text, "Torrents changed, but Usenet did not. The server said: \u201CNo\u201D.")
        verify(!child(defaultRow, "rowSaved").visible)
        // the two differ now: neither is marked, and the row says what each uses
        var select = child(defaultRow, "defaultChoice")
        compare(child(select, "selectValue").text, "Torrents and Usenet differ")
        compare(select.current, -1)
        compare(child(defaultRow, "rowDetail").text, "Torrents: My own download apps · Usenet: Elixir's downloader")
        verify(child(defaultRow, "rowDetail").visible)
        waitForRendering(page, 1000)
        // the change asked first, so "Try again" asks again, and a no sends nothing
        mouseClick(child(defaultRow, "rowTryAgain"))
        var sheet = sheetOpen(page)
        compare(child(sheet, "confirmTitle").text, "Change the default app for torrents and Usenet?")
        cancel(page)
        compare(sentChanges(), 2)
        mouseClick(child(defaultRow, "rowTryAgain"))
        accept(page)
        compare(sentChanges(), 3)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.usenet.default", "external", "default", { profileId: "cloudflare-warp" }]))
        all[1].bindingKind = "external"
        serverSays("updateDownloadBrokerRouteKeeping", all)
        verify(!child(defaultRow, "rowProblem").visible)
        verify(!child(defaultRow, "rowDetail").visible)
        compare(child(select, "selectValue").text, "My own download apps")
    }

    function test_a_mixed_default_marks_neither_and_either_can_be_picked() {
        var all = fresh()
        all[1].bindingKind = "external"
        var page = makePage(all)
        bring(page, "advanced.default-app")
        var defaultRow = row(page, "advanced.default-app")
        var select = child(defaultRow, "defaultChoice")
        compare(child(select, "selectValue").text, "Torrents and Usenet differ")
        compare(select.options.length, 2)                                   // "differ" is said, not offered
        compare(child(defaultRow, "rowDetail").text, "Torrents: Elixir's downloader · Usenet: My own download apps")
        pick(page, select, "managed_protected")
        var sheet = sheetOpen(page)
        // keeping the VPN: nothing about the VPN is said
        compare(child(sheet, "confirmMessage").text, "Torrents and Usenet will both use Elixir's downloader."
                + " Their folders stay the same. You can change this back here.")
        verify(!page.sheet.destructive)
        accept(page)
        compare(sentChanges(), 1)                                           // torrents is already set: only Usenet
        compare(change()[0], "downloaders.usenet.default")
        compare(change()[1], "managed_protected")
    }

    function test_no_kinds_says_so() {
        var page = makePage([])
        verify(row(page, "advanced.routes").visible)
        var empty = child(group(page), "routesEmpty")
        verify(empty.visible)
        compare(empty.text, "The server has no kinds of download to show.")
    }

    function test_a_hidden_part_asks_for_nothing_and_asks_again_when_shown() {
        var page = makePage(world())
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        page.visible = false
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        page.visible = true
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        verify(row(page, "advanced.routes").visible)                       // keeps what it has meanwhile
        verify(!child(group(page), "loadNotice").visible)
        refuse("fetchDownloadBrokerRoutes", "Gone")
        verify(row(page, "advanced.routes").visible)
        verify(!child(group(page), "loadNotice").visible)
        page.openGroup("playback")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        page.openGroup("advanced")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 3)
    }

    function test_who_sees_the_rows() {
        // an admin who is not the owner sees them
        apiClient.homeRole = "member"
        var page = makePage(world())
        verify(row(page, "advanced.routes").visible)
        verify(row(page, "advanced.default-app").visible)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        // someone who may only look sees neither, no notice, and the server is not asked
        apiClient.forget()
        apiClient.capabilities = ["settings_view"]
        var other = makePage(undefined, true)
        verify(group(other) !== null)
        verify(!row(other, "advanced.routes").visible)
        verify(!row(other, "advanced.default-app").visible)
        verify(!child(group(other), "section:where-each-download-goes").visible)
        verify(!child(group(other), "loadNotice").visible)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 0)
    }

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage(world())
        var sections = page.index.group("advanced").sections
        var listed = []
        for (var s = 0; s < sections.length; ++s) {
            if (sections[s].id === "where-each-download-goes") {
                listed = sections[s].rows
            }
        }
        compare(listed, ["advanced.routes", "advanced.default-app"])
        for (var i = 0; i < listed.length; ++i) {
            var one = row(page, listed[i])
            verify(one.visible)
            compare(one.title, page.index.row(listed[i]).title)
            compare(one.help, page.index.row(listed[i]).help)
            compare(child(one, "rowTitle").text, page.index.row(listed[i]).title)
        }
        verify(row(page, "advanced.routes").stacked)
        compare(child(group(page), "section:where-each-download-goes").entry.title, "Where each download goes")
    }

    function test_a_folder_label_says_where_a_folder_is() {
        var label = createTemporaryObject(folderComponent, host, { path: "/srv/media/downloads" })
        verify(label.visible)
        compare(child(label, "folderName").text, "downloads")
        compare(child(label, "folderContainer").text, "in media")
        compare(child(label, "folderPath").text, "/srv/media/downloads")
        compare(label.Accessible.name, "Folder /srv/media/downloads")
        verify(!child(label, "folderTip").visible)                         // the full path only on hover
        label.x = 200; label.y = 200
        waitForRendering(label, 1000)
        mouseMove(label, label.width / 2, label.height / 2)
        tryVerify(function() { return child(label, "folderTip").visible })
        mouseMove(host, 5, 5)
        tryVerify(function() { return !child(label, "folderTip").visible })
        // a folder at the top says nothing of what it sits in, a Windows path reads the same
        label.path = "/downloads"
        verify(!child(label, "folderContainer").visible)
        label.path = "D:\\Media\\Downloads"
        compare(child(label, "folderName").text, "Downloads")
        compare(child(label, "folderContainer").text, "in Media")
        // a long name is cut short to the room it is given
        label.maxWidth = 140
        label.path = "/downloads/a-very-long-folder-name-that-will-not-fit-anywhere"
        compare(label.width, 140)
        verify(child(label, "folderName").width < child(label, "folderName").implicitWidth)
        // so small, the name comes first and what it sits in is left out
        verify(!child(label, "folderContainer").visible)
        verify(child(label, "folderName").width >= 140 - 45)
        label.maxWidth = 320
        verify(child(label, "folderContainer").visible)
        // no path, nothing shown
        label.path = ""
        verify(!label.visible)
        compare(label.width, 0)
    }
}
