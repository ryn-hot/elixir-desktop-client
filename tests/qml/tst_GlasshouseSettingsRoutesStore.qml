import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind "Where each download goes", alone, on a stand-in client. What it asks for and
// when, the words it gives each kind for every state the server can report, that a change sends
// back exactly what the kind has of its own, and the default change for torrents and Usenet,
// step by step and every way it can fail.
TestCase {
    id: testCase
    name: "GlasshouseSettingsRoutesStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property var downloadBrokerRoutes: ({})
        signal networkProtectionChanged()
        function fetchDownloadBrokerRoutes() { note("fetchDownloadBrokerRoutes", []) }
        function updateDownloadBrokerRouteKeeping(logicalId, bindingKind, ownerId, keep) {
            note("updateDownloadBrokerRouteKeeping", [logicalId, bindingKind, ownerId, keep])
        }
        // The server's answer: the list as it now is, then the ticket's own answer.
        function serverSays(routes) {
            downloadBrokerRoutes = { routes: routes }
            networkProtectionChanged()
            return answer()
        }
        // A sign-out dropped the oldest waiting ticket.
        function cancel() {
            var which = waiting[0]
            waiting = waiting.filter(function(one) { return one !== which })
            requestFinished(which, false, { ticket: which, ok: false, requests: 1, failed: 0, failures: [], cancelled: true, notSent: false })
        }
    }

    Window {
        id: testWindow
        width: 640; height: 480
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: storeComponent; Settings.RoutesStore {} }
    Component { id: askComponent; Glasshouse.Ask { failWords: "Could not change the app." } }

    readonly property string qb: "f40d6b91-eb45-59c6-b27b-696d6ccb704e"
    readonly property string nzb: "54524143-75d2-5bf3-bc0b-e2ab7cbba029"
    readonly property string streamer: "74d7bfa6-0dd2-4f8a-9e6f-86f43bc6f015"
    readonly property string addOn: "elx:publisher/torrentio-source"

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
    // The four rows of the whole server on a new server: startup turned on the built-in VPN.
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
    // The same with one add-on whose debrid kind has nothing stored and whose torrents follow the
    // default; the server makes up their category and folder. Listed the server's way: by owner,
    // then logical id, so debrid comes before torrents.
    function world() {
        var all = fresh()
        all[1].candidates[0].healthState = "unhealthy"
        all.push(route({ logicalId: "acquisition.debrid.default", ownerId: addOn, ownerLabel: "Torrentio", role: "debrid_resolver",
                         bindingKind: "auto", profileId: null, status: "auto", selectedProviderId: null, selectedProviderKind: null,
                         selectedExtensionId: null, category: "elxpublishertorrentio-source-debrid",
                         downloadPath: "/downloads/elxpublishertorrentio-source-debrid", candidates: [],
                         checks: [{ code: "download_route_provider_missing", status: "fail", detail: "Active debrid service is not configured" },
                                  { code: "download_route_namespace", status: "pass", detail: "…" }],
                         blocker: "Active debrid service is not configured" }))
        all.push(route({ ownerId: addOn, ownerLabel: "Torrentio", profileId: null, status: "inherited", inherited: true,
                         category: "elxpublishertorrentio-source-torrent", downloadPath: "/downloads/elxpublishertorrentio-source-torrent",
                         checks: [pass(), { code: "download_route_namespace", status: "pass", detail: "…" },
                                  { code: "download_route_inherits_default", status: "warn", detail: "This extension route inherits the default acquisition provider until an override is selected." },
                                  { code: "download_route_collision_clear", status: "pass", detail: "…" }] }))
        return all
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.downloadBrokerRoutes = ({})
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The store, and unless `waiting`, its first answer in.
    function makeStore(routes, waiting) {
        var store = createTemporaryObject(storeComponent, host)
        verify(store !== null)
        compare(apiClient.calls.length, 0)                   // made, it asks for nothing
        store.inSight = true                                 // as the part says while it is seen
        compare(apiClient.calls.length, 0)
        store.load()
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        if (waiting !== true) {
            apiClient.serverSays(routes === undefined ? world() : routes)
        }
        return store
    }
    function rows(store) { return store.kinds.toList() }
    function rowOf(store, key) {
        var at = store.kinds.indexOfKey(key)
        verify(at >= 0, "no row " + key)
        return store.kinds.get(at)
    }
    function change() { return apiClient.last("updateDownloadBrokerRouteKeeping").args }
    // A row's press: the sender inside its own Ask.
    function press(send) {
        var ask = createTemporaryObject(askComponent, host)
        verify(ask.run(send))
        return ask
    }

    function test_it_asks_only_when_told_once_at_a_time_and_never_signed_out() {
        apiClient.authToken = ""
        var store = createTemporaryObject(storeComponent, host)
        store.load()
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        apiClient.authToken = "token"
        store.load()
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        compare(apiClient.outsideTickets, 0)                 // inside its own ticket
        verify(store.loading)
        compare(store.loadingWords, "Checking where each kind of download goes…")
        store.load()
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)   // one at a time
        apiClient.serverSays(fresh())
        verify(store.loaded)
        verify(!store.loading)
        compare(store.count, 4)
        store.load()
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)   // asked again, once answered
    }

    function test_a_failed_first_load_says_so_and_a_failed_refresh_changes_nothing() {
        var store = makeStore(undefined, true)
        apiClient.answer("The server did not answer")
        verify(store.failed)
        verify(!store.loaded)
        compare(store.failure, "The server did not answer")
        compare(store.failedWords, "Could not check where each kind of download goes.")
        compare(store.count, 0)                              // nothing made up in its place
        store.load()
        verify(store.loading)
        apiClient.serverSays(world())
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        store.load()
        verify(!store.loading)                               // a refresh is not "loading"
        apiClient.answer("Gone again")
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.count, 6)                              // still showing what it had
    }

    function test_the_kinds_of_a_new_server() {
        var store = makeStore(fresh())
        var all = rows(store)
        compare(all.map(function(r) { return r.title }), ["Torrents", "Usenet", "Debrid", "Streams"])
        var torrents = all[0]
        compare(torrents.key, "downloaders.torrent.default|default")
        verify(!torrents.addOn)
        compare(torrents.name, "Torrents")
        compare(torrents.app, "Elixir's downloader, through the VPN")
        compare(torrents.folder, "")
        verify(torrents.own)
        verify(!torrents.follows)
        compare(torrents.settingWords, "")
        // (a row read back from the model lists its fields in name order)
        compare(JSON.stringify(torrents.choices), JSON.stringify([{ label: "Elixir's downloader", phrase: "Elixir's downloader", value: "managed_protected" },
                                                                  { label: "My own download apps", phrase: "your own download apps", value: "external" }]))
        compare(torrents.choice, "managed_protected")
        verify(torrents.throughVpn)
        verify(!torrents.putBack)
        compare(torrents.problems.length, 0)
        compare(torrents.problem, "")
        verify(!torrents.blocked)
        compare(all[1].problem, "")                          // not checked yet is not a problem
        var debrid = all[2]
        compare(debrid.app, "None set up yet")               // a plain fact, not a fault
        compare(debrid.choices.length, 0)
        verify(!debrid.putBack)                              // no debrid service to put it back to
        verify(!debrid.onDebrid)
        compare(debrid.settingWords, "")                     // nothing is picked, so nothing is said of it
        compare(debrid.problem, "")                          // not red
        compare(debrid.problems.length, 0)
        verify(debrid.blocked)
        var streams = all[3]
        compare(streams.app, "Elixir's downloader (picked by Elixir)")   // nothing chosen: said in the app's words
        compare(streams.settingWords, "")
        compare(streams.choices.length, 0)
        verify(!streams.putBack)
        verify(!streams.throughVpn)
        compare(store.defaultApp, "managed_protected")
        compare(store.defaultWords, "")
        compare(JSON.stringify(store.defaultOptions), JSON.stringify(store.choiceOptions))
        verify(store.defaultThroughVpn)
        verify(!store.isEmpty)
    }

    function test_an_add_ons_kinds_follow_the_default_or_have_nothing_chosen() {
        var store = makeStore(world())
        var all = rows(store)
        compare(all.map(function(r) { return r.title }), ["Torrents", "Usenet", "Debrid", "Streams", "Torrentio: torrents", "Torrentio: debrid"])
        compare(all[1].problem, "The app did not answer when last checked.")
        compare(all[1].problems[0].tone, "warn")
        var torrents = rowOf(store, "downloaders.torrent.default|" + addOn)
        verify(torrents.addOn)
        compare(torrents.name, "Torrentio")
        compare(torrents.kind, "Torrents")
        verify(torrents.follows)
        verify(!torrents.own)
        compare(torrents.settingWords, "Follows the default")
        compare(torrents.problem, "")                        // following the default is not a problem
        compare(torrents.folder, "/downloads/elxpublishertorrentio-source-torrent")
        compare(torrents.app, "Elixir's downloader, through the VPN")
        var debrid = rowOf(store, "acquisition.debrid.default|" + addOn)
        compare(debrid.settingWords, "")
        verify(!debrid.putBack)
        compare(debrid.problem, "")
        compare(debrid.app, "None set up yet")
    }

    // "Use the debrid service again…" is offered only when pressing it would change what is used.
    function test_put_back_is_offered_only_when_it_would_change_something() {
        var rd = "c3333333-3333-4333-8333-333333333333"
        var ad = "d4444444-4444-4444-8444-444444444444"
        var gone = "e5555555-5555-4555-8555-555555555555"
        var all = world()
        var store = makeStore(all)
        verify(!rowOf(store, "acquisition.debrid.default|default").putBack)          // no debrid service
        verify(!rowOf(store, "acquisition.debrid.default|" + addOn).putBack)
        var say = function(fields) {
            all[2] = Object.assign({}, fresh()[2], { checks: [pass()], blocker: null }, fields)
            apiClient.downloadBrokerRoutes = { routes: all }
            apiClient.networkProtectionChanged()
            return rowOf(store, "acquisition.debrid.default|default").putBack
        }
        var one = [candidate(rd, "debrid", "elixir.modules.realdebrid", "realdebrid", "healthy")]
        // one service and nothing chosen: the server already uses it, as it does once one is added
        verify(!say({ candidates: one, selectedProviderId: rd, selectedProviderKind: "debrid" }))
        compare(rowOf(store, "acquisition.debrid.default|default").app, "Your debrid service: Real-Debrid (picked by Elixir)")
        verify(!say({ bindingKind: "debrid", status: "selected", candidates: one, selectedProviderId: rd, selectedProviderKind: "debrid" }))
        // the pinned service has gone, and one other is set up: the change would use that one
        verify(say({ bindingKind: "debrid", status: "selected", providerId: gone, candidates: one }))
        verify(say({ bindingKind: "debrid", status: "selected", providerId: gone, candidates: [{ providerId: rd, provider_kind: "debrid" }] }))   // the other spelling
        // two services and none chosen: the change could not pick one either
        verify(!say({ candidates: one.concat([candidate(ad, "debrid", "elixir.modules.alldebrid", "alldebrid", "healthy")]),
                      checks: [{ code: "download_route_debrid_default_ambiguous", status: "fail", detail: "x" }], blocker: "x" }))
        compare(rowOf(store, "acquisition.debrid.default|default").problem, "More than one debrid service is set up, and none is chosen.")
        verify(!rowOf(store, "downloaders.torrent.default|default").putBack)   // never on another kind
    }

    function test_a_kind_with_nothing_chosen_says_so_in_its_app() {
        var store = makeStore(fresh())
        var say = function(fields) {
            apiClient.downloadBrokerRoutes = { routes: [route(fields)] }
            apiClient.networkProtectionChanged()
            return rows(store)[0]
        }
        var picked = say({ bindingKind: "auto", status: "auto", profileId: null })
        compare(picked.app, "Elixir's downloader (picked by Elixir)")
        compare(picked.settingWords, "")
        var none = say({ bindingKind: "auto", status: "auto", profileId: null, selectedProviderId: null, selectedProviderKind: null })
        compare(none.app, "None available")                 // nothing to pick: no "picked by Elixir"
        compare(none.settingWords, "")
        compare(say({}).app, "Elixir's downloader, through the VPN")       // chosen: as it is
    }

    function test_each_choice_has_words_for_inside_a_sentence() {
        var store = makeStore(fresh())
        compare(store.choicePhrase("managed_protected"), "Elixir's downloader")
        compare(store.choicePhrase("external"), "your own download apps")
        compare(store.choicePhrase("managed_direct"), "Elixir's downloader without the VPN")
        compare(store.choicePhrase("debrid"), "the debrid service")
        compare(store.choicePhrase("auto"), "whatever Elixir picks")
        compare(store.choicePhrase("something_new"), "another app")
        compare(store.choiceOptions[1].phrase, "your own download apps")
        var all = fresh()
        all[0].bindingKind = "managed_direct"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        compare(rows(store)[0].choices[2].phrase, "Elixir's downloader without the VPN")
    }

    function test_every_problem_the_server_can_report_is_said_in_plain_words() {
        var fail = function(code, more) {
            return route(Object.assign({ checks: [{ code: code, status: "fail", detail: "server words" }], blocker: "server words" }, more || ({})))
        }
        var cases = [
            [fail("download_route_provider_missing", { selectedProviderId: null }), "No download app is installed for this kind."],
            [fail("download_route_provider_binding_unmatched", { bindingKind: "external", selectedProviderId: null }), "None of your own download apps is set up for this kind."],
            [fail("download_route_provider_binding_unmatched", { bindingKind: "managed_direct", selectedProviderId: null }), "Elixir's downloader for this kind is not installed."],
            [fail("download_route_provider_binding_unmatched", { bindingKind: "auto", selectedProviderId: null }), "No download app is installed for this kind."],
            [fail("download_route_provider_binding_unmatched", { role: "debrid_resolver", logicalId: "acquisition.debrid.default", bindingKind: "debrid", selectedProviderId: null,
                  candidates: [candidate(qb, "debrid", "elixir.modules.realdebrid", "realdebrid", "healthy")] }), "The debrid service chosen here is no longer set up."],
            // none set up at all: not a problem, said in the app's words
            [fail("download_route_provider_binding_unmatched", { role: "debrid_resolver", logicalId: "acquisition.debrid.default", bindingKind: "debrid", selectedProviderId: null }), ""],
            [fail("download_route_provider_missing", { role: "debrid_resolver", logicalId: "acquisition.debrid.default", selectedProviderId: null, candidates: [] }), ""],
            [fail("download_route_debrid_service_unavailable", { role: "debrid_resolver", logicalId: "acquisition.debrid.default" }), "The debrid service is not answering right now."],
            [fail("download_route_debrid_default_ambiguous", { role: "debrid_resolver", logicalId: "acquisition.debrid.default", selectedProviderId: null }), "More than one debrid service is set up, and none is chosen."],
            [fail("something_new"), "Something is wrong with this kind of download."],
            [route({ checks: [{ code: "something_new", status: "warn", detail: "x" }] }), "Something about this kind of download may need a look."],
            [route({ checks: [], blocker: "A sentence the app does not know." }), "Downloads of this kind cannot start right now."],
            [route({ candidates: [candidate(qb, "managed", "elixir.modules.qbittorrent", "qbittorrent", "degraded")] }), "The app was having trouble when last checked."]
        ]
        var store = makeStore(fresh())
        for (var i = 0; i < cases.length; ++i) {
            apiClient.downloadBrokerRoutes = { routes: [cases[i][0]] }
            apiClient.networkProtectionChanged()
            var row = rows(store)[0]
            compare(row.problem, cases[i][1], "case " + i)
            verify(row.problem.indexOf("server words") < 0)  // never the server's own sentence
            verify(row.problem.indexOf("_") < 0)             // never a code
        }
        // a blocked kind whose app is unhealthy says only the worse thing
        apiClient.downloadBrokerRoutes = { routes: [fail("download_route_debrid_service_unavailable", { role: "debrid_resolver", logicalId: "acquisition.debrid.default",
            selectedProviderKind: "debrid", candidates: [candidate(qb, "debrid", "elixir.modules.realdebrid", "realdebrid", "unhealthy")] })] }
        apiClient.networkProtectionChanged()
        compare(rows(store)[0].problems.length, 1)
        compare(rows(store)[0].app, "Your debrid service: Real-Debrid")
    }

    function test_two_add_ons_that_share_a_folder_or_a_name_are_named() {
        var mine = route({ ownerId: "elx:a/one", ownerLabel: "One", profileId: null, category: "shared", downloadPath: "/data/shared",
                           checks: [{ code: "download_route_category_collision", status: "fail", detail: "x" }, { code: "download_route_path_collision", status: "fail", detail: "y" }],
                           blocker: "x" })
        var theirs = route({ ownerId: "elx:b/two", ownerLabel: "Two", profileId: null, category: "SHARED", downloadPath: "/data/shared/",
                             checks: [{ code: "download_route_category_collision", status: "fail", detail: "x" }], blocker: "x" })
        var store = makeStore([mine, theirs])
        compare(rowOf(store, "downloaders.torrent.default|elx:a/one").problem,
                "Its downloads are filed under the same name as Two's, in the same app. Its downloads go to the same folder as Two's.")
        compare(rowOf(store, "downloaders.torrent.default|elx:b/two").problem, "Its downloads are filed under the same name as One's, in the same app.")
    }

    function test_the_app_in_use_in_words() {
        var store = makeStore(fresh())
        var say = function(fields) {
            apiClient.downloadBrokerRoutes = { routes: [route(fields)] }
            apiClient.networkProtectionChanged()
            return rows(store)[0]
        }
        compare(say({ bindingKind: "managed_direct" }).app, "Elixir's downloader, without the VPN")
        verify(!say({ bindingKind: "managed_direct" }).throughVpn)
        compare(say({ bindingKind: "auto" }).app, "Elixir's downloader")
        var ext = "a1111111-1111-4111-8111-111111111111"
        compare(say({ bindingKind: "external", selectedProviderId: ext, selectedProviderKind: "external",
                      candidates: [candidate(ext, "external", "ext.qb", "qbittorrent", "healthy")] }).app, "Your own download app: qBittorrent")
        compare(say({ bindingKind: "external", selectedProviderId: ext, selectedProviderKind: "external",
                      candidates: [candidate(ext, "external", "ext.x", "someclient", "healthy")] }).app, "Your own download app")
        compare(say({ bindingKind: "external", selectedProviderId: null, selectedProviderKind: null }).app, "None available")
    }

    function test_a_stored_choice_that_is_not_on_offer_is_shown_as_it_is() {
        var all = fresh()
        all[0].bindingKind = "managed_direct"
        all[1].bindingKind = "managed_direct"
        var store = makeStore(all)
        var torrents = rows(store)[0]
        compare(torrents.choice, "managed_direct")
        compare(torrents.choices.length, 3)
        compare(JSON.stringify(torrents.choices[2]), JSON.stringify({ label: "Elixir's downloader, without the VPN", phrase: "Elixir's downloader without the VPN", value: "managed_direct" }))
        compare(store.defaultApp, "managed_direct")
        compare(store.defaultOptions.length, 3)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 0)   // left alone until changed
        // torrents and Usenet that differ
        all = fresh()
        all[1].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        compare(store.defaultApp, "mixed")
        compare(store.defaultWords, "Torrents: Elixir's downloader · Usenet: My own download apps")
        compare(JSON.stringify(store.defaultOptions[2]), JSON.stringify({ value: "mixed", label: "Torrents and Usenet differ" }))
        verify(store.defaultThroughVpn)
        all[0].bindingKind = "auto"
        all[0].status = "auto"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        compare(store.defaultWords, "Torrents: Picked by Elixir · Usenet: My own download apps")
        verify(!store.defaultThroughVpn)
    }

    function test_rows_keep_their_place_when_the_list_comes_again() {
        var store = makeStore(world())
        var changes = 0
        var watch = function() { changes += 1 }
        store.kinds.modelReset.connect(watch)
        store.kinds.rowsRemoved.connect(watch)
        var all = world()
        all[0].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        compare(changes, 0)                                  // updated in place
        compare(rows(store)[0].choice, "external")
        compare(store.kinds.indexOfKey("downloaders.torrent.default|" + addOn), 4)
        store.kinds.modelReset.disconnect(watch)
        store.kinds.rowsRemoved.disconnect(watch)
    }

    function test_a_change_to_a_kind_of_the_whole_server_keeps_its_vpn() {
        var store = makeStore(world())
        var ask = press(function() { store.setApp("downloaders.torrent.default|default", "external") })
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)
        compare(apiClient.outsideTickets, 0)                 // inside the row's ticket
        compare(apiClient.ticketOf("updateDownloadBrokerRouteKeeping"), ask.ticket)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", "default", { profileId: "cloudflare-warp" }]))
        // the server's answer is the list again; the store shows it, not a wish
        compare(rows(store)[0].choice, "managed_protected")
        var all = world()
        all[0].bindingKind = "external"
        apiClient.serverSays(all)
        verify(ask.done)
        compare(rows(store)[0].choice, "external")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)   // the store asks nothing more: the client's own fetch follows the change
    }

    function test_a_kind_that_follows_the_default_keeps_nothing() {
        var store = makeStore(world())
        press(function() { store.setApp("downloaders.torrent.default|" + addOn, "external") })
        // not the default's folder or the made-up one, and the add-on is named
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", addOn, {}]))
        apiClient.answer()
        // nothing stored at all: nothing kept either
        press(function() { store.putBackDebrid("acquisition.debrid.default|" + addOn) })
        compare(JSON.stringify(change()), JSON.stringify(["acquisition.debrid.default", "debrid", addOn, {}]))
    }

    // An add-on's kind that follows a default with a folder of its own keeps that folder once it
    // has a choice of its own, as its question says.
    function test_a_kind_that_follows_a_default_with_its_own_folder_keeps_that_folder() {
        var all = world()
        all[0].category = "movies"
        all[0].downloadPath = "/srv/movies"
        all[5].category = "movies"                           // the server reports the default's own
        all[5].downloadPath = "/srv/movies"
        var store = makeStore(all)
        press(function() { store.setApp("downloaders.torrent.default|" + addOn, "external") })
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", addOn, { category: "movies", downloadPath: "/srv/movies" }]))
        apiClient.answer()
        // the default's category with the folder worked out from it: only the category
        all[5].downloadPath = "/downloads/movies"
        all[5].allowSharedPath = true
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        press(function() { store.setApp("downloaders.torrent.default|" + addOn, "external") })
        compare(JSON.stringify(change()[3]), JSON.stringify({ category: "movies", allowSharedPath: true }))
        apiClient.answer()
        // the default's folder with the made-up category: only the folder
        all[5].category = "elxpublishertorrentio-source-torrent"
        all[5].downloadPath = "/srv/movies"
        all[5].allowSharedPath = false
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        press(function() { store.setApp("downloaders.torrent.default|" + addOn, "external") })
        compare(JSON.stringify(change()[3]), JSON.stringify({ downloadPath: "/srv/movies" }))
        verify(JSON.stringify(change()).indexOf("profileId") < 0)   // never the default's VPN
    }

    function test_an_add_ons_own_choice_keeps_only_what_it_stored() {
        var ext = "a1111111-1111-4111-8111-111111111111"
        var managed = route({ ownerId: addOn, ownerLabel: "Torrentio", bindingKind: "managed_protected", providerId: qb, profileId: "home-vpn",
                              category: "elxpublishertorrentio-source-torrent", downloadPath: "/downloads/elxpublishertorrentio-source-torrent",
                              candidates: [candidate(qb, "managed", "elixir.modules.qbittorrent", "qbittorrent", "healthy"),
                                           candidate(ext, "external", "ext.qb", "qbittorrent", "healthy")] })
        var store = makeStore([managed])
        var key = "downloaders.torrent.default|" + addOn
        compare(rowOf(store, key).settingWords, "Its own choice")
        // the made-up category and the folder worked out from it are left to the server; the
        // pinned app is Elixir's, which "My own download apps" cannot use
        press(function() { store.setApp(key, "external") })
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", addOn, { profileId: "home-vpn" }]))
        apiClient.answer()
        // the pinned app is kept when the choice can use it
        press(function() { store.setApp(key, "managed_protected") })
        compare(JSON.stringify(change()[3]), JSON.stringify({ providerId: qb, profileId: "home-vpn" }))
        apiClient.answer()
        // a category and a folder of its own are kept, and so is a shared folder
        apiClient.downloadBrokerRoutes = { routes: [route(Object.assign({}, managed, { providerId: null, profileId: null, category: "films", downloadPath: "/data/films", allowSharedPath: true }))] }
        apiClient.networkProtectionChanged()
        press(function() { store.setApp(key, "external") })
        compare(JSON.stringify(change()[3]), JSON.stringify({ category: "films", downloadPath: "/data/films", allowSharedPath: true }))
        apiClient.answer()
        // a category of its own with the folder the server works out from it: only the category
        apiClient.downloadBrokerRoutes = { routes: [route(Object.assign({}, managed, { providerId: null, profileId: null, category: "films", downloadPath: "/downloads/films" }))] }
        apiClient.networkProtectionChanged()
        press(function() { store.setApp(key, "external") })
        compare(JSON.stringify(change()[3]), JSON.stringify({ category: "films" }))
        apiClient.answer()
        // a pinned app that is no longer on offer is not sent: the server would refuse it
        apiClient.downloadBrokerRoutes = { routes: [route(Object.assign({}, managed, { providerId: "b2222222-2222-4222-8222-222222222222", profileId: null }))] }
        apiClient.networkProtectionChanged()
        press(function() { store.setApp(key, "managed_protected") })
        compare(JSON.stringify(change()[3]), JSON.stringify({}))
        apiClient.answer()
        // a folder of its own on the default rows, which get no made-up category
        apiClient.downloadBrokerRoutes = { routes: [route({ profileId: null, category: "tv", downloadPath: "/downloads/tv" })] }
        apiClient.networkProtectionChanged()
        press(function() { store.setApp("downloaders.torrent.default|default", "external") })
        compare(JSON.stringify(change()[3]), JSON.stringify({ category: "tv" }))
        verify(JSON.stringify(change()).indexOf("status") < 0)   // never sent
    }

    function test_the_made_up_category_follows_the_servers_rule() {
        var store = makeStore(fresh())
        compare(store.madeUpCategory({ ownerId: "elx:publisher/torrentio-source", role: "debrid_resolver" }), "elxpublishertorrentio-source-debrid")
        compare(store.madeUpCategory({ ownerId: "My.Add_on  two", role: "http_stream" }), "my-add-on-two-http-stream")
        compare(store.madeUpCategory({ ownerId: "::", role: "usenet" }), "extension-usenet")
        compare(store.madeUpCategory({ ownerId: "default", role: "torrent" }), "")
    }

    function test_a_choice_a_kind_does_not_offer_sends_nothing() {
        var store = makeStore(world())
        store.setApp("downloaders.torrent.default|default", "debrid")
        store.setApp("acquisition.debrid.default|default", "external")
        store.setApp("acquisition.http_stream.default|default", "managed_protected")
        store.setApp("acquisition.http_stream.default|default", "auto")
        store.setApp("no.such|default", "external")
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 0)
        store.putBackDebrid("acquisition.debrid.default|default")
        compare(JSON.stringify(change()), JSON.stringify(["acquisition.debrid.default", "debrid", "default", {}]))
    }

    // ---- the default app for torrents and Usenet ----

    function test_the_default_change_sends_torrents_then_usenet() {
        var store = makeStore(world())
        verify(store.setDefaultApp("external"))
        var saving = store.defaultSaving
        verify(saving.busy)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)   // one at a time
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", "default", { profileId: "cloudflare-warp" }]))
        compare(apiClient.outsideTickets, 0)
        verify(!store.setDefaultApp("external"))             // busy: a second press sends nothing
        var all = world()
        all[0].bindingKind = "external"
        all[0].profileId = "cloudflare-warp"
        apiClient.serverSays(all)
        verify(saving.busy)                                  // on to Usenet
        verify(!saving.done)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 2)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.usenet.default", "external", "default", { profileId: "cloudflare-warp" }]))
        all[1].bindingKind = "external"
        apiClient.serverSays(all)
        verify(!saving.busy)
        verify(saving.done)
        compare(saving.error, "")
        compare(store.defaultUnchanged.length, 0)
        compare(store.defaultApp, "external")
        verify(!store.defaultThroughVpn)
    }

    function test_the_default_change_says_which_kind_did_not_change() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        // torrents refused, Usenet changed
        store.setDefaultApp("external")
        apiClient.answer("The server is busy")
        compare(change()[0], "downloaders.usenet.default")   // Usenet is still sent
        var all = world()
        all[1].bindingKind = "external"
        apiClient.serverSays(all)
        verify(!saving.busy)
        verify(!saving.done)
        compare(saving.error, "Usenet changed, but torrents did not. The server said: \u201CThe server is busy\u201D.")
        compare(JSON.stringify(store.defaultUnchanged), JSON.stringify(["Torrents"]))
        // "Try again" sends nothing by itself: the change asked first, so the row asks again
        var wanted = []
        var note = function(binding) { wanted.push(binding) }
        store.retryWanted.connect(note)
        verify(saving.offersRetry)
        verify(saving.retry())
        store.retryWanted.disconnect(note)
        compare(JSON.stringify(wanted), JSON.stringify(["external"]))
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 2)
        // once the person says yes again, only torrents is sent
        verify(store.retryDefault())
        verify(!store.retryDefault())                        // busy: a second press sends nothing
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 3)
        compare(JSON.stringify(change()), JSON.stringify(["downloaders.torrent.default", "external", "default", { profileId: "cloudflare-warp" }]))
        all[0].bindingKind = "external"
        apiClient.serverSays(all)
        verify(!saving.busy)
        verify(saving.done)
        compare(saving.error, "")
        compare(store.defaultUnchanged.length, 0)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 3)
    }

    // The client could not read the server's answer to a step: the change may have been made, so
    // the row must not say that it was not.
    function test_the_default_change_does_not_call_an_unread_answer_unchanged() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        apiClient.answer("Download broker route response was not an object.")
        var all = world()
        all[1].bindingKind = "external"
        apiClient.serverSays(all)                            // Usenet changed
        verify(!saving.busy)
        compare(saving.error, "Usenet changed. It is not known whether torrents changed: the server's answer could not be read.")
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)     // the list is asked for again, to say how it stands
        compare(apiClient.outsideTickets, 0)
        verify(saving.offersRetry)
        // the list shows torrents changed after all: nothing is left to say or to send
        all[0].bindingKind = "external"
        apiClient.serverSays(all)
        compare(saving.error, "")
        compare(store.defaultUnchanged.length, 0)
        compare(store.defaultPlan.length, 0)
        verify(!saving.retry())
        verify(!store.retryDefault())
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 2)
    }

    // The same, when the list shows that torrents did not change: the words stay, and "Try
    // again" sends torrents only.
    function test_an_unread_step_the_list_shows_unchanged_is_sent_again_alone() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        apiClient.answer("Download broker route response was not an object.")
        var all = world()
        all[1].bindingKind = "external"
        apiClient.serverSays(all)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        apiClient.serverSays(all)                            // torrents as it was
        compare(saving.error, "Usenet changed. It is not known whether torrents changed: the server's answer could not be read.")
        compare(JSON.stringify(store.defaultPlan), JSON.stringify(["downloaders.torrent.default"]))
        verify(store.retryDefault())
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 3)
        compare(change()[0], "downloaders.torrent.default")
    }

    // Both refused, then a list shows Usenet set after all: the words say only what is still
    // not changed, and "Try again" sends only torrents.
    function test_a_list_settles_a_kind_that_was_said_not_to_change() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        apiClient.answer("Torrents went wrong")
        apiClient.answer("Usenet went wrong")
        compare(saving.error, "Neither torrents nor Usenet changed. The server said: \u201CTorrents went wrong\u201D.")
        var all = world()
        all[1].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        compare(saving.error, "Usenet changed, but torrents did not. The server said: \u201CTorrents went wrong\u201D.")
        compare(JSON.stringify(store.defaultUnchanged), JSON.stringify(["Torrents"]))
        compare(JSON.stringify(store.defaultPlan), JSON.stringify(["downloaders.torrent.default"]))
        verify(store.retryDefault())
        compare(change()[0], "downloaders.torrent.default")
        apiClient.answer()
        verify(saving.done)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 3)
    }

    function test_the_default_change_when_usenet_or_both_fail() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        var all = world()
        all[0].bindingKind = "external"
        apiClient.serverSays(all)
        apiClient.answer("No")
        compare(saving.error, "Torrents changed, but Usenet did not. The server said: \u201CNo\u201D.")
        compare(JSON.stringify(store.defaultUnchanged), JSON.stringify(["Usenet"]))
        // both refused
        apiClient.forget()
        apiClient.downloadBrokerRoutes = { routes: world() }
        apiClient.networkProtectionChanged()
        store.setDefaultApp("external")
        compare(saving.error, "")                            // a new change forgets the last words
        apiClient.answer("Torrents went wrong")
        apiClient.answer("Usenet went wrong")
        compare(saving.error, "Neither torrents nor Usenet changed. The server said: \u201CTorrents went wrong\u201D.")
        compare(JSON.stringify(store.defaultUnchanged), JSON.stringify(["Torrents", "Usenet"]))
        verify(store.retryDefault())                         // once asked again, both are sent again, in order
        compare(change()[0], "downloaders.torrent.default")
        apiClient.answer()
        compare(change()[0], "downloaders.usenet.default")
        apiClient.answer("Still no")
        compare(saving.error, "Torrents changed, but Usenet did not. The server said: \u201CStill no\u201D.")
    }

    function test_the_default_change_leaves_a_kind_already_set() {
        var all = world()
        all[0].bindingKind = "external"
        var store = makeStore(all)
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)
        compare(change()[0], "downloaders.usenet.default")
        apiClient.answer("Nope")
        compare(saving.error, "Usenet did not change. The server said: \u201CNope\u201D.")
        all[1].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        verify(!store.setDefaultApp("external"))             // both already set: nothing to send
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)
        verify(!store.setDefaultApp("debrid"))               // not a choice for these two
        verify(!store.setDefaultApp("mixed"))
    }

    function test_the_default_change_stops_quietly_on_a_sign_out_and_never_starts_signed_out() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        apiClient.cancel()
        verify(!saving.busy)
        compare(saving.error, "")
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)   // Usenet is not sent
        apiClient.authToken = ""
        verify(!store.setDefaultApp("external"))
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)
    }

    // ---- a change that worked, and the list after it that did not come ----

    function test_a_change_whose_list_did_not_come_after_it_still_counts_as_made() {
        var store = makeStore(world())
        var lineAsk = createTemporaryObject(askComponent, host, { explain: function(result) { return store.plainRefusal(result, "Could not change the app.") } })
        verify(lineAsk.run(function() { store.setApp("downloaders.torrent.default|default", "external") }))
        apiClient.answer("Connection refused", lineAsk.ticket, "/api/v1/download-broker/routes", true)
        verify(lineAsk.done)
        verify(lineAsk.stale)
        compare(lineAsk.error, "")
    }

    function test_the_default_change_counts_a_step_whose_list_did_not_come_as_made() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        apiClient.answer("Connection refused", saving.ticket, "/api/v1/download-broker/routes", true)
        verify(saving.busy)                                  // torrents changed: on to Usenet
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 2)
        compare(change()[0], "downloaders.usenet.default")
        var all = world()
        all[0].bindingKind = "external"
        all[1].bindingKind = "external"
        apiClient.serverSays(all)
        verify(!saving.busy)
        verify(saving.done)
        compare(saving.error, "")
        verify(saving.stale)                                 // the first step's list never came
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)   // so the list is asked for again
        compare(apiClient.outsideTickets, 0)
        apiClient.serverSays(all)
        verify(!saving.stale)                                // caught up: no longer "may be out of date"
        compare(store.defaultApp, "external")
        compare(store.defaultUnchanged.length, 0)
        verify(!saving.retry())                              // nothing left to send again
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 2)
        // and the same when it is the last step whose list does not come
        apiClient.downloadBrokerRoutes = { routes: world() }
        apiClient.networkProtectionChanged()
        store.setDefaultApp("external")
        apiClient.serverSays(world())
        apiClient.answer("Connection refused", saving.ticket, "/api/v1/download-broker/routes", true)
        verify(saving.done)
        verify(saving.stale)
        compare(saving.error, "")
    }

    // ---- what went wrong, in plain words ----

    function test_the_servers_refusals_of_a_change_are_put_in_plain_words() {
        var store = makeStore(fresh())
        var result = function(message) { return { ok: false, failures: [{ message: message, followUp: false }] } }
        var cases = [
            ["provider 'f40d6b91' does not match binding kind 'external'", "That app cannot be used for this kind of download any more."],
            ["provider 'f40d6b91' is not a broker candidate for role torrent", "That app cannot be used for this kind of download any more."],
            ["binding kind 'debrid' is not allowed for route downloaders.torrent.default", "That app cannot be used for this kind of download any more."],
            ["stored acquisition route was not readable", "The server could not store the change."],
            ["download path must be an absolute non-root path without '..'", "The server does not accept the folder these downloads go to."],
            ["route category must not contain '/' or '..'", "The server does not accept the name these downloads are filed under."],
            ["unknown downloader logical id 'x'", "This kind of download is no longer on the server."]
        ]
        for (var i = 0; i < cases.length; ++i) {
            compare(store.plainRefusal(result(cases[i][0]), "Could not change the app."), "Could not change the app. " + cases[i][1], "case " + i)
            verify(!/binding|provider|route|logical|candidate/i.test(cases[i][1]))
        }
        // the rest is left to Ask, which says those itself
        compare(store.plainRefusal(result("Connection refused"), "x"), "")
        compare(store.plainRefusal(result("invalid or expired token"), "x"), "")
        compare(store.plainRefusal(result("The server is busy"), "x"), "")
        compare(store.plainRefusal({ ok: false, failures: [] }, "x"), "")
        // the client's own words for an answer it could not read: the change may have been
        // stored, so nothing says that it was not, and the client's words are not shown
        var unread = store.plainRefusal(result("Download broker route response was not an object."), "Could not change the app.")
        compare(unread, "The server's answer could not be read, so it is not known whether the app changed.")
        compare(store.refusalWords("Download broker route response was not an object."), "")
    }

    function test_the_default_change_says_a_refusal_in_plain_words() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        apiClient.answer("provider 'f40d6b91' does not match binding kind 'external'")
        compare(saving.error, "")                            // on to Usenet
        apiClient.answer("Connection refused")
        compare(saving.error, "Neither torrents nor Usenet changed. That app cannot be used for this kind of download any more.")
        verify(!/binding|provider|route/i.test(saving.error))
        // a refusal of the whole default, by its own Ask, is in plain words too
        compare(saving.words({ ok: false, failures: [{ message: "stored acquisition route was not readable" }] }),
                "Could not change the default app. The server could not store the change.")
    }

    function test_the_default_change_that_gets_no_answer_stops_and_sends_nothing_more() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        saving.limit = 40
        store.setDefaultApp("external")
        tryVerify(function() { return !saving.busy })
        compare(saving.error, saving.gaveUpWords)            // not "did not change": that is not known
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)   // Usenet is not sent meanwhile
        wait(60)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)
        // "Try again" asks again for both
        verify(saving.offersRetry)
        verify(store.retryDefault())
        compare(change()[0], "downloaders.torrent.default")
    }

    // Torrents refused, then no answer for Usenet: "Try again" sends both, not only Usenet.
    function test_try_again_after_no_answer_keeps_a_kind_that_failed_before() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.setDefaultApp("external")
        saving.limit = 40
        apiClient.answer("The server is busy")               // torrents refused
        compare(change()[0], "downloaders.usenet.default")
        tryVerify(function() { return !saving.busy })        // Usenet: no answer
        compare(saving.error, "Torrents did not change. The server said: \u201CThe server is busy\u201D."
                + " No answer came about Usenet. Check whether it changed before you try again.")
        compare(JSON.stringify(store.defaultPlan), JSON.stringify(["downloaders.torrent.default", "downloaders.usenet.default"]))
        verify(store.retryDefault())
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 3)
        compare(change()[0], "downloaders.torrent.default")
        var all = world()
        all[0].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.answer(null, saving.ticket)               // (the Usenet ticket given up on still waits)
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 4)
        compare(change()[0], "downloaders.usenet.default")
        all[1].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.answer(null, saving.ticket)
        verify(saving.done)
        compare(saving.error, "")
    }

    // A list already on its way when the change was made was asked for before it: it does not
    // count as caught up, and the list is asked for once more after it.
    function test_a_list_asked_for_before_the_change_does_not_count_as_caught_up() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        store.load()                                         // a look already out
        var before = store.loadTicket
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        store.setDefaultApp("external")
        apiClient.answer("Connection refused", saving.ticket, "/api/v1/download-broker/routes", true)
        var all = world()
        all[0].bindingKind = "external"
        all[1].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        apiClient.answer(null, saving.ticket)
        verify(saving.done)
        verify(saving.stale)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)   // one at a time
        apiClient.answer(null, before)                       // the look sent before the change
        verify(saving.stale)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 3)   // so it asks once more
        apiClient.answer(null, store.loadTicket)
        verify(!saving.stale)
        compare(store.loadTicket, 0)
    }

    // ---- a request for the list that never answers ----

    function test_a_first_load_that_never_answers_says_the_server_did_not_answer() {
        var store = makeStore(undefined, true)
        var first = store.loadTicket
        store.loadLimit = 50
        verify(store.loading)
        tryVerify(function() { return store.failed })
        verify(!store.loading)
        verify(!store.loaded)
        compare(store.loadTicket, 0)
        compare(store.failure, "The request timed out.")    // said as "The server did not answer."
        store.load()                                         // "Try again" can be sent
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        var second = store.loadTicket
        // the first answer still comes: its list is taken, but it settles nothing of the second
        apiClient.downloadBrokerRoutes = { routes: world() }
        apiClient.networkProtectionChanged()
        apiClient.answer(null, first)
        compare(store.loadTicket, second)
        verify(store.loading)
        apiClient.answer(null, second)
        verify(store.loaded)
        verify(!store.failed)
        compare(store.count, 6)
    }

    function test_a_later_look_that_never_answers_changes_nothing_shown() {
        var store = makeStore(world())
        store.loadLimit = 50
        store.load()
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        tryVerify(function() { return store.loadTicket === 0 })
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.count, 6)
        store.load()                                         // the next look is not held up
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 3)
    }

    // A catch-up asked for behind a look that never answers is still sent.
    function test_a_catch_up_behind_a_look_that_never_answers_is_still_sent() {
        var store = makeStore(world())
        store.loadLimit = 50
        store.load()
        var behind = store.catchUp()
        compare(behind, 3)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        tryVerify(function() { return apiClient.sent("fetchDownloadBrokerRoutes") === 3 })
        var seen = []
        var note = function(serial) { seen.push(serial) }
        store.caughtUp.connect(note)
        apiClient.answer(null, store.loadTicket)
        store.caughtUp.disconnect(note)
        compare(JSON.stringify(seen), JSON.stringify([3]))
    }

    // A default step with no answer: the list is asked for, and a kind it shows changed is not
    // sent again. Once the list has shown what happened, the words say what is left: Usenet was
    // never sent, so it did not change.
    function test_after_no_answer_the_list_settles_what_it_shows_changed() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        saving.limit = 40
        store.setDefaultApp("external")
        tryVerify(function() { return !saving.busy })
        compare(saving.error, saving.gaveUpWords)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)   // asked for, to see how it stands
        apiClient.serverSays(world())                        // torrents as it was: nothing is known yet
        compare(saving.error, saving.gaveUpWords)
        compare(JSON.stringify(store.defaultPlan), JSON.stringify(["downloaders.torrent.default", "downloaders.usenet.default"]))
        var all = world()
        all[0].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }     // torrents changed after all
        apiClient.networkProtectionChanged()
        compare(saving.error, "Torrents changed, but Usenet did not.")
        compare(JSON.stringify(store.defaultUnchanged), JSON.stringify(["Usenet"]))
        compare(JSON.stringify(store.defaultPlan), JSON.stringify(["downloaders.usenet.default"]))
        verify(store.retryDefault())
        compare(change()[0], "downloaders.usenet.default")
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 2)
    }

    // Torrents refused, then no answer for Usenet: the refusal is said with the give-up, and
    // once the list shows Usenet changed, the words, what is left and "Try again" all agree.
    function test_after_no_answer_a_refusal_before_it_is_still_said() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        saving.limit = 40
        store.setDefaultApp("external")
        apiClient.answer("The server is busy")               // torrents refused
        tryVerify(function() { return !saving.busy })        // Usenet: no answer
        compare(saving.error, "Torrents did not change. The server said: \u201CThe server is busy\u201D."
                + " No answer came about Usenet. Check whether it changed before you try again.")
        var all = world()
        all[1].bindingKind = "external"
        apiClient.downloadBrokerRoutes = { routes: all }
        apiClient.networkProtectionChanged()
        compare(saving.error, "Usenet changed, but torrents did not. The server said: \u201CThe server is busy\u201D.")
        compare(JSON.stringify(store.defaultUnchanged), JSON.stringify(["Torrents"]))
        compare(JSON.stringify(store.defaultPlan), JSON.stringify(["downloaders.torrent.default"]))
        verify(store.retryDefault())
        compare(change()[0], "downloaders.torrent.default")
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 3)
    }

    // The list comes, as the answer to the look now out (a change given up on still waits).
    function listSays(store, routes) {
        apiClient.downloadBrokerRoutes = { routes: routes }
        apiClient.networkProtectionChanged()
        verify(store.loadTicket !== 0)
        apiClient.answer(null, store.loadTicket)
    }

    // A change given up on after the person has left the group: the list it wants is not asked
    // for until they come back, and the one sent then counts as caught up.
    function test_a_catch_up_waits_while_the_part_is_out_of_sight() {
        var store = makeStore(world())
        var saving = store.defaultSaving
        saving.limit = 40
        store.setDefaultApp("external")
        store.inSight = false                                // the person went to another group
        tryVerify(function() { return !saving.busy })
        compare(saving.error, saving.gaveUpWords)
        wait(60)
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)   // nothing asked while out of sight
        verify(store.catchUpWanted)
        compare(store.catchUp(), 2)                          // a line's catch-up waits the same way
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 1)
        // back in sight: it is sent once, and counts as caught up
        var seen = []
        var note = function(serial) { seen.push(serial) }
        store.caughtUp.connect(note)
        store.inSight = true
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        store.inSight = false
        store.inSight = true
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 2)
        listSays(store, world())
        compare(JSON.stringify(seen), JSON.stringify([2]))
        // a look that ends while out of sight does not send the catch-up behind it
        store.load()
        compare(store.catchUp(), 4)
        store.inSight = false
        listSays(store, world())
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 3)
        store.inSight = true
        compare(apiClient.sent("fetchDownloadBrokerRoutes"), 4)
        listSays(store, world())
        store.caughtUp.disconnect(note)
        compare(JSON.stringify(seen), JSON.stringify([2, 3, 4]))
        compare(apiClient.sent("updateDownloadBrokerRouteKeeping"), 1)
    }
}
