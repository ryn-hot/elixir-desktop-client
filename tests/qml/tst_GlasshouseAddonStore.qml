import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The store behind one add-on's page, alone, on the stand-in client: which of the shared page
// slot it takes, how it reads and when it reads again, one save or button at a time, a switch
// that moves only once the server has taken it, every road a button of the server's page can
// take, the wait for an account connected in the browser, keys asked for before an action and
// before an extra is turned on, turning off and on, "Turn on" when every copy is off, removing,
// a set's parts and extras, and what a sign-out and a change of profile leave on the page. The
// client is unkind on purpose: one slot and one counter for every page, ends a turn after their
// answer, a request's address with the id percent-encoded, and the add-on slots emptied before a
// sign-in goes.
TestCase {
    id: testCase
    name: "GlasshouseAddonStore"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client, the page's two stores, the page's place on a stack, and the Asks of the
    // controls a person would press.
    Component {
        id: rigMaker
        Item {
            property alias client: apiClient
            property alias store: addon
            property alias keys: keyStore
            property alias stack: fakeStack
            property alias pageItem: pageItem
            property alias askA: askA
            property alias askB: askB
            property alias askKey: askKey
            property alias askHead: askHead
            property var opened: []
            Support.AddonsClient {
                id: apiClient
                // Not in the stand-in: whether the sign-in is about to run out, and its renewal.
                property bool nearEnd: false
                property var renewals: []
                function accessTokenExpired(skew) { return nearEnd }
                function expireAuth(message) { renewals = renewals.concat([String(message)]) }
            }
            QtObject {
                id: fakeStack
                property var currentItem: null
                property var pushed: []
                property int pops: 0
                function push(url, properties) {
                    pushed = pushed.concat([{ url: String(url), properties: properties }])
                    return null
                }
                function pop() { pops += 1 }
            }
            Item { id: pageItem }
            Addons.AddonStore {
                id: addon
                stackView: fakeStack
                page: pageItem
                keysStore: keyStore
                loadLimit: 500
                openExternally: function(address) { parent.opened = parent.opened.concat([String(address)]) }
            }
            Addons.KeysStore { id: keyStore; namesFrom: addon; scopes: addon.keyScopes; onlyKeys: addon.keyOnly }
            Glasshouse.Ask { id: askA; failWords: "Could not save." }
            Glasshouse.Ask { id: askB; failWords: "Could not save." }
            Glasshouse.Ask { id: askKey; canRetry: false }
            Glasshouse.Ask { id: askHead }
        }
    }

    property var rig: null
    property var client: null
    property var store: null
    property var keys: null
    property var askA: null
    property var askB: null
    property var askKey: null
    property var askHead: null

    SignalSpy { id: keysStoredSpy; signalName: "keysStored" }
    SignalSpy { id: confirmSpy; signalName: "confirmWanted" }
    SignalSpy { id: extraSpy; signalName: "extraFinished" }
    SignalSpy { id: signedOutSpy; signalName: "signedOut" }

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        store = rig.store
        keys = rig.keys
        askA = rig.askA
        askB = rig.askB
        askKey = rig.askKey
        askHead = rig.askHead
        keysStoredSpy.clear(); keysStoredSpy.target = store
        confirmSpy.clear(); confirmSpy.target = store
        extraSpy.clear(); extraSpy.target = store
        signedOutSpy.clear(); signedOutSpy.target = store
    }

    // ---- the server's shapes ----

    readonly property string qbCopy: "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b"
    readonly property string prowlarrCopy: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb"

    function merged(base, change) {
        var out = JSON.parse(JSON.stringify(base))
        for (var key in change) {
            out[key] = change[key]
        }
        return out
    }
    // The torrent downloader's page, as the sample server's fixture has it (trimmed).
    function qbSurface(change) {
        var c = change || ({})
        var profile = c.profile || "balanced"
        var summary = c.summary || "Ready"
        return {
            extensionId: c.id || client.ids.qbittorrent, name: "Torrent downloader", version: "1.0.0", kind: "module",
            trustLevel: "community", enabled: true, instanceId: qbCopy, instanceName: "default",
            status: { health: "healthy", summary: summary, details: ["1 instance configured and working normally."],
                      telemetry: { metrics: [{ id: "downloadRate", label: "Download rate", value: "15.1 MiB/s" },
                                             { id: "activeItems", label: "Active items", value: "4" }] } },
            sections: [
                { id: "defaults", title: "Downloader defaults", description: "This shared profile seeds downloaders.",
                  policy: { mode: "seeded", label: "Seeded", description: "Applied on bootstrap." },
                  fields: [{ id: "downloaderProfile", label: "Performance profile", description: "Balanced is safer.",
                             fieldType: "select", value: profile, required: true, readonly: false, secret: false,
                             options: [{ value: "balanced", label: "Balanced" }, { value: "aggressive", label: "Aggressive" }] }],
                  entities: [], actions: [] },
                { id: "queue", title: "Queue", description: "Live torrent activity.", fields: [],
                  entities: [{ id: "e1", title: "Ember.Street.S01E05", subtitle: c.subtitle || "Downloading · 18%",
                               details: ["Size: 2.1 GiB"],
                               actions: [{ id: "pause_item", label: "Pause", kind: "secondary", params: { itemId: "e1" } },
                                         { id: "remove_item", label: "Remove", kind: "danger", params: { itemId: "e1" },
                                           confirmText: "Remove Ember.Street.S01E05 from qBittorrent?" }] }],
                  actions: [{ id: "pause_all", label: "Pause all", kind: "secondary" }] },
                { id: "manualSetup", title: "Open web UI", description: "Open the app's own page.", fields: [], entities: [],
                  actions: [{ id: "open_service_ui", label: "Open qBittorrent UI", kind: "secondary",
                              openUrl: "/api/v1/extensions/instances/" + qbCopy + "/ui/start" }] },
                { id: "service", title: "Service", description: "Inner workings.",
                  fields: [{ id: "host", label: "Host", description: "", fieldType: "text", value: "qbittorrent", required: false,
                             readonly: true, secret: false, options: [] }], entities: [], actions: [] },
                { id: "overview", title: "Overview", description: "High-level status.", fields: [], entities: [], actions: [] }
            ],
            actions: [{ id: "test_connection", label: "Test connection", kind: "secondary" },
                      { id: "create_default_instance", label: "Create default instance", kind: "primary" }]
        }
    }
    function fieldOf(surface, id) {
        var sections = surface ? surface.sections : []
        for (var s = 0; s < sections.length; ++s) {
            for (var f = 0; f < sections[s].fields.length; ++f) {
                if (sections[s].fields[f].id === id) {
                    return JSON.parse(JSON.stringify(sections[s].fields[f]))
                }
            }
        }
        return null
    }
    function localChannels(showEnded) {
        var surface = client.sampleSurface(client.ids.localChannels)
        if (showEnded !== undefined) {
            surface.sections[1].fields[1].value = showEnded
        }
        return surface
    }
    function statusWith(changes) {
        var answer = client.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            var change = changes[answer.items[i].extensionId]
            if (change !== undefined) {
                for (var key in change) {
                    answer.items[i][key] = change[key]
                }
            }
        }
        return answer
    }
    // The sample catalogue, with the set's own set-up naming what it runs, and the extra.
    function arrCatalog(extraOn, extraInstalled) {
        var catalog = client.sampleCatalog()
        for (var i = 0; i < catalog.installed.length; ++i) {
            if (catalog.installed[i].extension_id === client.ids.setupPart) {
                catalog.installed[i].manifest_json.execution = { instances: [
                    { id: "sonarr", extension_id: client.ids.sonarr, name: "default", config: null },
                    { id: "radarr", extension_id: client.ids.radarr, name: "default", config: null },
                    { id: "prowlarr", extension_id: client.ids.prowlarr, name: "default", config: null },
                    { id: "qbittorrent", extension_id: client.ids.qbittorrent, name: "default", config: null },
                    { id: "nzbget", extension_id: client.ids.nzbget, name: "default", config: null }] }
            }
        }
        if (extraInstalled !== false) {
            catalog.installed.push({ extension_id: client.ids.nzbgeek, name: "NZBGeek", version: "1.2.0", kind: "connector",
                                     publisher_name: "Elixir Community", trust_level: "community",
                                     enabled: extraOn === true, installed_at: "2026-10-30T10:00:00Z",
                                     manifest_json: { description: "NZBGeek for Prowlarr", provides: [] } })
        }
        return catalog
    }

    // ---- driving the client ----

    function turns() {
        for (var i = 0; i < 12; ++i) {
            if (client.turn() === 0) {
                break
            }
        }
    }
    function sentKinds() {
        return client.requests.map(function(one) { return one.kind })
    }
    function count(kind) {
        return client.requests.filter(function(one) { return one.kind === kind }).length
    }
    function outOf(kind) {
        return client.newestOut(function(one) { return one.kind === kind })
    }
    // Opens the page for an add-on and answers its first load: its page, the keys, the status
    // and, when asked, the catalogue.
    function open(id, options) {
        var o = options || ({})
        store.extensionId = id
        if (o.instanceId !== undefined) {
            store.instanceId = o.instanceId
        }
        store.active = true
        verify(outOf("controlSurface") !== null, "the page's first read asks for its page")
        client.surfaceArrives(o.surface || client.sampleSurface(id), id)
        client.secretsArrive(o.secrets || client.sampleSecrets())
        client.statusArrives(o.status || client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(o.catalog || client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        client.forget()
    }
    // Answers what the client sent by itself after a press, with plain answers.
    function answerFollowUps(status) {
        for (var n = 0; n < 20; ++n) {
            var r = client.newestOut(function(one) { return one.followUp === true })
            if (r === null) {
                break
            }
            if (r.kind === "status") client.statusArrives(status || client.sampleStatus(), r.id)
            else if (r.kind === "catalog") client.catalogArrives(arrCatalog(true), r.id)
            else if (r.kind === "instances") client.instancesArrive(client.sampleInstances(), r.id)
            else if (r.kind === "runs") client.runsArrive([], r.id)
            else if (r.kind === "desired") client.desiredArrive([], r.id)
            else if (r.kind === "secrets") client.secretsArrive(client.sampleSecrets(), r.id)
            else if (r.kind === "controlSurface") client.surfaceArrives(client.sampleSurface(r.extensionId), r.id)
            else break
        }
        turns()
    }

    // ---- the one slot ----

    function test_takes_only_its_own_slot() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        compare(store.surface.extensionId, client.ids.qbittorrent)
        compare(store.name, "Torrent downloader")
        // Another page reads another add-on's page through the same slot.
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid), client.ids.debrid)
        turns()
        compare(client.extensionControlSurface.extensionId, client.ids.debrid)
        compare(store.surface.extensionId, client.ids.qbittorrent)
        compare(store.name, "Torrent downloader")
        compare(fieldOf(store.surface, "downloaderProfile").value, "balanced")
        compare(store.leftSections.count, 2)
    }

    function test_late_answer_for_another_addon_is_ignored() {
        // Another page asked for Debrid's page before this one opened; it answers last.
        client.fetchExtensionControlSurface(client.ids.debrid)
        var older = client.lastRequest("controlSurface").id
        store.extensionId = client.ids.qbittorrent
        store.active = true
        client.surfaceArrives(qbSurface(), client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        client.catalogArrives(client.sampleCatalog())
        turns()
        client.surfaceArrives(client.sampleSurface(client.ids.debrid), older)
        turns()
        compare(store.surface.extensionId, client.ids.qbittorrent)
        // A status answer that changes only another add-on changes nothing here.
        client.fetchExtensionStatusSummary()
        client.statusArrives(statusWith({ "elixir.modules.debrid": { label: "Ready", severity: "ready", statusCode: "ready" } }))
        turns()
        compare(store.item.extensionId, client.ids.qbittorrent)
        compare(store.status.words, "Ready")
    }

    function test_stale_write_answer_is_read_again() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        var field = fieldOf(store.surface, "downloaderProfile")
        verify(store.saveField(askA, field, "aggressive"))
        compare(client.lastRequest("saveSettings").body.values.downloaderProfile, "aggressive")
        // Another page reads Debrid after the save went: the save's answer is thrown away.
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid), client.ids.debrid)
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        compare(fieldOf(store.surface, "downloaderProfile").value, "balanced")
        verify(store.settling)
        verify(outOf("controlSurface") !== null, "the store reads its page once more")
        compare(outOf("controlSurface").extensionId, client.ids.qbittorrent)
        client.surfaceArrives(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        verify(!store.settling)
        compare(fieldOf(store.surface, "downloaderProfile").value, "aggressive")

        // The other order: the other page's read is still out when the save's answer is thrown
        // away, so the slot still holds this page's older answer.
        client.forget()
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "balanced"))
        client.fetchExtensionControlSurface(client.ids.debrid)
        var other = client.lastRequest("controlSurface").id
        client.settingsSaved(qbSurface({ profile: "balanced" }), client.ids.qbittorrent)
        turns()
        compare(client.extensionControlSurface.extensionId, client.ids.qbittorrent)
        verify(store.settling)
        compare(count("controlSurface"), 2)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid), other)
        client.surfaceArrives(qbSurface({ profile: "balanced" }), client.ids.qbittorrent)
        turns()
        verify(!store.settling)
        compare(fieldOf(store.surface, "downloaderProfile").value, "balanced")
    }

    // ---- failures, by their ticket ----

    function test_failure_matched_by_ticket_not_by_endpoint() {
        var id = client.ids.localChannels
        open(id, { surface: localChannels(false) })
        verify(store.saveField(askA, fieldOf(store.surface, "guideDays"), 7))
        var put = client.lastRequest("saveSettings")
        compare(put.path, "/api/v1/extensions/elx%3Astandinpublisheraaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa%2Fm3u-xmltv-live/control-surface")
        compare(put.body.values.guideDays, 7)
        // Another page's read of the same add-on fails at an address that holds the id: it is
        // not this row's failure.
        client.fetchExtensionControlSurface(id)
        client.surfaceFails("database is locked", client.lastRequest("controlSurface").id)
        turns()
        compare(askA.error, "")
        verify(askA.busy)
        client.saveFails("guide days must be 1, 3 or 7", put.id)
        turns()
        compare(askA.error, "Could not save. The server said: “guide days must be 1, 3 or 7”.")
        compare(store.phase, "ready")
        verify(askA.offersRetry)
        client.forget()
        verify(askA.retry())
        compare(count("saveSettings"), 1)
        compare(client.lastRequest("saveSettings").path, put.path)
        compare(client.lastRequest("saveSettings").body.values.guideDays, 7)
        client.settingsSaved(localChannels(false), id)
        turns()
        verify(askA.done)
    }

    function test_refused_save_for_store_addon_can_be_tried_again() {
        var id = client.ids.localChannels
        open(id, { surface: localChannels(false) })
        verify(store.saveField(askA, fieldOf(store.surface, "showEndedEvents"), true))
        client.refuseNotOwner("saveSettings", id)
        turns()
        compare(askA.error, "Could not save. Only the person who runs this server can do that.")
        compare(store.phase, "ready")
        compare(fieldOf(store.surface, "showEndedEvents").value, false)
        client.forget()
        verify(askA.retry())
        compare(count("saveSettings"), 1)
        compare(client.lastRequest("saveSettings").body.values.showEndedEvents, true)
        client.settingsSaved(localChannels(true), id)
        turns()
        compare(askA.error, "")
        compare(fieldOf(store.surface, "showEndedEvents").value, true)
    }

    // ---- refusals on opening ----

    function test_owner_refusal_stops_asking() {
        store.extensionId = client.ids.qbittorrent
        store.active = true
        client.refuseNotOwner("controlSurface", client.ids.qbittorrent)
        client.refuseNotOwner("secrets")
        client.refuseNotOwner("status")
        client.refuseNotOwner("catalog")
        turns()
        compare(store.phase, "refusedOwner")
        compare(store.surface, null)
        client.forget()
        store.workTimer.triggered()
        store.setupTimer.triggered()
        verify(!store.workTimer.running)
        store.active = false
        store.active = true
        compare(client.requests.length, 0)
        compare(store.menu.length, 0)
    }

    function test_setup_needed_refusal_offers_check_again() {
        store.extensionId = client.ids.localChannels
        store.active = true
        client.refuseOwnerNotTold("controlSurface", client.ids.localChannels)
        client.refuseOwnerNotTold("secrets")
        client.refuseOwnerNotTold("status")
        client.refuseOwnerNotTold("catalog")
        turns()
        compare(store.phase, "refusedSetUp")
        client.forget()
        verify(store.load())
        verify(!store.load())
        compare(count("controlSurface"), 1)
        compare(count("secrets"), 1)
        compare(count("status"), 1)
        client.surfaceArrives(localChannels(false), client.ids.localChannels)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        compare(store.name, "Local Channels")
    }

    function test_nothing_shown_before_own_first_answer() {
        client.setAddOns({ extensionControlSurface: qbSurface(), extensionsStatusItems: client.sampleStatus().items,
                           extensionsInstalled: client.sampleCatalog().installed })
        store.extensionId = client.ids.qbittorrent
        compare(store.phase, "loading")
        store.active = true
        compare(store.phase, "loading")
        compare(store.surface, null)
        compare(store.item, null)
        compare(count("catalog"), 0)
        client.setAddOns({ extensionControlSurface: qbSurface({ profile: "aggressive" }) })
        compare(store.surface, null)
        compare(store.phase, "loading")
        client.surfaceArrives(qbSurface(), client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        compare(store.surface, null)
        client.statusArrives(client.sampleStatus())
        turns()
        compare(store.phase, "ready")
        compare(fieldOf(store.surface, "downloaderProfile").value, "balanced")
        compare(store.item.name, "Torrent downloader")
        compare(store.line, "qBittorrent, behind the VPN")
    }

    function test_a_load_that_never_answers_gives_up() {
        store.extensionId = client.ids.qbittorrent
        store.active = true
        tryCompare(store, "phase", "failed", 2000)
        compare(store.failure, "The server did not answer.")
        compare(store.readTicket, 0)
    }

    // ---- reading again ----

    function test_no_follow_up_reads_after_save() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        verify(askA.done)
        compare(fieldOf(store.surface, "downloaderProfile").value, "aggressive")
        compare(sentKinds(), ["saveSettings", "status"])
        client.statusArrives(client.sampleStatus())
        turns()
        compare(sentKinds(), ["saveSettings", "status"])
    }

    function test_reads_every_2500_only_while_work_and_in_sight() {
        open(client.ids.qbittorrent, { surface: qbSurface({ summary: "Certification queued or running: 1" }) })
        verify(store.workGoingOn)
        compare(store.workTimer.interval, 2500)
        verify(store.workTimer.running)
        store.workTimer.triggered()
        compare(sentKinds(), ["controlSurface", "status"])
        verify(!store.workTimer.running)
        store.workTimer.triggered()
        compare(sentKinds(), ["controlSurface", "status"])
        client.surfaceArrives(qbSurface({ summary: "Certification queued or running: 1" }), client.ids.qbittorrent)
        client.statusArrives(client.sampleStatus())
        turns()
        verify(store.workTimer.running)
        // Out of sight: nothing.
        client.forget()
        store.active = false
        verify(!store.workTimer.running)
        store.workTimer.triggered()
        compare(client.requests.length, 0)
        // Back in sight: one read, then the reading goes on while the work does.
        store.active = true
        compare(sentKinds(), ["controlSurface", "status"])
        client.surfaceArrives(qbSurface({ summary: "Certification queued or running: 0" }), client.ids.qbittorrent)
        client.statusArrives(client.sampleStatus())
        turns()
        verify(!store.workGoingOn)
        verify(!store.workTimer.running)
        client.forget()
        store.workTimer.triggered()
        compare(client.requests.length, 0)
    }

    function test_work_from_progress_severity() {
        open(client.ids.qbittorrent, { surface: qbSurface(),
             status: statusWith({ "elixir.modules.qbittorrent": { severity: "progress", statusCode: "runtime_starting" } }) })
        verify(store.workGoingOn)
        verify(store.workTimer.running)
        store.workTimer.triggered()
        compare(sentKinds(), ["controlSurface", "status"])
    }

    // ---- writes ----

    function test_one_write_at_a_time() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(store.saveField(askA, fieldOf(store.surface, "guideDays"), 7))
        verify(store.writing)
        verify(!store.saveField(askB, fieldOf(store.surface, "showEndedEvents"), true))
        compare(store.sendAction(askB, { id: "disconnect_live_account", label: "Disconnect account" }, ({})), false)
        compare(count("saveSettings"), 1)
        compare(count("action"), 0)
        // No read of the page while a write is out.
        verify(!store.load())
        store.active = false
        store.active = true
        compare(count("controlSurface"), 0)
        client.settingsSaved(localChannels(false), client.ids.localChannels)
        turns()
        verify(!store.writing)
        verify(store.saveField(askB, fieldOf(store.surface, "showEndedEvents"), true))
        compare(count("saveSettings"), 2)
    }

    function test_toggle_shows_new_value_only_when_taken() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(store.saveField(askA, fieldOf(store.surface, "showEndedEvents"), true))
        compare(fieldOf(store.surface, "showEndedEvents").value, false)
        verify(askA.busy)
        client.settingsSaved(localChannels(true), client.ids.localChannels)
        turns()
        compare(fieldOf(store.surface, "showEndedEvents").value, true)
        verify(!askA.busy)
        verify(askA.done)
        verify(store.saveField(askA, fieldOf(store.surface, "showEndedEvents"), false))
        client.saveFails("the guide is busy", client.ids.localChannels)
        turns()
        compare(fieldOf(store.surface, "showEndedEvents").value, true)
        compare(askA.error, "Could not save. The server said: “the guide is busy”.")
    }

    // ---- the roads of a button ----

    function test_action_routes() {
        open(client.ids.prowlarr, { surface: qbSurface({ id: client.ids.prowlarr }) })
        // Another add-on's page: pushed on the same stack, nothing sent.
        var road = store.runAction(askA, { id: "open_connector", label: "Open", kind: "secondary",
                                           navigateExtensionId: client.ids.nzbgeek })
        compare(road.road, "navigate")
        compare(rig.stack.pushed.length, 1)
        verify(/AddonPage\.qml$/.test(rig.stack.pushed[0].url))
        compare(rig.stack.pushed[0].properties.extensionId, client.ids.nzbgeek)
        compare(store.runAction(askA, { id: "self", label: "Open", navigateExtensionId: client.ids.prowlarr }).road, "navigate")
        compare(rig.stack.pushed.length, 1)
        // The add-on store, over this page on the same stack, with the kind of add-on asked for.
        road = store.runAction(askA, { id: "browse_marketplace", label: "Browse", navigateView: "extensions_marketplace",
                                       params: { marketplaceKind: "connector", marketplaceTargetCapability: "indexer.registry",
                                                 marketplaceFilterLabel: "Indexer connectors" } })
        compare(road.road, "store")
        verify(/glasshouse\/addons\/StorePage\.qml$/.test(rig.stack.pushed[1].url), rig.stack.pushed[1].url)
        verify(rig.stack.pushed[1].properties.stackView === rig.stack)
        compare(rig.stack.pushed[1].properties.filter,
                { kind: "connector", capability: "indexer.registry", label: "Indexer connectors" })
        compare(rig.stack.pushed[1].properties.focusMarketplace, undefined)
        compare(rig.stack.pushed[1].properties.marketplaceKindFilter, undefined)
        compare(Object.keys(rig.stack.pushed[1].properties).sort(), ["filter", "stackView"])
        // Without a filter the store opens on everything.
        road = store.runAction(askA, { id: "browse_all", label: "Browse", navigateView: "extensions_marketplace" })
        compare(road.road, "store")
        compare(rig.stack.pushed[2].properties.filter, { kind: "", capability: "", label: "" })
        // A link: opened outside, with the sign-in for the app's own page.
        road = store.runAction(askA, { id: "open_service_ui", label: "Open UI", openUrl: "/api/v1/extensions/instances/x/ui/start" })
        compare(road.road, "opened")
        compare(rig.opened.length, 1)
        // Values to type first: the page asks; nothing sent.
        var prompt = { id: "add_server", label: "Add provider", kind: "primary",
                       params: { promptTitle: "Add NZBGet provider", submitLabel: "Add", group: "main",
                                 promptFields: [{ id: "host", label: "Host", fieldType: "text", value: "", required: true }] } }
        road = store.runAction(askA, prompt)
        compare(road.road, "prompt")
        compare(road.params.group, "main")
        verify(road.params.promptFields === undefined)
        compare(store.mergeParams(prompt, { host: "news.example.test" }).host, "news.example.test")
        compare(store.mergeParams(prompt, { host: "news.example.test" }).promptTitle, undefined)
        // Keys first: only the missing ones are asked for.
        var keyed = { id: "connect_indexer", label: "Connect", kind: "primary", secretScopeInstanceId: prowlarrCopy,
                      secretKeys: ["api_key", "indexer.extra.username"], requiredFields: ["api_key", "username"] }
        road = store.runAction(askA, keyed)
        compare(road.road, "keys")
        compare(road.missing.length, 1)
        compare(road.missing[0].key, "indexer.extra.username")
        compare(road.missing[0].requiredField, "username")
        // A question first.
        road = store.runAction(askA, { id: "remove_item", label: "Remove", kind: "danger", params: { itemId: "e1" },
                                       confirmText: "Remove Ember from qBittorrent?" })
        compare(road.road, "confirm")
        compare(client.requests.length, 0)
        // Keys all saved and no question: the action goes.
        road = store.runAction(askA, { id: "connect_saved", label: "Connect", secretScopeInstanceId: prowlarrCopy,
                                       secretKeys: ["api_key"], requiredFields: ["api_key"] })
        compare(road.road, "sent")
        compare(client.lastRequest("action").actionId, "connect_saved")
        client.actionAnswers({ success: true, message: "Connected.", controlSurface: qbSurface({ id: client.ids.prowlarr }) }, client.ids.prowlarr)
        turns()
        // A plain one, with its params as sent.
        client.forget()
        road = store.runAction(askB, { id: "pause_item", label: "Pause", kind: "secondary", params: { itemId: "e1" } })
        compare(road.road, "sent")
        compare(client.lastRequest("action").body.params.itemId, "e1")
        compare(client.lastRequest("action").path,
                "/api/v1/extensions/stack.98a1d7b3.prowlarr/control-surface/actions/pause_item")
        client.actionAnswers({ success: true, message: "Paused.", controlSurface: qbSurface({ id: client.ids.prowlarr }) }, client.ids.prowlarr)
        turns()
        compare(store.actionDone.actionId, "pause_item")
        compare(store.actionDone.words, "Paused.")
        verify(askB.done)
    }

    function test_open_own_page_keeps_todays_address() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        compare(store.ownPageUrl, "/api/v1/extensions/instances/" + qbCopy + "/ui/start")
        verify(store.menu.map(function(one) { return one.id }).indexOf("openOwnPage") >= 0)
        compare(store.openOwnPage(store.ownPageUrl), "")
        compare(rig.opened[0], "http://192.168.1.20:44301/api/v1/extensions/instances/" + qbCopy + "/ui/start?access_token=token")
        compare(store.openOwnPage("https://provider.example.test/connect?code=1"), "")
        compare(rig.opened[1], "https://provider.example.test/connect?code=1")
        compare(store.openOwnPage("api/v1/extensions/instances/a/ui/start?x=1"), "")
        compare(rig.opened[2], "http://192.168.1.20:44301/api/v1/extensions/instances/a/ui/start?x=1&access_token=token")
        // A sign-in about to run out: renewed, and the press says why nothing opened.
        client.nearEnd = true
        compare(store.openOwnPage(store.ownPageUrl), store.text.renewingWords)
        compare(rig.opened.length, 3)
        compare(client.renewals, ["Session expired. Please sign in again."])
    }

    // ---- an account connected in the browser ----

    function startConnecting() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        var start = store.surface.sections[0].actions[0]
        compare(store.runAction(askA, start).road, "connect")
        compare(store.setup.state, "starting")
        var request = client.lastRequest("accountSetup")
        compare(request.instanceId, "8c88b24e-5c29-55e9-9bce-ce7a0a6a5c63")
        client.accountSetupStarts({ setupId: "setup-1", configureUrl: "https://provider.example.test/connect?one=time" })
        compare(store.setup.state, "waiting")
        compare(store.setup.words, store.text.waitingWords)
        compare(rig.opened, ["https://provider.example.test/connect?one=time"])
        turns()
        // The account is not connected yet: the press shows no tick; the wait's row says what
        // goes on.
        verify(!askA.busy)
        verify(!askA.done)
        compare(askA.error, "")
        client.forget()
    }

    function test_account_setup_waits_and_asks_every_1500_in_sight() {
        startConnecting()
        compare(store.setupTimer.interval, 1500)
        verify(store.setupTimer.running)
        store.setupTimer.triggered()
        compare(sentKinds(), ["accountSetupCheck"])
        verify(!store.setupTimer.running)
        store.setupTimer.triggered()
        compare(sentKinds(), ["accountSetupCheck"])
        client.accountSetupChecked({ status: "pending", completed: false })
        turns()
        compare(store.setup.state, "waiting")
        verify(store.setupTimer.running)
        // Out of sight it does not ask.
        store.active = false
        verify(!store.setupTimer.running)
        client.forget()
        store.setupTimer.triggered()
        compare(client.requests.length, 0)
        store.active = true
        client.surfaceArrives(localChannels(false), client.ids.localChannels)
        client.statusArrives(client.sampleStatus())
        turns()
        verify(store.setupTimer.running)
        client.forget()
        store.setupTimer.triggered()
        client.accountSetupChecked({ status: "completed", completed: true })
        compare(store.setup.state, "done")
        compare(store.setup.words, store.text.connectedWords)
        turns()
        verify(!store.setupTimer.running)
        compare(sentKinds(), ["accountSetupCheck", "controlSurface", "status"])
    }

    function test_account_setup_cancel() {
        startConnecting()
        store.cancelConnect()
        compare(store.setup.state, "")
        verify(!store.setupTimer.running)
        store.setupTimer.triggered()
        compare(client.requests.length, 0)
        // Connecting again is allowed once cancelled.
        compare(store.runAction(askA, store.surface.sections[0].actions[0]).road, "connect")
        compare(count("accountSetup"), 1)
    }

    function test_account_setup_ran_out_on_410() {
        startConnecting()
        store.setupTimer.triggered()
        client.accountSetupExpired()
        turns()
        compare(store.setup.state, "ranOut")
        compare(store.setup.words, store.text.ranOutWords)
        verify(!store.setupTimer.running)
        compare(store.phase, "ready")
    }

    function test_account_setup_retries_twice_when_unanswered() {
        startConnecting()
        for (var i = 0; i < 2; ++i) {
            store.setupTimer.triggered()
            client.accountSetupFails("Connection refused", "setup-1", { status: 0 })
            turns()
            compare(store.setup.state, "waiting")
            verify(store.setupTimer.running)
        }
        store.setupTimer.triggered()
        client.accountSetupFails("Connection refused", "setup-1", { status: 0 })
        turns()
        compare(store.setup.state, "ranOut")
        // Nothing answered: the time did not run out, the server was not reached.
        compare(store.setup.words, "Could not reach your server. Connect again when it is back.")
    }

    // ---- keys before an action, and an extra turned on ----

    function test_keys_then_action() {
        open(client.ids.prowlarr, { surface: qbSurface({ id: client.ids.prowlarr }) })
        var action = { id: "connect_indexer", label: "Connect", kind: "primary", secretScopeInstanceId: prowlarrCopy,
                       secretKeys: ["api_key", "indexer.extra.username"], requiredFields: ["api_key", "username"],
                       params: { indexer: "extra" } }
        var road = store.runAction(askKey, action)
        compare(road.road, "keys")
        // A value for a key already saved is not sent again.
        verify(store.keysThenRun(askKey, action, [{ key: "api_key", value: "old-KEY-1" },
                                                  { key: "indexer.extra.username", value: "user-SECRET-2" }], road.params))
        compare(sentKinds(), ["createSecret"])
        compare(client.lastRequest("createSecret").secretKey, "indexer.extra.username")
        compare(client.timesSent("old-KEY-1"), 0)
        compare(askKey.again, null)
        client.secretCreated("indexer.extra.username")
        compare(count("action"), 0)
        var keysNow = client.sampleSecrets().concat([{ secretId: "s-new", scope: "instance", scopeId: prowlarrCopy,
                                                        key: "indexer.extra.username", createdAt: "2026-11-30T12:00:00Z", rotatable: false }])
        client.secretsArrive(keysNow)
        compare(count("action"), 0)
        turns()
        compare(keysStoredSpy.count, 1)
        compare(count("action"), 1)
        compare(client.lastRequest("action").actionId, "connect_indexer")
        compare(client.lastRequest("action").body.params.indexer, "extra")
        client.actionAnswers({ success: true, message: "Connected.", controlSurface: qbSurface({ id: client.ids.prowlarr }) }, client.ids.prowlarr)
        turns()
        verify(askKey.done)

        // A key the server will not store: no action.
        client.forget()
        var second = { id: "connect_other", label: "Connect", secretScopeInstanceId: prowlarrCopy,
                       secretKeys: ["indexer.other.api_key"], requiredFields: ["api_key"] }
        compare(store.runAction(askKey, second).road, "keys")
        verify(store.keysThenRun(askKey, second, [{ key: "indexer.other.api_key", value: "other-SECRET-3" }], ({})))
        client.secretFails("secret already exists", "indexer.other.api_key", { status: 409, code: "conflict" })
        turns()
        compare(askKey.error, store.text.keyExistsWords)
        compare(count("action"), 0)
        compare(keysStoredSpy.count, 1)
    }

    function test_keys_then_a_question() {
        open(client.ids.prowlarr, { surface: qbSurface({ id: client.ids.prowlarr }) })
        var action = { id: "replace_indexer", label: "Replace", kind: "danger", secretScopeInstanceId: prowlarrCopy,
                       secretKeys: ["indexer.q.api_key"], requiredFields: ["api_key"], confirmText: "Replace it?" }
        verify(store.keysThenRun(askKey, action, [{ key: "indexer.q.api_key", value: "q-SECRET-4" }], ({})))
        client.secretCreated("indexer.q.api_key")
        client.secretsArrive(client.sampleSecrets())
        turns()
        compare(confirmSpy.count, 1)
        compare(confirmSpy.signalArguments[0][0].id, "replace_indexer")
        compare(count("action"), 0)
    }

    function test_extra_save_and_turn_on() {
        open(client.ids.arrStack, { catalog: arrCatalog(false) })
        compare(store.extras.count, 1)
        verify(store.addExtra(askKey, client.ids.nzbgeek, [{ key: "indexer.nzbgeek.api_key", value: "geek-SECRET-5" }]))
        compare(sentKinds(), ["createSecret"])
        compare(client.lastRequest("createSecret").scopeId, prowlarrCopy)
        client.secretCreated("indexer.nzbgeek.api_key")
        client.secretsArrive(client.sampleSecrets())
        compare(count("enable"), 0)
        compare(count("catalog"), 0)
        turns()
        compare(sentKinds(), ["createSecret", "secrets", "catalog"])
        verify(askKey.busy)
        client.catalogArrives(arrCatalog(false))
        turns()
        compare(count("enable"), 1)
        compare(client.lastRequest("enable").extensionId, client.ids.nzbgeek)
        client.enableAnswers(client.ids.nzbgeek)
        answerFollowUps()
        compare(count("reconcileNow"), 1)
        compare(count("status"), 1)
        client.reconcileNowAnswers({ run: { run_id: "r-1" } })
        answerFollowUps()
        compare(count("status"), 2)
        compare(extraSpy.count, 1)
        compare(extraSpy.signalArguments[0][1], true)
        verify(askKey.done)
        client.statusArrives(client.sampleStatus())
        turns()

        // Installed and on already: no turning on, only the pass that sets it up.
        client.forget()
        verify(store.addExtra(askKey, client.ids.nzbgeek, []))
        compare(sentKinds(), ["catalog"])
        client.catalogArrives(arrCatalog(true))
        turns()
        compare(count("enable"), 0)
        compare(count("reconcileNow"), 1)
    }

    function test_extra_not_available() {
        open(client.ids.arrStack, { catalog: arrCatalog(false) })
        verify(store.addExtra(askKey, client.ids.nzbgeek, []))
        client.catalogArrives(arrCatalog(false, false))
        turns()
        compare(count("enable"), 0)
        compare(count("reconcileNow"), 0)
        compare(store.extraNote.extensionId, client.ids.nzbgeek)
        compare(store.extraNote.words, store.text.extraUnavailableWords)
        compare(askKey.error, store.text.extraUnavailableWords)
    }

    // An extra that is not installed is found in the list of what can be installed by the id the
    // list carries (its entries have `id`, not `extension_id`), and installed from its source.
    function test_extra_not_installed_is_installed_from_the_list_by_its_id() {
        open(client.ids.arrStack, { catalog: arrCatalog(false) })
        verify(store.addExtra(askKey, client.ids.nzbgeek, []))
        compare(sentKinds(), ["catalog"])
        var catalog = arrCatalog(false, false)
        catalog.available = [
            { id: "standin.registry.trailers", version: "0.4.0", download_url: "https://registry.example.test/elixir/packages/trailers.elx",
              package_path: null, trust: "community" },
            { id: client.ids.nzbgeek, version: "1.2.0", download_url: "https://registry.example.test/elixir/packages/nzbgeek-1.2.0.elx",
              package_path: null, trust: "community" }]
        client.catalogArrives(catalog)
        turns()
        compare(count("install"), 1)
        compare(client.lastRequest("install").body.downloadUrl, "https://registry.example.test/elixir/packages/nzbgeek-1.2.0.elx")
        compare(count("enable"), 0)
        verify(askKey.busy)
        compare(store.extraNote.words, "")
    }

    // ---- turning off and on, removing ----

    function menuIds() {
        return store.menu.map(function(one) { return one.id })
    }
    function statusIs(changes) {
        client.fetchExtensionStatusSummary()
        client.statusArrives(statusWith(changes))
        turns()
    }

    function test_turn_off_rule() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(menuIds().indexOf("turnOff") >= 0)
        verify(menuIds().indexOf("turnOn") < 0)
        verify(menuIds().indexOf("checkAgain") >= 0)
        statusIs({ "elixir.modules.qbittorrent": { trustLevel: "untrusted" } })
        verify(menuIds().indexOf("turnOff") >= 0)
        statusIs({ "elixir.modules.qbittorrent": { trustLevel: "untrusted", enabled: false } })
        verify(menuIds().indexOf("turnOn") < 0)
        verify(menuIds().indexOf("turnOff") < 0)
        statusIs({ "elixir.modules.qbittorrent": { enabled: false } })
        verify(menuIds().indexOf("turnOn") >= 0)
        // "Turn off" asks nothing: it is sent at once.
        statusIs({})
        client.forget()
        verify(store.turnOff(askHead))
        compare(sentKinds(), ["disable"])
        client.disableFails("database is locked")
        turns()
        compare(askHead.error, "Could not turn it off. The server said: “database is locked”.")
    }

    function test_turn_off_rule_store_addon_and_part() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(menuIds().indexOf("turnOff") < 0)
        verify(menuIds().indexOf("turnOn") < 0)
        verify(menuIds().indexOf("remove") >= 0)
        store.active = false
        rig.destroy()
        init()
        open(client.ids.prowlarr, { surface: qbSurface({ id: client.ids.prowlarr }) })
        verify(menuIds().indexOf("turnOff") < 0)
        verify(menuIds().indexOf("turnOn") < 0)
        verify(menuIds().indexOf("remove") < 0)
    }

    function test_remove_uses_store_route_for_elx() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(store.remove(askHead))
        compare(sentKinds(), ["storeUninstall"])
        compare(client.lastRequest("storeUninstall").body.extension_id, client.ids.localChannels)
        rig.destroy()
        init()
        open(client.ids.qbittorrent, { surface: qbSurface(),
             status: statusWith({ "elixir.modules.qbittorrent": { canUninstall: true } }) })
        verify(store.remove(askHead))
        compare(sentKinds(), ["uninstall"])
    }

    function test_remove_pops_on_success() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        rig.stack.currentItem = rig.pageItem
        verify(store.remove(askHead))
        client.storeUninstallAnswers()
        answerFollowUps()
        compare(store.phase, "gone")
        compare(rig.stack.pops, 1)
        // Nothing more is asked once it is gone.
        client.forget()
        store.active = false
        store.active = true
        compare(client.requests.length, 0)
    }

    function test_remove_ends_under_another_page_pops_nothing() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        rig.stack.currentItem = rig.askA        // another page on top
        verify(store.remove(askHead))
        client.storeUninstallAnswers()
        answerFollowUps()
        compare(store.phase, "gone")
        compare(rig.stack.pops, 0)
        compare(store.goneLine, store.text.goneWords)
        // No old status beside the gone line, and nothing to press.
        compare(store.status.words, "")
        verify(store.locked === true)
        verify(!store.whatsWrong.shown)
        compare(store.menu.length, 0)
        // A mark the client clears afterwards brings no old word back.
        client.setUninstalling(client.ids.localChannels, true)
        client.setUninstalling(client.ids.localChannels, false)
        compare(store.status.words, "")
    }

    function test_a_second_remove_says_nothing() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(store.remove(askHead))
        compare(store.status.words, "Removing")
        verify(store.remove(askB))
        compare(count("storeUninstall"), 1)
        turns()
        compare(askB.error, "")
        verify(!askB.busy)
        compare(store.status.words, "Removing")
    }

    function test_removal_out_of_time() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(store.remove(askHead))
        client.storeUninstallTimedOut()
        answerFollowUps()
        compare(askHead.error, store.text.removalTimedOut)
        compare(store.phase, "ready")
    }

    // ---- a sign-out, a change of profile ----

    function test_sign_out_cancels_quietly() {
        startConnecting()
        verify(store.saveField(askB, fieldOf(store.surface, "showEndedEvents"), true))
        client.signOut()
        turns()
        compare(askB.error, "")
        verify(!askB.busy)
        verify(!store.writing)
        compare(store.setup.state, "")
        verify(!store.setupTimer.running)
        verify(!store.workTimer.running)
        compare(signedOutSpy.count, 1)
        compare(store.surface.extensionId, client.ids.localChannels)
    }

    function test_emptied_slots_keep_the_page() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        client.selectProfile("profile-2", "")
        turns()
        compare(client.extensionControlSurface.extensionId, undefined)
        compare(client.extensionsStatusItems.length, 0)
        compare(store.surface.extensionId, client.ids.qbittorrent)
        compare(store.item.extensionId, client.ids.qbittorrent)
        compare(store.status.words, "Ready")
        compare(store.statusItems.length, client.sampleStatus().items.length)
        compare(store.goneLine, "")
        compare(store.phase, "ready")
        client.profileSelectAnswers("token-2", "owner")
        turns()
        // Another person: back to loading, and the next read decides.
        compare(store.phase, "loading")
        compare(store.surface.extensionId, client.ids.qbittorrent)
        verify(outOf("controlSurface") !== null)
        client.surfaceArrives(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        compare(fieldOf(store.surface, "downloaderProfile").value, "aggressive")
    }

    function test_settling_read_not_its_own_ends_settling() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        verify(store.saveField(askA, fieldOf(store.surface, "showEndedEvents"), true))
        client.fetchExtensionControlSurface(client.ids.debrid)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid), client.ids.debrid)
        client.settingsSaved(localChannels(true), client.ids.localChannels)
        turns()
        verify(store.settling)
        // The classic page reads again after the settling read went: its answer is thrown away too.
        client.fetchExtensionControlSurface(client.ids.debrid)
        var classic = client.lastRequest("controlSurface").id
        client.surfaceArrives(localChannels(true), client.ids.localChannels)
        client.surfaceArrives(client.sampleSurface(client.ids.debrid), classic)
        turns()
        verify(!store.settling)
        compare(fieldOf(store.surface, "showEndedEvents").value, false)
        compare(count("controlSurface"), 3)
        turns()
        compare(count("controlSurface"), 3)
    }

    function test_secret_field_saved_through_the_page_put() {
        var surface = client.sampleSurface(client.ids.debrid)
        surface.sections[0].fields = [{ id: "realDebridToken", label: "Real-Debrid API token",
                                        description: "From your Real-Debrid account.", fieldType: "password",
                                        value: null, required: false, readonly: false, secret: true, options: [] }]
        open(client.ids.debrid, { surface: surface })
        compare(store.secretFieldIds, ["realDebridToken"])
        verify(!store.saveField(askKey, fieldOf(store.surface, "realDebridToken"), "   "))
        compare(client.requests.length, 0)
        verify(store.saveField(askKey, fieldOf(store.surface, "realDebridToken"), "rd-SECRET-77"))
        compare(sentKinds(), ["saveSettings"])
        compare(client.lastRequest("saveSettings").body.values.realDebridToken, "<hidden>")
        compare(client.timesSent("rd-SECRET-77"), 1)
        compare(askKey.again, null)
        verify(!askKey.offersRetry)
        client.saveFails("token rejected", client.ids.debrid)
        turns()
        verify(!askKey.offersRetry)
        compare(client.timesSent("rd-SECRET-77"), 1)
    }

    function test_status_read_once_after_each_write() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        // A save.
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        compare(count("status"), 1)
        client.statusArrives(client.sampleStatus())
        turns()
        // A server action.
        verify(store.sendAction(askB, { id: "test_connection", label: "Test connection" }, ({})))
        client.actionAnswers({ success: true, message: "qBittorrent is reachable.", controlSurface: qbSurface() })
        turns()
        compare(count("status"), 2)
        compare(store.actionDone.words, "qBittorrent is reachable.")
        client.statusArrives(client.sampleStatus())
        turns()
        // A key replaced.
        verify(keys.replace(askKey, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", "new-SECRET-6"))
        compare(client.lastRequest("updateSecret").method, "PATCH")
        client.secretUpdated()
        client.secretsArrive(client.sampleSecrets())
        turns()
        compare(count("status"), 3)
        client.statusArrives(client.sampleStatus())
        turns()
        // A key removed.
        verify(keys.remove(askHead, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1"))
        client.secretDeleted()
        client.secretsArrive(client.sampleSecrets())
        turns()
        compare(count("status"), 4)
        compare(count("controlSurface"), 0)
    }

    // ---- a set ----

    function test_set_parts_and_extras_from_status() {
        open(client.ids.arrStack, { catalog: arrCatalog(true) })
        verify(store.isSet)
        compare(store.parts.count, 3)
        var names = [], words = [], lines = []
        for (var i = 0; i < store.parts.count; ++i) {
            names.push(store.parts.get(i).name)
            words.push(store.parts.get(i).statusWords)
            lines.push(store.parts.get(i).line)
        }
        compare(names, ["Prowlarr", "Radarr", "Sonarr"])
        compare(words, ["Ready", "Ready", "Ready"])
        compare(lines, ["Working normally.", "Working normally.", "Working normally."])
        compare(store.extras.count, 1)
        var extra = store.extras.get(0)
        compare(extra.id, client.ids.nzbgeek)
        compare(extra.title, "NZBGeek")
        compare(extra.statusWords, "Not set up")
        compare(extra.buttonWords, "Add key")
        compare(JSON.stringify(extra.missingKeys), JSON.stringify(["indexer.nzbgeek.api_key"]))
        compare(store.usesWords, "It also uses Torrent downloader and Usenet downloader.")
        compare(store.keyScopes, [prowlarrCopy])
        compare(store.keyOnly, ["indexer.nzbgeek.api_key"])
        compare(store.status.words, "Ready")
    }

    // ---- a press whose own answer removes its row ----

    // The client tells of the answer in the reply's own turn and ends the ticket a turn later. A
    // row the answer removed is gone by then, and the Ask inside it with it: it never hears its
    // ticket end. Here the Ask is left alive but deaf, which is what the store sees.
    function dropWithRow(ask) {
        ask.ticket = 0
    }
    function withoutEntity(surface) {
        surface.sections[1].entities = []
        return surface
    }
    function statusWithout(ids) {
        var answer = client.sampleStatus()
        answer.items = answer.items.filter(function(one) {
            return ids.indexOf(one.extensionId) < 0 && ids.indexOf(String(one.bundleId || "")) < 0
        })
        return answer
    }
    function checkAgainEnabled() {
        for (var i = 0; i < store.menu.length; ++i) {
            if (store.menu[i].id === "checkAgain") {
                return store.menu[i].enabled === true
            }
        }
        return false
    }

    function test_an_action_whose_answer_removes_its_row_ends_the_write() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        compare(store.runAction(askB, { id: "pause_item", label: "Pause", kind: "secondary", params: { itemId: "e1" } }).road, "sent")
        verify(store.writing)
        client.actionAnswers({ success: true, message: "Paused.", controlSurface: withoutEntity(qbSurface()) }, client.ids.qbittorrent)
        dropWithRow(askB)
        turns()
        wait(0)
        verify(!store.writing)
        compare(store.writeKind, "")
        compare(store.actionOut, "")
        // The answer is taken, the status is read once, and the page reads again.
        compare(store.surface.sections[1].entities.length, 0)
        compare(count("status"), 1)
        verify(checkAgainEnabled())
        verify(store.read("look", null))
        compare(count("controlSurface"), 1)
    }

    function test_a_key_removed_from_its_own_row_ends_the_write() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        compare(keys.count, 2)
        verify(keys.remove(askHead, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1"))
        verify(store.writing)
        client.secretDeleted()
        client.secretsArrive(client.sampleSecrets().filter(function(one) { return one.secretId !== "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1" }))
        compare(keys.count, 1)
        dropWithRow(askHead)
        turns()
        wait(0)
        verify(!store.writing)
        // ONE status read after the removal, and no other.
        compare(count("status"), 1)
        client.statusArrives(client.sampleStatus())
        turns()
        wait(0)
        compare(count("status"), 1)
        verify(checkAgainEnabled())
        verify(store.read("look", null))
        compare(count("controlSurface"), 1)
    }

    function test_a_save_whose_row_stays_ends_once() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        wait(0)
        verify(!store.writing)
        verify(askA.done)
        compare(count("status"), 1)
        wait(20)
        compare(count("status"), 1)
        compare(fieldOf(store.surface, "downloaderProfile").value, "aggressive")
    }

    function test_a_write_never_answered_ends_at_its_limit() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        store.writeLimit = 50
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        dropWithRow(askA)
        verify(store.writing)
        tryVerify(function() { return !store.writing }, 2000)
        verify(checkAgainEnabled())
        verify(store.read("look", null))
    }

    // ---- an add-on gone while its page is open ----

    function test_addon_gone_during_work_is_said_and_reads_stop() {
        open(client.ids.qbittorrent, { surface: qbSurface(),
             status: statusWith({ "elixir.modules.qbittorrent": { severity: "progress", statusCode: "runtime_starting" } }) })
        verify(store.workWanted)
        store.workTimer.triggered()
        compare(sentKinds(), ["controlSurface", "status"])
        client.statusArrives(statusWithout([client.ids.qbittorrent]))
        client.surfaceFails("extension not found", undefined, { status: 404 })
        turns()
        verify(store.missing)
        compare(store.goneLine, store.text.goneWords)
        compare(store.status.words, "")
        verify(store.locked === true)
        verify(!store.workWanted)
        client.forget()
        store.workTimer.triggered()
        compare(client.requests.length, 0)
    }

    // The page's read answers 500, the status answers without the add-on: the failure is
    // explained by the gone line, so "Check again" says nothing more and offers nothing.
    function test_addon_removed_elsewhere_found_at_check_again() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(store.checkAgain(askHead))
        client.surfaceFails("control surface not found", undefined, { status: 500 })
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(statusWithout([client.ids.qbittorrent]))
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        wait(0)
        compare(store.goneLine, "This add-on is not on this server any more.")
        compare(askHead.error, "")
        verify(!askHead.offersRetry)
        compare(store.status.words, "")
        verify(store.locked === true)
        verify(!store.whatsWrong.shown)
        verify(!store.workWanted)
        compare(menuIds(), ["checkAgain"])
        verify(checkAgainEnabled())
        client.forget()
        store.workTimer.triggered()
        compare(client.requests.length, 0)
    }

    function test_first_read_of_a_gone_addon_says_so() {
        store.extensionId = "elixir.modules.gone"
        store.active = true
        client.surfaceFails("extension not found", undefined, { status: 500 })
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "failed")
        verify(store.lost === true)
        compare(store.failure, "")
        // An add-on the status still lists only failed to load: it is not lost.
        rig.destroy()
        init()
        store.extensionId = client.ids.qbittorrent
        store.active = true
        client.surfaceFails("database is locked", undefined, { status: 500 })
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "failed")
        verify(store.lost === false)
        verify(store.failure !== "")
    }

    function test_a_set_removed_under_another_page_keeps_its_parts_and_shows_no_status() {
        open(client.ids.arrStack, { catalog: arrCatalog(true) })
        verify(store.isSet)
        compare(store.parts.count, 3)
        rig.stack.currentItem = rig.askA
        verify(store.remove(askHead))
        client.storeUninstallAnswers()
        var left = arrCatalog(true)
        left.installed = left.installed.filter(function(one) { return one.extension_id !== client.ids.arrStack })
        client.catalogArrives(left, outOf("catalog").id)
        answerFollowUps(statusWithout([client.ids.arrStack]))
        compare(store.phase, "gone")
        compare(store.status.words, "")
        verify(store.locked === true)
        // Still drawn as a set, never as an add-on with nothing in it, and the details keep
        // what they last showed.
        verify(store.isSet)
        verify(store.catalogRow !== null)
        compare(store.catalogRow.extension_id, client.ids.arrStack)
        verify(!store.whatsWrong.shown)
        compare(store.menu.length, 0)
    }

    // ---- limits and clocks ----

    function test_a_press_from_more_resets_its_ask() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(store.sendAction(askHead, { id: "test_connection", label: "Test connection" }, ({})))
        compare(askHead.limit, 180000)
        compare(askHead.patience, 15000)
        client.actionAnswers({ success: true, message: "Reachable.", controlSurface: qbSurface() })
        turns()
        verify(store.turnOff(askHead))
        compare(askHead.limit, 600000)
        compare(askHead.patience, 0)
        client.disableAnswers()
        answerFollowUps()
        verify(store.sendAction(askHead, { id: "test_connection", label: "Test connection" }, ({})))
        client.actionAnswers({ success: true, message: "Reachable.", controlSurface: qbSurface() })
        turns()
        client.statusArrives(client.sampleStatus())
        turns()
        verify(store.checkAgain(askHead))
        compare(askHead.limit, 600000)
        compare(askHead.patience, 0)
    }

    function test_account_connected_words_go_after_a_moment() {
        startConnecting()
        store.setupTimer.triggered()
        client.accountSetupChecked({ status: "completed", completed: true })
        compare(store.setup.state, "done")
        compare(store.setup.words, "Account connected.")
        verify(store.setupDoneTimer.running)
        compare(store.setupDoneTimer.interval, 2200)
        store.setupDoneTimer.triggered()
        compare(store.setup.state, "")
        compare(store.setup.words, "")
        // The page is still read after the check.
        turns()
        verify(count("controlSurface") === 1)
    }

    function test_set_up_check_never_answered_is_let_go() {
        startConnecting()
        store.setupTimer.triggered()
        compare(count("accountSetupCheck"), 1)
        verify(store.setupTicket !== 0)
        tryVerify(function() { return store.setupTicket === 0 }, 3000)
        compare(store.setup.state, "waiting")
        verify(store.setupTimer.running)
        store.setupTimer.triggered()
        compare(count("accountSetupCheck"), 2)
    }

    function test_status_read_never_answered_is_let_go() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        compare(count("status"), 1)
        verify(store.statusTicket !== 0)
        tryVerify(function() { return store.statusTicket === 0 }, 3000)
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "balanced"))
        client.settingsSaved(qbSurface({ profile: "balanced" }), client.ids.qbittorrent)
        turns()
        compare(count("status"), 2)
    }

    function test_work_waits_for_the_status_read_after_a_write() {
        open(client.ids.qbittorrent, { surface: qbSurface(),
             status: statusWith({ "elixir.modules.qbittorrent": { severity: "progress", statusCode: "runtime_starting" } }) })
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        compare(count("status"), 1)
        verify(!store.workWanted)
        store.workTimer.triggered()
        compare(count("status"), 1)
        compare(count("controlSurface"), 0)
        client.statusArrives(statusWith({ "elixir.modules.qbittorrent": { severity: "progress", statusCode: "runtime_starting" } }))
        turns()
        verify(store.workWanted)
    }

    // ---- the account's wait ----

    function test_setup_wait_ends_by_cause_data() {
        return [
            { tag: "nothing answered", words: "Connection refused", detail: { status: 0 }, times: 3,
              said: "Could not reach your server. Connect again when it is back." },
            { tag: "the wait is over", words: "account setup session expired", detail: { status: 410, code: "account_setup_expired" },
              times: 1, said: "The time to connect ran out. Connect again." },
            { tag: "the server failed", words: "internal server error", detail: { status: 500 }, times: 1,
              said: "Could not check the connection. Something went wrong on the server." }
        ]
    }
    function test_setup_wait_ends_by_cause(data) {
        startConnecting()
        for (var i = 0; i < data.times; ++i) {
            store.setupTimer.triggered()
            client.accountSetupFails(data.words, "setup-1", data.detail)
            turns()
        }
        compare(store.setup.state, "ranOut")
        compare(store.setup.words, data.said)
    }

    function test_connect_is_not_live_while_the_browser_wait_runs() {
        startConnecting()
        var start = store.surface.sections[0].actions[0]
        verify(store.waitsForAccount(start) === true)
        verify(store.waitsForAccount({ id: "disconnect_live_account", label: "Disconnect account" }) === false)
        verify(store.waitsForAccount(null) === false)
        store.cancelConnect()
        verify(store.waitsForAccount(start) === false)
    }

    function test_connect_with_sign_in_about_to_run_out_says_so() {
        open(client.ids.localChannels, { surface: localChannels(false) })
        client.nearEnd = true
        compare(store.runAction(askA, store.surface.sections[0].actions[0]).road, "connect")
        client.accountSetupStarts({ setupId: "setup-1", configureUrl: "https://provider.example.test/connect?one=time" })
        turns()
        compare(rig.opened.length, 0)
        compare(store.setup.state, "")
        verify(!store.setupTimer.running)
        compare(askA.error, "Your sign-in is being renewed. Try again in a moment.")
        verify(!askA.done)
    }

    // ---- More ----

    function test_more_keeps_its_items_through_an_equal_answer() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        var before = store.menu
        statusIs({ "elixir.modules.debrid": { description: "Something else." } })
        verify(store.menu === before, "an answer that changes nothing of More keeps its items")
    }

    function test_more_follows_reads_and_writes() {
        open(client.ids.qbittorrent, { surface: qbSurface() })
        verify(checkAgainEnabled())
        verify(store.checkAgain(askHead))
        client.statusArrives(client.sampleStatus())
        verify(!checkAgainEnabled())
        client.surfaceFails("database is locked")
        client.secretsArrive(client.sampleSecrets())
        turns()
        verify(checkAgainEnabled(), "a read that failed leaves Check again live")
        verify(store.saveField(askA, fieldOf(store.surface, "downloaderProfile"), "aggressive"))
        verify(!checkAgainEnabled(), "a write out turns Check again off")
        client.settingsSaved(qbSurface({ profile: "aggressive" }), client.ids.qbittorrent)
        turns()
        verify(checkAgainEnabled())
    }

    // ---- the orange panel's "Check again" ----

    function test_check_again_on_a_refusal_says_why_it_failed() {
        store.extensionId = client.ids.localChannels
        store.active = true
        client.refuseOwnerNotTold("controlSurface", client.ids.localChannels)
        client.refuseOwnerNotTold("secrets")
        client.refuseOwnerNotTold("status")
        client.refuseOwnerNotTold("catalog")
        turns()
        compare(store.phase, "refusedSetUp")
        compare(store.checkWords, "")
        client.forget()
        verify(store.load())
        for (var n = 0; n < 4; ++n) {
            client.requestFails(["controlSurface", "secrets", "status", "catalog"], "Connection refused", undefined, { status: 0 })
        }
        turns()
        compare(store.phase, "refusedSetUp")
        compare(store.checkWords, "Could not check. The server did not answer.")
        // A read that works says nothing more.
        verify(store.load())
        client.surfaceArrives(localChannels(false), client.ids.localChannels)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        compare(store.checkWords, "")
    }

    // ---- "What's wrong" ----

    // "Turn on" when every copy is off: one copy turned on, right here.
    function copiesOff(id) {
        var change = {}
        change[id || client.ids.qbittorrent] = { severity: "disabled", statusCode: "instances_disabled", label: "Off",
                                                 enabled: true, description: "All instances for this extension are turned off.",
                                                 primaryAction: "finish_setup", primaryActionLabel: "Open" }
        return statusWith(change)
    }
    function copyRow(id, extensionId, name) {
        return { instance_id: id, extension_id: extensionId, instance_name: name, config_json: null, runtime_version: "1.0.0",
                 rollback_version: null, created_at: "2026-10-30T10:07:00Z", updated_at: "2026-11-20T17:45:00Z", enabled: false }
    }
    readonly property string spareCopy: "0b8f5a8e-2f61-4c7a-9a55-6a2f3c1d9e01"
    // Answers what the switch's answer reads by itself: the copies and the find preferences.
    function answerSwitchReads(list) {
        client.instancesArrive(list || client.sampleInstances())
        client.preferencesArrive({ preferences: {} })
        turns()
    }

    function test_turn_on_is_offered_when_every_copy_is_off() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        verify(store.whatsWrong.shown)
        compare(store.whatsWrong.text, "Everything in it is turned off.")
        compare(store.whatsWrong.line, "Turn it back on to use it.")
        compare(store.whatsWrong.buttonWords, "Turn on")
        compare(store.whatsWrong.action, "turnOnCopy")
        compare(store.expertPageUrl, undefined)
        compare(store.openExpertPage, undefined)
    }

    function test_turn_on_reads_the_copies_first_then_turns_the_default_on() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        compare(store.instanceIds.length, 0, "the details were never opened")
        var road = store.runWhatsWrong(askB)
        compare(road.road, "sent")
        compare(sentKinds(), ["instances"])
        verify(askB.busy)
        verify(store.writing)
        verify(store.locked)
        // A second press while it is out sends nothing.
        compare(store.runWhatsWrong(askB).road, "")
        compare(client.requests.length, 1)
        // The copies: another add-on's "default", then this one's spare copy, then its "default".
        client.instancesArrive([copyRow(prowlarrCopy, client.ids.prowlarr, "default"),
                                copyRow(spareCopy, client.ids.qbittorrent, "spare"),
                                copyRow(qbCopy, client.ids.qbittorrent, "default")])
        turns()
        verify(askB.busy, "busy through both steps")
        verify(store.writing)
        var sent = outOf("instanceEnabled")
        verify(sent !== null, "the copy is turned on once its id is known")
        compare(sent.method, "PATCH")
        compare(sent.path, "/api/v1/extensions/instances/" + qbCopy)
        compare(sent.body, { enabled: true })
        compare(sent.ticket, askB.ticket)
        compare(count("instanceEnabled"), 1)
        compare(count("status"), 0, "the status is read only when the switch has ended")
        compare(store.runWhatsWrong(askB).road, "")
        compare(count("instanceEnabled"), 1)
        client.forget()
        client.instanceEnabledAnswers()
        answerSwitchReads()
        verify(!askB.busy)
        verify(askB.done)
        compare(askB.error, "")
        verify(!store.writing)
        // The status is read again, so "What's wrong" and the head say what the server says.
        compare(count("status"), 1)
        client.statusArrives(client.sampleStatus())
        turns()
        verify(!store.whatsWrong.shown)
        compare(store.status.words, "Ready")
    }

    function test_turn_on_with_the_copies_known_sends_at_once_and_takes_the_first_without_a_default() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        verify(store.openDetails())
        client.instancesArrive([copyRow(prowlarrCopy, client.ids.prowlarr, "default"),
                                copyRow(spareCopy, client.ids.qbittorrent, "spare"),
                                copyRow(qbCopy, client.ids.qbittorrent, "living-room")])
        turns()
        compare(store.instanceIds, [spareCopy, qbCopy])
        client.forget()
        compare(store.runWhatsWrong(askB).road, "sent")
        compare(sentKinds(), ["instanceEnabled"])
        compare(outOf("instanceEnabled").path, "/api/v1/extensions/instances/" + spareCopy)
        compare(outOf("instanceEnabled").body, { enabled: true })
        verify(askB.busy)
        client.instanceEnabledAnswers()
        answerSwitchReads()
        verify(!askB.busy)
        compare(count("status"), 1)
    }

    function test_a_refused_turn_on_says_why_and_offers_it_again() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        verify(store.runWhatsWrong(askB).road === "sent")
        client.instancesArrive(client.sampleInstances())
        turns()
        client.forget()
        client.instanceEnabledFails("missing required secrets: instance:" + qbCopy + ":qbittorrent_password", undefined,
                                    { status: 400, code: "bad_request" })
        turns()
        verify(!askB.busy)
        verify(!askB.done)
        compare(askB.error, "Couldn't turn it on. It needs a key first.")
        verify(askB.offersRetry)
        verify(!store.writing)
        compare(count("status"), 1, "the status is read again after a refusal too")
        client.statusArrives(copiesOff())
        turns()
        compare(store.whatsWrong.action, "turnOnCopy")
        compare(store.whatsWrong.buttonWords, "Turn on")
        // Try again: the whole press again, from the copies.
        client.forget()
        verify(askB.retry())
        compare(sentKinds(), ["instances"])
        client.instancesArrive(client.sampleInstances())
        turns()
        client.instanceEnabledFails("database is locked", undefined, { status: 500 })
        turns()
        compare(askB.error, "Couldn't turn it on. The server said: “database is locked”.")
        // And the button pressed again works.
        client.forget()
        compare(store.runWhatsWrong(askB).road, "sent")
        client.instancesArrive(client.sampleInstances())
        turns()
        client.instanceEnabledAnswers()
        answerSwitchReads()
        verify(askB.done)
        compare(askB.error, "")
    }

    // The copies known from the details may be stale: a copy removed elsewhere is refused. The
    // next press reads the copies again rather than send the same id once more.
    function test_after_a_refused_turn_on_the_next_press_reads_the_copies_again() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        verify(store.openDetails())
        client.instancesArrive([copyRow(qbCopy, client.ids.qbittorrent, "default")])
        turns()
        client.forget()
        compare(store.runWhatsWrong(askB).road, "sent")
        compare(sentKinds(), ["instanceEnabled"])
        client.instanceEnabledFails("instance not found", undefined, { status: 404, code: "not_found" })
        turns()
        verify(!askB.busy)
        compare(askB.error, "Couldn't turn it on. Its copy is not there any more.")
        client.statusArrives(copiesOff())
        turns()
        client.forget()
        verify(askB.retry())
        compare(sentKinds(), ["instances"], "the copies are read again, not the same id sent")
        client.instancesArrive([copyRow(spareCopy, client.ids.qbittorrent, "spare")])
        turns()
        compare(outOf("instanceEnabled").path, "/api/v1/extensions/instances/" + spareCopy)
        client.instanceEnabledAnswers()
        answerSwitchReads([copyRow(spareCopy, client.ids.qbittorrent, "spare")])
        verify(askB.done)
        compare(askB.error, "")
    }

    function test_no_copy_ends_in_words_not_a_wait() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        verify(store.runWhatsWrong(askB).road === "sent")
        client.instancesArrive([copyRow(prowlarrCopy, client.ids.prowlarr, "default")])
        turns()
        verify(!askB.busy)
        verify(!store.writing)
        compare(askB.error, "Couldn't turn it on. It has no copy to turn on.")
        verify(askB.offersRetry)
        compare(count("instanceEnabled"), 0)
    }

    function test_copies_that_cannot_be_read_end_in_words_not_a_wait() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        verify(store.runWhatsWrong(askB).road === "sent")
        client.instancesFail("Internal Server Error", undefined, { status: 500 })
        turns()
        verify(!askB.busy)
        verify(!store.writing)
        compare(askB.error, "Couldn't turn it on. Something went wrong on the server.")
        verify(askB.offersRetry)
        compare(count("instanceEnabled"), 0)
        // An answer that is not a list is no better.
        client.forget()
        verify(askB.retry())
        client.instancesArrive({ not: "a list" })
        turns()
        verify(!askB.busy)
        verify(askB.error.indexOf("Couldn't turn it on.") === 0, askB.error)
        compare(count("instanceEnabled"), 0)
    }

    function test_turn_on_sends_nothing_signed_out() {
        open(client.ids.qbittorrent, { surface: qbSurface(), status: copiesOff() })
        client.signOut()
        turns()
        client.forget()
        compare(store.turnOnCopy(askB), false)
        compare(store.runWhatsWrong(askB).road, "")
        compare(client.requests.length, 0)
        verify(!askB.busy)
    }

    function test_a_store_add_on_that_is_itself_off_offers_no_turn_on() {
        var change = {}
        change[client.ids.torrentio] = { severity: "disabled", statusCode: "instances_disabled", label: "Off", enabled: false,
                                         description: "All instances for this extension are turned off.",
                                         primaryAction: "finish_setup", primaryActionLabel: "Open" }
        open(client.ids.torrentio, { status: statusWith(change) })
        verify(store.whatsWrong.shown)
        compare(store.whatsWrong.buttonWords, "")
        compare(store.whatsWrong.action, "")
        compare(store.runWhatsWrong(askB).road, "")
        compare(client.requests.length, 0)
        verify(!askB.busy)
    }

    function test_whats_wrong_of_a_part_names_its_set() {
        open(client.ids.radarr, { surface: qbSurface({ id: client.ids.radarr }),
             status: statusWith({ "stack.98a1d7b3.radarr": { severity: "disabled", statusCode: "disabled", label: "Off",
                                                              enabled: false, primaryAction: "enable",
                                                              description: "This extension is installed but turned off." } }) })
        verify(store.whatsWrong.shown)
        compare(store.whatsWrong.line, "It is turned on and off with Arr Stack.")
        compare(store.whatsWrong.buttonWords, "")
    }

    // ---- what was typed, and a sign-in that comes back ----

    SignalSpy { id: forgetSpy; signalName: "forgetTyped" }

    function test_a_sign_out_and_a_change_of_profile_forget_what_was_typed() {
        forgetSpy.clear()
        forgetSpy.target = store
        open(client.ids.localChannels, { surface: localChannels(false) })
        client.selectProfile("profile-2", "")
        client.profileSelectAnswers("token-2", "owner")
        turns()
        compare(forgetSpy.count, 1)
        client.signOut()
        turns()
        compare(forgetSpy.count, 2)
        compare(signedOutSpy.count, 1)
    }

    function test_a_sign_in_that_comes_back_starts_anew() {
        store.extensionId = client.ids.qbittorrent
        store.active = true
        client.refuseNotOwner("controlSurface", client.ids.qbittorrent)
        client.refuseNotOwner("secrets")
        client.refuseNotOwner("status")
        client.refuseNotOwner("catalog")
        turns()
        compare(store.phase, "refusedOwner")
        client.signOut()
        turns()
        client.forget()
        // The owner signs in on the same server; the page was kept.
        client.authToken = "token-2"
        compare(store.phase, "loading")
        compare(count("controlSurface"), 1)
        compare(count("status"), 1)
        client.surfaceArrives(qbSurface(), client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        compare(store.name, "Torrent downloader")
    }
}
