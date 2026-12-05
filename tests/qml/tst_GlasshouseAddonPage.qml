import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// One add-on's page and a set's page, put together and pushed on a real stack, running on their
// real stores and words and on the stand-in client. Each test builds the page in a window and
// looks at what is really there: its words, its place, its size, which object it is.
//
// The page shows only its own add-on although the client keeps one page slot for every add-on;
// every kind of the server's sections, settings, rows, buttons and notices becomes its own part;
// an answer that changes one row keeps every other row's object; "What's wrong" comes first; a
// refused save is said on its own row with "Try again"; one save or button at a time; a switch
// moves only once the server took it; a button that needs keys asks only for the missing ones; an
// account connected in the browser is waited for, with "Cancel"; a set's parts and extras; the
// saved keys; More; a removal pops the page only when it is on top; the refusal panels; the
// details; one column in a narrow window; the stores told of sight.
TestCase {
    id: testCase
    name: "GlasshouseAddonPage"
    when: windowShown

    // 1440 wide less the sidebar: the page's own width in the frame.
    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client and a real stack holding a stand-in for the list of add-ons. The page and the
    // stand-ins for the other pages it opens are made here so that they find the client.
    Component {
        id: rigMaker
        Item {
            id: rigRoot
            anchors.fill: parent
            property alias client: apiClient
            property alias stack: stack
            property Component pageMaker: Component { Addons.AddonPage {} }
            property Component otherMaker: Component { Item { objectName: "otherStandIn" } }
            property var opened: []

            Support.AddonsClient { id: apiClient }
            StackView {
                id: stack
                anchors.fill: parent
                initialItem: Item { objectName: "listStandIn" }
            }
        }
    }

    property var rig: null
    property var client: null
    property var page: null

    function init() {
        testWindow.width = 1208
        testWindow.height = 848
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        page = null
    }
    function cleanup() {
        page = null
        client = null
        rig = null
    }

    // ---- the server's pages, as it sends them (trimmed) ----

    readonly property string qbCopy: "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b"
    readonly property string nzbCopy: "85c34e30-3706-5dbf-a02c-006a77768752"
    readonly property string prowlarrCopy: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb"

    function field(id, label, type, value, extra) {
        var made = { id: id, label: label, description: "", fieldType: type, value: value, required: false,
                     readonly: false, secret: false, options: [] }
        for (var key in extra) {
            made[key] = extra[key]
        }
        return made
    }
    function torrentRow(id, title, subtitle, details, first) {
        return { id: id, title: title, subtitle: subtitle, details: details,
                 actions: [{ id: first === "Resume" ? "resume_item" : "pause_item", label: first, kind: "secondary", params: { itemId: id } },
                           { id: "recheck_item", label: "Recheck", kind: "secondary", params: { itemId: id } },
                           { id: "remove_item", label: "Remove", kind: "danger", params: { itemId: id },
                             confirmText: "Remove " + title + " from qBittorrent?" }] }
    }
    function metric(id, label, value) { return { id: id, label: label, value: value } }
    function shown(id, label, value) { return field(id, label, "text", value, { readonly: true }) }
    function uiLink(copy, name) {
        return { id: "manualSetup", title: "Open web UI",
                 description: "Use the native downloader UI for queue inspection or advanced service options Elixir does not manage yet.",
                 fields: [], entities: [],
                 actions: [{ id: "open_service_ui", label: "Open " + name + " UI", kind: "secondary",
                             openUrl: "/api/v1/extensions/instances/" + copy + "/ui/start" }] }
    }
    function defaults(value) {
        return { id: "defaults", title: "Downloader defaults", description: "This shared profile seeds Elixir-managed downloaders.",
                 policy: { mode: "seeded", label: "Seeded", description: "Elixir applies this profile on bootstrap." },
                 fields: [field("downloaderProfile", "Performance profile", "select", value || "balanced",
                                { description: "Balanced is safer by default. Aggressive prioritizes throughput.", required: true,
                                  options: [{ value: "balanced", label: "Balanced" }, { value: "aggressive", label: "Aggressive" }] })],
                 entities: [], actions: [] }
    }
    function torrentSurface(firstSubtitle) {
        return {
            extensionId: client.ids.qbittorrent, name: "Torrent downloader", version: "1.0.0", kind: "module",
            trustLevel: "community", enabled: true, instanceId: qbCopy, instanceName: "default",
            status: { health: "healthy", summary: "Ready", details: ["1 instance configured and working normally."],
                      telemetry: { metrics: [metric("status", "Status", "connected"), metric("downloadRate", "Download rate", "15.1 MiB/s"),
                                             metric("uploadRate", "Upload rate", "256 KiB/s"), metric("activeItems", "Active items", "4"),
                                             metric("queuedItems", "Queued items", "0"), metric("errorItems", "Issues", "0")] } },
            sections: [
                defaults(),
                { id: "queue", title: "Queue", description: "Live torrent activity from qBittorrent.",
                  policy: { mode: "observed", label: "Observed", description: "Queue state is live-read from qBittorrent." },
                  fields: [],
                  entities: [torrentRow("e1", "Ember.Street.S01E05.1080p.WEB.x264-STANDIN", firstSubtitle || "Downloading · 18%",
                                        ["Category: tv", "Size: 2.1 GiB", "Remaining: 1.7 GiB", "Down 4.4 MiB/s", "ETA: 14m"], "Pause"),
                             torrentRow("e2", "Iron.Meadow.2017.1080p.WEB.x264-STANDIN", "Stalled download · 37%",
                                        ["Category: movies", "Size: 5.9 GiB", "Remaining: 3.7 GiB"], "Pause"),
                             torrentRow("e3", "Saltwater.Kings.S01.1080p.WEB.x264-STANDIN", "Downloading · 62%",
                                        ["Category: tv", "Size: 14.7 GiB"], "Pause"),
                             torrentRow("e4", "Small.Hours.2021.1080p.WEB.x264-STANDIN", "Stalled upload · 100%",
                                        ["Category: movies", "Size: 6.3 GiB"], "Pause"),
                             torrentRow("e5", "Nine.Rivers.2018.1080p.WEB.x264-STANDIN", "Paused upload · 100%",
                                        ["Category: movies", "Size: 7.4 GiB"], "Resume")],
                  actions: [{ id: "pause_all", label: "Pause all", kind: "secondary" }, { id: "resume_all", label: "Resume all", kind: "secondary" }] },
                uiLink(qbCopy, "qBittorrent"),
                { id: "service", title: "Service", description: "Live status from the managed service.",
                  fields: [shown("implementation", "Implementation", "qbittorrent"), shown("healthState", "Health", "healthy")],
                  entities: [], actions: [] },
                { id: "overview", title: "Overview", description: "High-level status for this extension.",
                  fields: [shown("version", "Version", "1.0.0"), shown("instanceCount", "Instances", "1")], entities: [], actions: [] }
            ],
            actions: [{ id: "test_connection", label: "Test connection", kind: "primary" }]
        }
    }
    function usenetSurface() {
        return {
            extensionId: client.ids.nzbget, name: "Usenet downloader", version: "1.0.0", kind: "module", trustLevel: "community",
            enabled: true, instanceId: nzbCopy, instanceName: "default",
            status: { health: "action_required", summary: "Not configured",
                      details: ["Optional. Add a Usenet provider to download from Usenet."],
                      telemetry: { metrics: [metric("status", "Status", "idle"), metric("activeItems", "Active items", "0")] } },
            sections: [
                defaults(),
                { id: "servers", title: "Servers", description: "Configure one or more Usenet providers here.", fields: [], entities: [],
                  actions: [{ id: "add_server", label: "Add provider", kind: "info",
                              params: { promptTitle: "Add NZBGet provider",
                                        promptFields: [field("host", "Host", "text", "", { required: true }),
                                                       field("password", "Password", "password", "", { secret: true, required: true })] } }] },
                { id: "queue", title: "Queue", description: "Live Usenet queue activity from NZBGet.", fields: [], entities: [],
                  actions: [{ id: "pause_all", label: "Pause downloads", kind: "secondary" },
                            { id: "resume_all", label: "Resume downloads", kind: "secondary" }] },
                uiLink(nzbCopy, "NZBGet"),
                { id: "overview", title: "Overview", description: "", fields: [shown("version", "Version", "1.0.0")], entities: [], actions: [] }
            ],
            actions: [{ id: "test_connection", label: "Test connection", kind: "primary" }]
        }
    }
    // Every kind a section can hold, on one page.
    function allKinds() {
        var surface = torrentSurface()
        surface.sections.splice(1, 0,
            { id: "connection", title: "Connection", description: "Where it is.",
              notices: [{ severity: "warning", code: "port_closed", title: "The port is closed",
                          message: "Nothing can reach it from outside.",
                          action: { id: "open_port", label: "Open port", kind: "secondary" } }],
              fields: [field("host", "Host", "text", "qbittorrent.local", { description: "The name of its computer.", required: true }),
                       field("port", "Port", "number", 8080),
                       field("webPassword", "Web password", "password", "saved", { secret: true }),
                       field("mode", "Mode", "select", "fast", { readonly: true,
                             options: [{ value: "fast", label: "Fast" }, { value: "safe", label: "Safe" }] }),
                       field("sharing", "Share when done", "toggle", false, { description: "Keep sharing after a download." })],
              entities: [],
              actions: [{ id: "restart", label: "Restart", kind: "secondary" }] },
            { id: "servers", title: "Servers", description: "", fields: [], entities: [], actions: [] },
            { id: "liveAccount", title: "Account", description: "",
              fields: [field("accountEmail", "Account email", "text", "sam@example.test", { required: true }),
                       field("accountToken", "Account token", "password", "saved", { secret: true, required: true })],
              entities: [], actions: [] })
        return surface
    }
    function surfaceWith(surface, sectionId, fieldId, value) {
        for (var s = 0; s < surface.sections.length; ++s) {
            if (surface.sections[s].id !== sectionId) {
                continue
            }
            for (var f = 0; f < surface.sections[s].fields.length; ++f) {
                if (surface.sections[s].fields[f].id === fieldId) {
                    surface.sections[s].fields[f].value = value
                }
            }
        }
        return surface
    }
    function arrSurface() {
        return { extensionId: client.ids.arrStack, name: "Arr Stack", version: "1.2.0", kind: "module", trustLevel: "community",
                 enabled: true, status: { health: "healthy", summary: "Ready", details: ["This stack is set up and ready to use."] },
                 sections: [{ id: "overview", title: "Overview", description: "", fields: [shown("version", "Version", "1.2.0")],
                              entities: [], actions: [] }],
                 actions: [{ id: "create_default_instance", label: "Create default instance", kind: "primary" }] }
    }
    // The sample catalogue, with the set's own set-up naming what it runs, and the extra installed
    // and off.
    function arrCatalog() {
        var catalog = client.sampleCatalog()
        for (var i = 0; i < catalog.installed.length; ++i) {
            if (catalog.installed[i].extension_id === client.ids.setupPart) {
                catalog.installed[i].manifest_json.execution = { instances: [
                    { extension_id: client.ids.qbittorrent }, { extension_id: client.ids.nzbget },
                    { extension_id: client.ids.prowlarr }, { extension_id: client.ids.radarr }, { extension_id: client.ids.sonarr }] }
            }
        }
        catalog.installed.push({ extension_id: client.ids.nzbgeek, name: "NZBGeek", version: "1.2.0", kind: "connector",
                                 publisher_name: "Elixir Community", trust_level: "community", enabled: false,
                                 installed_at: "2026-10-30T10:00:00Z", manifest_json: { description: "NZBGeek for Prowlarr", provides: [] } })
        return catalog
    }
    function statusWith(id, changes) {
        var answer = client.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            if (answer.items[i].extensionId === id) {
                for (var key in changes) {
                    answer.items[i][key] = changes[key]
                }
            }
        }
        return answer
    }

    // ---- driving ----

    function turns() {
        for (var i = 0; i < 12; ++i) {
            if (client.turn() === 0) {
                break
            }
        }
    }
    function count(kind) {
        return client.requests.filter(function(one) { return one.kind === kind }).length
    }
    function outOf(kind) {
        return client.newestOut(function(one) { return one.kind === kind })
    }
    // Pushes the page for `id` on the stack and answers its first read.
    function open(id, surface, status, catalog, secrets) {
        page = rig.stack.push(rig.pageMaker, { stackView: rig.stack, extensionId: id }, StackView.Immediate)
        verify(page !== null, "the page was pushed")
        compare(page.objectName, "extensionControlView")
        answerLoad(id, surface, status, catalog, secrets)
        return page
    }
    function answerLoad(id, surface, status, catalog, secrets) {
        client.surfaceArrives(surface || client.sampleSurface(id), id)
        client.secretsArrive(secrets || client.sampleSecrets())
        client.statusArrives(status || client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(catalog || client.sampleCatalog())
        }
        turns()
        compare(page.store.phase, "ready")
        waitForRendering(page)
    }
    function named(within, name) {
        var found = findChild(within, name)
        verify(found !== null, "an item named " + name)
        return found
    }
    function seen(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
            }
            if (at === testWindow.contentItem) {
                break
            }
        }
        return true
    }
    function seenNamed(within, name) {
        var found = findChild(within, name)
        return found !== null && seen(found)
    }
    function textOf(item) {
        var label = findChild(item, "actionLineText")
        return label !== null ? label.text : String(item.text)
    }
    function wordsShown(within) {
        var out = []
        function walk(item) {
            if (!item.visible || item.opacity === 0) return
            if (item.text !== undefined && typeof item.text === "string" && item.font !== undefined && item.text !== ""
                    && item.echoMode === undefined) {
                out.push(item.text)
            }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(within)
        return out
    }
    function below(item, name) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (at.objectName === name) {
                return true
            }
        }
        return false
    }
    function inPage(item) {
        return item.mapToItem(page, 0, 0)
    }
    function type(letters) {
        for (var i = 0; i < letters.length; ++i) {
            keyClick(letters.charAt(i))
        }
    }
    function inputOf(field) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item !== field && item.cursorPosition !== undefined && item.echoMode !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(field)
        verify(found !== null, "the field's text input")
        return found
    }
    function press(item) {
        verify(seen(item), (item.objectName || "the control") + " is in sight")
        waitForRendering(item)
        if (page !== null && typeof page.reveal === "function") {
            var scroller = findChild(page, "addonScroller")
            var was = scroller !== null ? scroller.contentY : 0
            page.reveal(item)
            if (scroller !== null && scroller.contentY !== was) {
                waitForRendering(item)
            }
        }
        mouseClick(item)
    }
    // The other reads of a load, answered, after its page's read was answered some other way.
    function answerTheRest() {
        if (outOf("secrets") !== null) client.secretsArrive(client.sampleSecrets())
        if (outOf("status") !== null) client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) client.catalogArrives(client.sampleCatalog())
        turns()
    }
    // What the client reads by itself after a removal, answered.
    function answerRemovalReads() {
        client.catalogArrives(client.sampleCatalog())
        client.instancesArrive(client.sampleInstances())
        client.statusArrives(client.sampleStatus())
        turns()
    }
    // The page itself, or its scroller, holds the keyboard: no control of it does.
    function keyboardOnThePage() {
        var at = testWindow.activeFocusItem
        return at !== null && (at === page || at === findChild(page, "addonScroller"))
    }
    function menuItems() {
        return named(page, "addonMore").items.map(function(one) { return one.id })
    }

    // ---- the one shared slot ----

    // The client keeps one page slot for every add-on: another page's answer arriving in it shows
    // nothing on this page.
    function test_shows_nothing_of_another_addon() {
        open(client.ids.qbittorrent, torrentSurface())
        compare(named(page, "addonHeaderName").text, "Torrent downloader")
        verify(seenNamed(page, "addonSection:queue"))
        client.fetchExtensionControlSurface(client.ids.nzbget)
        client.surfaceArrives(usenetSurface(), client.ids.nzbget)
        turns()
        waitForRendering(page)
        compare(client.extensionControlSurface.extensionId, client.ids.nzbget, "the slot holds the other add-on")
        compare(named(page, "addonHeaderName").text, "Torrent downloader")
        verify(!seenNamed(page, "addonSection:servers"))
        verify(seenNamed(page, "addonSection:queue"))
        var words = wordsShown(page).join(" | ")
        compare(words.indexOf("Usenet"), -1)
        compare(words.indexOf("NZBGet"), -1)
        verify(words.indexOf("Open qBittorrent UI") >= 0)
    }

    // ---- every kind becomes its part ----

    function test_each_kind_becomes_its_part_data() {
        return [
            { tag: "switch", name: "addonToggle:sharing", within: "addonSection:connection", has: "checked" },
            { tag: "choice", name: "addonSelect:downloaderProfile", within: "addonSection:defaults", has: "options" },
            { tag: "words", name: "extensionControlFieldEditor_host", within: "addonField:host", has: "fieldH", text: "qbittorrent.local" },
            { tag: "number", name: "extensionControlFieldEditor_port", within: "addonField:port", has: "fieldH", text: "8080" },
            { tag: "save", name: "extensionControlFieldSaveButton_host", within: "addonField:host", has: "variant", text: "Save" },
            { tag: "secret value", name: "addonFieldValue:webPassword", within: "addonField:webPassword", text: "Saved" },
            { tag: "secret button", name: "addonFieldReplace:webPassword", within: "addonField:webPassword", has: "variant", text: "Replace…" },
            { tag: "read-only", name: "addonFieldValue:mode", within: "addonField:mode", text: "Fast" },
            { tag: "notice", name: "addonNotice:connection:port_closed", within: "addonSection:connection", has: "severity" },
            { tag: "notice button", name: "addonNoticeAction:connection:port_closed", within: "addonNotice:connection:port_closed", has: "variant", text: "Open port" },
            { tag: "row", name: "addonEntity:queue:e1", within: "addonSection:queue", has: "lead" },
            { tag: "row button", name: "addonEntityAction:queue:e1", within: "addonEntity:queue:e1", has: "variant", text: "Pause" },
            { tag: "row more", name: "addonEntityMore:queue:e1", within: "addonEntity:queue:e1", has: "items" },
            { tag: "section button", name: "addonSectionAction:connection:restart", within: "addonSection:connection", has: "variant", text: "Restart", variant: "quiet" },
            { tag: "empty", name: "addonSectionEmpty:servers", within: "addonSection:servers", has: "form" },
            { tag: "value", name: "addonValue:downloadRate", within: "addonRightNow", has: "label" },
            { tag: "link", name: "addonRightAction:manualSetup:open_service_ui", within: "addonSection:manualSetup", has: "variant", text: "Open qBittorrent UI" },
            { tag: "account field", name: "addonAccountField:accountEmail", within: "addonSection:liveAccount", has: "fieldH", text: "sam@example.test" },
            { tag: "account key", name: "addonAccountField:accountToken", within: "addonSection:liveAccount", has: "revealable", text: "" },
            { tag: "account button", name: "extensionControlAccountSaveButton", within: "addonSection:liveAccount", has: "variant", text: "Update account" },
            { tag: "header button", name: "addonHeaderAction:test_connection", within: "addonHeader", has: "variant", text: "Test connection", variant: "secondary" }
        ]
    }
    function test_each_kind_becomes_its_part(data) {
        open(client.ids.qbittorrent, allKinds())
        var part = named(page, data.name)
        verify(seen(part), data.name + " is in sight")
        verify(below(part, data.within), data.name + " is inside " + data.within)
        if (data.has !== undefined) {
            verify(part[data.has] !== undefined, data.name + " is the kit's part with " + data.has)
        }
        if (data.text !== undefined) {
            compare(String(part.text), data.text)
        }
        if (data.variant !== undefined) {
            compare(part.variant, data.variant)
        }
    }

    // The sections about its inner workings go into the details, a section of links alone to the
    // right, the rest to the left in the server's order; descriptions are not drawn.
    function test_sections_go_where_they_belong() {
        open(client.ids.qbittorrent, torrentSurface())
        verify(findChild(page, "addonSection:service") === null)
        verify(findChild(page, "addonSection:overview") === null)
        var defaults = named(page, "addonSection:defaults"), queue = named(page, "addonSection:queue")
        var link = named(page, "addonSection:manualSetup"), now = named(page, "addonRightNow")
        verify(inPage(defaults).y < inPage(queue).y)
        compare(inPage(defaults).x, 32)
        compare(inPage(defaults).y, 124)
        compare(defaults.width, 744)
        compare(inPage(now).x, 32 + 768)
        compare(now.width, 1144 - 768)
        verify(inPage(now).y < inPage(link).y)
        compare(inPage(link).x, 32 + 768)
        compare(inPage(named(page, "addonHeader")).y, 24)
        compare(named(page, "addonEntity:queue:e1").height, 58)
        var words = wordsShown(page).join(" | ")
        compare(words.indexOf("Live torrent activity"), -1, "a section's description is not drawn")
        verify(words.indexOf("Changes are saved as you make them.") >= 0)
        compare(named(page, "addonSection:queue").countWords, "5")
        // Five rows, "Pause" and More; six values on the right.
        for (var i = 1; i <= 5; ++i) {
            verify(seenNamed(page, "addonEntity:queue:e" + i))
        }
        compare(named(page, "addonEntityAction:queue:e5").text, "Resume")
        compare(page.store.metrics.count, 6)
        compare(named(named(page, "addonValue:downloadRate"), "valueRowValue").text, "15.1 MiB/s")
    }

    // ---- rows keep their objects ----

    function test_rows_keep_their_object_when_one_changes() {
        open(client.ids.qbittorrent, allKinds())
        var rows = []
        for (var i = 1; i <= 5; ++i) {
            rows.push(named(page, "addonEntity:queue:e" + i))
        }
        var section = named(page, "addonSection:queue")
        var hostRow = named(page, "addonField:host"), notice = named(page, "addonNotice:connection:port_closed")
        var toggle = named(page, "addonToggle:sharing"), header = named(page, "addonHeaderAction:test_connection")
        var editor = named(page, "extensionControlFieldEditor_host")
        press(editor)
        keyClick(Qt.Key_End)
        type("2")
        compare(editor.text, "qbittorrent.local2")
        // Another read of the page brings one row's new words.
        page.store.load()
        var changed = allKinds()
        changed.sections[4].entities[0].subtitle = "Downloading · 19%"
        verify(changed.sections[4].id === "queue")
        client.surfaceArrives(changed, client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        turns()
        waitForRendering(page)
        compare(named(named(page, "addonEntity:queue:e1"), "entityRowLead").text, "Downloading · 19%")
        for (var r = 0; r < 5; ++r) {
            verify(named(page, "addonEntity:queue:e" + (r + 1)) === rows[r], "row " + (r + 1) + " is the same object")
        }
        verify(named(page, "addonSection:queue") === section)
        verify(named(page, "addonField:host") === hostRow)
        verify(named(page, "addonNotice:connection:port_closed") === notice)
        verify(named(page, "addonToggle:sharing") === toggle)
        verify(named(page, "addonHeaderAction:test_connection") === header)
        compare(editor.text, "qbittorrent.local2", "the typed words stay")
        verify(inputOf(editor).activeFocus, "the keyboard stays in the field")
    }

    // A button of the head keeps its object, and its press under way, through a status answer.
    function test_header_button_keeps_its_press_through_an_answer() {
        open(client.ids.qbittorrent, torrentSurface())
        var button = named(page, "addonHeaderAction:test_connection")
        press(button)
        compare(count("action"), 1)
        verify(button.busy)
        client.fetchExtensionStatusSummary()
        client.statusArrives(statusWith(client.ids.qbittorrent, { description: "Still fine." }))
        turns()
        verify(named(page, "addonHeaderAction:test_connection") === button, "the same button")
        verify(button.busy, "still busy")
        client.actionAnswers({ success: true, message: "qBittorrent is reachable.", controlSurface: torrentSurface() })
        turns()
        verify(!button.busy)
        compare(named(page, "addonHeaderLine").said, "qBittorrent is reachable.")
    }

    // ---- "What's wrong" ----

    function test_whats_wrong_comes_first_when_the_addon_needs_the_person() {
        open(client.ids.nzbget, usenetSurface())
        var wrong = named(page, "addonWhatsWrong")
        verify(seen(wrong))
        compare(wrong.tone, "calm")
        var words = wordsShown(wrong)
        verify(words.indexOf("What's wrong") >= 0)
        verify(words.indexOf("Add a Usenet server to download from Usenet.") >= 0)
        verify(words.indexOf("This is optional. You will need its address, your user name and your password.") >= 0)
        var button = named(wrong, "addonWhatsWrongAction")
        compare(button.text, "Add a server…")
        compare(button.variant, "primary")
        verify(inPage(wrong).y < inPage(named(page, "addonSection:servers")).y, "it comes first")
        compare(inPage(wrong).y, 124)
        compare(named(page, "addonSectionEmpty:servers").title, "No servers yet.")
        verify(findChild(page, "addonSectionAction:servers:add_server") === null, "the button is not drawn twice")
        compare(wordsShown(page).filter(function(one) { return one === "Add provider" || one === "Add a server…" }).length, 1)
        compare(named(page, "addonSectionEmpty:queue").title, "Nothing in the queue.")
        // At opening the page holds the keyboard and nothing is ringed; one Tab reaches its button.
        tryVerify(keyboardOnThePage, 1000, "the page holds the keyboard at opening")
        verify(!button.activeFocus, "no button holds the keyboard at opening")
        keyClick(Qt.Key_Tab)
        verify(button.activeFocus, "one Tab reaches its button")
        // Its one button runs the server's action: here the sheet for the values it needs.
        press(button)
        tryVerify(function() { return page.promptSheet !== null && page.promptSheet.opened })
        compare(page.promptSheet.title, "Add NZBGet provider")
        page.promptSheet.close()
    }
    function test_whats_wrong_not_shown_when_ready() {
        open(client.ids.qbittorrent, torrentSurface())
        verify(!seenNamed(page, "addonWhatsWrong"))
        compare(inPage(named(page, "addonSection:defaults")).y, 124)
        var first = named(page, "addonHeaderAction:test_connection")
        tryVerify(keyboardOnThePage, 1000, "the page holds the keyboard at opening")
        verify(!first.activeFocus, "no button holds the keyboard at opening")
        keyClick(Qt.Key_Tab)
        verify(first.activeFocus, "one Tab reaches the header's first button")
    }
    // Up and Down scroll the page at once, with nothing ringed; coming back from a page above it
    // rings nothing either, though a button held the keyboard when the page was left.
    function test_the_keyboard_at_opening_and_on_coming_back() {
        open(client.ids.qbittorrent, allKinds())
        tryVerify(keyboardOnThePage, 1000, "the page holds the keyboard at opening")
        var scroller = named(page, "addonScroller")
        verify(scroller.contentHeight > scroller.height, "the page is taller than the window")
        keyClick(Qt.Key_Down)
        verify(scroller.contentY > 0, "Down scrolls the page")
        keyClick(Qt.Key_Up)
        compare(scroller.contentY, 0, "Up scrolls it back")
        verify(keyboardOnThePage(), "the page still holds the keyboard")
        keyClick(Qt.Key_Tab)
        var first = named(page, "addonHeaderAction:test_connection")
        verify(first.activeFocus)
        var above = rig.stack.push(rig.otherMaker, {}, StackView.Immediate)
        above.forceActiveFocus()
        rig.stack.pop(StackView.Immediate)
        answerTheRest()
        if (outOf("controlSurface") !== null) client.surfaceArrives(torrentSurface(), client.ids.qbittorrent)
        turns()
        wait(0)
        tryVerify(keyboardOnThePage, 1000, "the page holds the keyboard on coming back")
        verify(!first.activeFocus, "no button is ringed on coming back")
        // The same when the page above took nothing (the pointer was used there).
        keyClick(Qt.Key_Tab)
        verify(first.activeFocus)
        rig.stack.push(rig.otherMaker, {}, StackView.Immediate)
        rig.stack.pop(StackView.Immediate)
        answerTheRest()
        if (outOf("controlSurface") !== null) client.surfaceArrives(torrentSurface(), client.ids.qbittorrent)
        turns()
        wait(0)
        tryVerify(keyboardOnThePage, 1000, "the page holds the keyboard on coming back from a page that took nothing")
        verify(!first.activeFocus, "no button is ringed on coming back from a page that took nothing")
    }

    // ---- a refused save ----

    function test_refused_save_for_a_store_addon_is_said_on_its_row() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        var choice = named(page, "addonSelect:guideDays")
        choice.picked(7)
        var sent = client.lastRequest("saveSettings")
        verify(sent.path.indexOf("elx%3A") >= 0, "the id goes encoded")
        compare(JSON.stringify(sent.body), JSON.stringify({ values: { guideDays: 7 } }))
        client.saveFails("guide days must be one of 1, 3, 7", undefined, { status: 400, code: "bad_request" })
        turns()
        waitForRendering(page)
        var row = named(page, "addonField:guideDays")
        verify(row.problem.indexOf("Could not save.") === 0)
        compare(choice.value, 3, "the old value stays")
        compare(named(page, "addonField:showEndedEvents").problem, "", "no other row says it")
        verify(String(named(page, "addonHeaderLine").said) === "")
        // "Try again" on that row sends the same save again.
        verify(seen(named(row, "rowProblemText")))
        press(named(row, "rowTryAgain"))
        compare(count("saveSettings"), 2)
        compare(JSON.stringify(client.lastRequest("saveSettings").body), JSON.stringify({ values: { guideDays: 7 } }))
        compare(client.lastRequest("saveSettings").path, sent.path)
    }

    // ---- one write at a time ----

    function test_one_write_at_a_time() {
        open(client.ids.qbittorrent, allKinds())
        var others = ["addonSelect:downloaderProfile", "addonEntityAction:queue:e1", "addonHeaderAction:test_connection",
                      "addonSectionAction:connection:restart", "addonSectionAction:queue:pause_all",
                      "addonNoticeAction:connection:port_closed", "addonFieldReplace:webPassword"]
        others.forEach(function(name) { verify(named(page, name).enabled, name + " is live at first") })
        press(named(page, "addonToggle:sharing"))
        compare(count("saveSettings"), 1)
        verify(page.store.writing)
        waitForRendering(page)
        others.forEach(function(name) { verify(!named(page, name).enabled, name + " waits while a save is out") })
        // Pressed anyway, nothing goes.
        named(page, "addonHeaderAction:test_connection").clicked()
        compare(count("action"), 0)
        client.settingsSaved(surfaceWith(allKinds(), "connection", "sharing", true))
        turns()
        others.forEach(function(name) { verify(named(page, name).enabled, name + " is live again") })
    }

    // ---- a switch moves only once the server took it ----

    function test_switch_shows_the_new_value_only_once_taken() {
        open(client.ids.qbittorrent, allKinds())
        var toggle = named(page, "addonToggle:sharing")
        verify(!toggle.checked)
        press(toggle)
        verify(!toggle.checked, "the old value while the save is out")
        verify(toggle.busy)
        client.settingsSaved(surfaceWith(allKinds(), "connection", "sharing", true))
        turns()
        verify(toggle.checked, "the new value once taken")
        verify(!toggle.busy)
        compare(count("status"), 2, "the status is read once after the save")
        press(toggle)
        client.saveFails("cannot change it now", undefined, { status: 500 })
        turns()
        verify(toggle.checked, "a refusal leaves the old value")
        verify(named(page, "addonField:sharing").problem.indexOf("Could not save.") === 0)
    }

    // ---- keys a button needs ----

    function prowlarrSurface() {
        return { extensionId: client.ids.prowlarr, name: "Prowlarr", version: "1.2.0", kind: "module", trustLevel: "community",
                 enabled: true, instanceId: prowlarrCopy, instanceName: "default",
                 status: { health: "healthy", summary: "Ready", details: [] },
                 sections: [{ id: "addConnector", title: "Add connector", description: "", fields: [],
                              entities: [{ id: "nzbgeek", title: "NZBGeek", subtitle: "Not added", details: ["Usenet"],
                                           actions: [{ id: "add_nzbgeek", label: "Add NZBGeek", kind: "secondary",
                                                       secretKeys: ["api_key", "indexer.nzbgeek.api_key"],
                                                       requiredFields: ["api_key", "api_key"],
                                                       secretScopeInstanceId: prowlarrCopy }] }],
                              actions: [] }],
                 actions: [] }
    }
    function test_button_that_needs_keys_asks_only_the_missing_then_runs() {
        open(client.ids.prowlarr, prowlarrSurface())
        press(named(page, "addonEntityAction:addConnector:nzbgeek"))
        tryVerify(function() { return page.keySheet !== null && page.keySheet.opened })
        var sheet = page.keySheet
        compare(sheet.title, "Add NZBGeek")
        compare(sheet.keys.length, 1, "only the key not saved yet")
        compare(sheet.keys[0], "indexer.nzbgeek.api_key")
        compare(count("action"), 0)
        var field = findChild(sheet.contentItem, "keySheetField:indexer.nzbgeek.api_key")
        verify(field !== null)
        field.takeFocus()
        type("geek-key-1")
        sheet.save()
        compare(field.text, "", "emptied at the press")
        compare(count("createSecret"), 1)
        compare(client.lastRequest("createSecret").secretKey, "indexer.nzbgeek.api_key")
        compare(count("action"), 0, "the button waits for its key")
        client.secretCreated()
        var held = client.sampleSecrets()
        held.push({ secretId: "new-key", scope: "instance", scopeId: prowlarrCopy, key: "indexer.nzbgeek.api_key",
                    createdAt: "2026-11-30T12:00:00Z", rotatable: true })
        client.secretsArrive(held)
        turns()
        compare(count("action"), 1, "the button ran once its key was stored")
        compare(client.lastRequest("action").actionId, "add_nzbgeek")
        tryVerify(function() { return !sheet.visible })
        verify(JSON.stringify(client.requests).indexOf("geek-key-1") < 0)
    }

    // ---- an account connected in the browser ----

    function test_account_connected_in_the_browser_is_waited_for() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        var opened = []
        page.store.openExternally = function(address) { opened.push(address) }
        press(named(page, "addonSectionAction:liveAccount:start_live_account_setup"))
        compare(count("accountSetup"), 1)
        client.accountSetupStarts({ setupId: "s-1", configureUrl: "https://accounts.example.test/connect?one=time" })
        turns()
        waitForRendering(page)
        compare(opened.length, 1)
        verify(!named(page, "addonSectionAction:liveAccount:start_live_account_setup").enabled, "not live while it waits")
        var wait = named(page, "addonSetupWait")
        verify(seen(wait))
        compare(wait.said, "Finish connecting in your browser.")
        var cancel = named(page, "addonSetupCancel")
        verify(seen(cancel))
        compare(cancel.text, "Cancel")
        page.store.setupTimer.triggered()
        compare(count("accountSetupCheck"), 1)
        client.accountSetupChecked({ status: "pending", completed: false })
        turns()
        verify(seen(named(page, "addonSetupWait")))
        press(named(page, "addonSetupCancel"))
        verify(!seenNamed(page, "addonSetupWait"))
        page.store.setupTimer.triggered()
        compare(count("accountSetupCheck"), 1, "nothing more is asked")
        // Again, until the server says the set-up ran out.
        press(named(page, "addonSectionAction:liveAccount:start_live_account_setup"))
        client.accountSetupStarts({ setupId: "s-2", configureUrl: "https://accounts.example.test/connect" })
        turns()
        page.store.setupTimer.triggered()
        client.accountSetupExpired()
        turns()
        waitForRendering(page)
        compare(named(page, "addonSetupWait").said, "The time to connect ran out. Connect again.")
        verify(!seenNamed(page, "addonSetupCancel"))
    }

    // The account form: its fields, one button, the saved key never shown.
    function test_account_form_saves_what_changed_with_one_button() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        var button = named(page, "extensionControlAccountSaveButton")
        compare(button.text, "Update account")
        verify(!button.enabled, "not live until a field changed")
        var token = named(page, "addonAccountField:accountToken")
        compare(token.placeholder, "Saved — type to replace")
        compare(token.text, "")
        token.takeFocus()
        type("new-token-9")
        verify(button.enabled)
        keyClick(Qt.Key_Return)
        compare(count("saveSettings"), 1)
        compare(Object.keys(client.lastRequest("saveSettings").body.values).join(","), "accountToken")
        compare(token.text, "", "emptied at the press")
        verify(seen(named(page, "extensionControlAccountSaveIndicator")))
        client.settingsSaved(client.sampleSurface(id))
        turns()
        verify(named(page, "extensionControlAccountSaveFeedback").said === "Account details saved.")
        verify(JSON.stringify(client.requests).indexOf("new-token-9") < 0)
    }

    // ---- a set ----

    function openArr(secrets) {
        open(client.ids.arrStack, arrSurface(), client.sampleStatus(), arrCatalog(), secrets)
        if (outOf("catalog") === null && page.store.catalogRow === null) {
            fail("the catalogue was not read")
        }
    }
    function test_set_page_lists_its_parts_and_extras() {
        client.setAddOns({ extensionsInstalled: arrCatalog().installed, extensionsCore: arrCatalog().core_extensions })
        openArr()
        var parts = named(page, "addonParts")
        compare(named(parts, "sectionTitle").text, "Parts of Arr Stack")
        compare(parts.countWords, "3")
        var names = []
        var ids = [client.ids.prowlarr, client.ids.radarr, client.ids.sonarr]
        var ys = []
        ids.forEach(function(one) {
            var row = named(page, "addonPart:" + one)
            verify(seen(row))
            names.push(named(row, "partRowTitle").text)
            compare(named(row, "partRowStatus").text, "Ready")
            compare(named(row, "partRowLine").text, page.text.sentenceOf(statusOf(one)))
            ys.push(inPage(row).y)
        })
        compare(names, ["Prowlarr", "Radarr", "Sonarr"])
        verify(ys[0] < ys[1] && ys[1] < ys[2])
        verify(findChild(page, "addonPart:" + client.ids.setupPart) === null, "its own set-up is not a part")
        compare(named(page, "addonUses").text, "It also uses Torrent downloader and Usenet downloader.")
        var extra = named(page, "addonExtra:" + client.ids.nzbgeek)
        compare(named(extra, "entityRowTitle").text, "NZBGeek")
        compare(named(extra, "entityRowStatus").text, "Not set up")
        compare(named(page, "addonExtraAction:" + client.ids.nzbgeek).text, "Add key")
        verify(inPage(named(page, "addonExtras")).y > inPage(parts).y)
        var about = named(page, "addonAbout")
        var words = wordsShown(about)
        verify(words.indexOf("Elixir Community") >= 0)
        verify(words.indexOf("The add-on store") >= 0)
        verify(words.indexOf("3") >= 0)
        verify(wordsShown(page).indexOf("Each part has its own page. Open one to see what it holds and change its settings.") >= 0)
        // A part opens its own page on the same stack.
        var depth = rig.stack.depth
        press(named(page, "addonPart:" + client.ids.radarr))
        compare(rig.stack.depth, depth + 1)
        compare(rig.stack.currentItem.objectName, "extensionControlView")
        compare(rig.stack.currentItem.extensionId, client.ids.radarr)
        verify(rig.stack.currentItem.stackView === rig.stack)
    }
    function statusOf(id) {
        var items = client.sampleStatus().items
        for (var i = 0; i < items.length; ++i) {
            if (items[i].extensionId === id) return items[i]
        }
        return null
    }
    // A set's part offers no "Turn off" and no "Turn on".
    function test_a_part_has_no_turn_off() {
        open(client.ids.prowlarr, prowlarrSurface())
        var ids = menuItems()
        verify(ids.indexOf("turnOff") < 0 && ids.indexOf("turnOn") < 0)
    }

    function test_save_and_turn_on() {
        openArr()
        press(named(page, "addonExtraAction:" + client.ids.nzbgeek))
        tryVerify(function() { return page.keySheet !== null && page.keySheet.opened })
        var sheet = page.keySheet
        compare(sheet.title, "Add a key for NZBGeek")
        var save = findChild(sheet.contentItem, "keySheetSave") || findChild(sheet, "keySheetSave")
        verify(save !== null)
        compare(save.text, "Save and turn on")
        var field = findChild(sheet.contentItem, "keySheetField:indexer.nzbgeek.api_key")
        field.takeFocus()
        type("nzb-key-2")
        verify(save.enabled, "Save is live once a key is typed")
        press(save)
        compare(save.text, "Saving…")
        compare(count("createSecret"), 1)
        compare(count("enable"), 0)
        compare(count("catalog"), 1, "nothing is read before the key is stored")
        client.secretCreated()
        var held = client.sampleSecrets()
        held.push({ secretId: "nzb-key", scope: "instance", scopeId: prowlarrCopy, key: "indexer.nzbgeek.api_key",
                    createdAt: "2026-11-30T12:00:00Z", rotatable: true })
        client.secretsArrive(held)
        turns()
        compare(count("enable"), 0)
        compare(count("catalog"), 2, "then the catalogue")
        client.catalogArrives(arrCatalog())
        turns()
        compare(count("enable"), 1, "turned on only after the key was stored")
        compare(client.lastRequest("enable").extensionId, client.ids.nzbgeek)
        verify(JSON.stringify(client.requests).indexOf("nzb-key-2") < 0)
    }

    function test_saved_keys_with_replace_and_remove() {
        var held = client.sampleSecrets()
        held.push({ secretId: "nzb-key", scope: "instance", scopeId: prowlarrCopy, key: "indexer.nzbgeek.api_key",
                    createdAt: "2026-11-30T12:00:00Z", rotatable: true })
        openArr(held)
        page.keys.now = new Date(2026, 10, 30, 18, 0, 0)
        waitForRendering(page)
        var group = named(page, "addonKeys")
        verify(seen(group))
        compare(named(group, "sectionTitle").text, "Keys")
        var row = named(page, "addonKey:nzb-key")
        compare(named(row, "entityRowTitle").text, "Key for NZBGeek")
        compare(named(row, "entityRowLine").text, "Added 30 Nov")
        compare(named(row, "entityRowStatus").text, "Saved")
        compare(named(page, "addonKeyReplace:nzb-key").text, "Replace…")
        compare(named(page, "addonKeyRemove:nzb-key").text, "Remove…")
        compare(page.keys.count, 1, "only the extras' keys on a set's page")
        press(named(page, "addonKeyRemove:nzb-key"))
        var question = page.questionSheet
        verify(question !== null)
        tryVerify(function() { return question.opened })
        compare(question.title, "Remove the key for NZBGeek?")
        compare(question.message, "NZBGeek stops working until a new key is added.")
        verify(named(question.contentItem, "confirmCancel").activeFocus, "it starts on Cancel")
        compare(count("deleteSecret"), 0, "nothing before the answer")
        question.accept()
        compare(count("deleteSecret"), 1)
        compare(client.lastRequest("deleteSecret").secretId, "nzb-key")
        client.secretDeleted()
        client.secretsArrive(held)
        turns()
        tryVerify(function() { return !question.visible })
        press(named(page, "addonKeyReplace:nzb-key"))
        tryVerify(function() { return page.keySheet !== null && page.keySheet.opened })
        compare(page.keySheet.title, "Replace the key for NZBGeek")
        var field = findChild(page.keySheet.contentItem, "keySheetField:indexer.nzbgeek.api_key")
        verify(field !== null)
        field.takeFocus()
        type("replaced-3")
        page.keySheet.save()
        compare(count("updateSecret"), 1)
        compare(client.lastRequest("updateSecret").secretId, "nzb-key")
        compare(field.text, "")
    }

    // ---- More ----

    function test_more_offers_what_the_words_allow() {
        open(client.ids.qbittorrent, torrentSurface())
        compare(menuItems(), ["checkAgain", "openOwnPage", "turnOff"])
        var opened = []
        page.store.openExternally = function(address) { opened.push(address) }
        page.pickMore("openOwnPage")
        compare(opened.length, 1)
        verify(opened[0].indexOf("/api/v1/extensions/instances/" + qbCopy + "/ui/start") >= 0)
        page.pickMore("turnOff")
        compare(count("disable"), 1, "Turn off asks no question")
        verify(page.questionSheet === null || !page.questionSheet.opened)
    }
    function test_more_for_a_store_addon_offers_remove() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        compare(menuItems(), ["checkAgain", "remove"])
    }
    function test_more_offers_turn_on_when_off() {
        open(client.ids.qbittorrent, torrentSurface(), statusWith(client.ids.qbittorrent,
             { enabled: false, severity: "disabled", statusCode: "disabled", label: "Disabled",
               description: "This extension is installed but turned off.", primaryAction: "enable", primaryActionLabel: "Enable" }))
        var ids = menuItems()
        verify(ids.indexOf("turnOn") >= 0)
        verify(ids.indexOf("turnOff") < 0)
        compare(named(page, "addonWhatsWrongAction").text, "Turn on")
    }

    // ---- a removal ----

    function test_removal_pops_the_page_when_it_is_on_top() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        compare(rig.stack.depth, 2)
        page.pickMore("remove")
        var question = page.questionSheet
        tryVerify(function() { return question.opened })
        compare(question.title, "Remove Local Channels?")
        question.accept()
        compare(count("storeUninstall"), 1)
        client.storeUninstallAnswers()
        answerRemovalReads()
        tryCompare(rig.stack, "depth", 1)
    }
    function test_removal_under_another_page_pops_nothing() {
        client.setAddOns({ extensionsInstalled: arrCatalog().installed })
        openArr()
        var setPage = page
        page.pickMore("remove")
        tryVerify(function() { return page.questionSheet.opened })
        page.questionSheet.accept()
        tryVerify(function() { return !page.questionSheet.visible })
        compare(count("storeUninstall"), 1)
        press(named(page, "addonPart:" + client.ids.sonarr))
        compare(rig.stack.depth, 3)
        var top = rig.stack.currentItem
        client.storeUninstallAnswers(client.ids.arrStack)
        answerRemovalReads()
        compare(rig.stack.depth, 3)
        verify(rig.stack.currentItem === top)
        compare(setPage.store.phase, "gone")
        compare(named(setPage, "addonGone").text, "This add-on is not on this server any more.")
        // The page left behind says no old status and offers nothing live.
        compare(named(setPage, "addonHeaderStatus").text, "")
        verify(!named(setPage, "addonHeaderStatus").visible, "no status word in the head")
        verify(!named(setPage, "addonExtraAction:" + client.ids.nzbgeek).enabled, "the extra's button is off")
        var part = named(setPage, "addonPart:" + client.ids.radarr)
        verify(!part.opens, "a part's row no longer opens")
        verify(!part.activeFocusOnTab)
        setPage.openPart(client.ids.radarr)
        compare(rig.stack.depth, 3, "nothing is opened from it")
        // "About it" keeps what it last showed, and draws no empty value beside a label.
        compare(named(named(setPage, "addonValue:madeBy"), "valueRowValue").text, "Elixir Community")
        compare(named(named(setPage, "addonValue:parts"), "valueRowValue").text, "3")
    }

    // ---- an add-on that is gone ----

    function statusWithout(id) {
        var answer = client.sampleStatus()
        answer.items = answer.items.filter(function(one) { return one.extensionId !== id })
        return answer
    }

    // The first read finds the add-on gone: the page says so, with nothing to try again.
    function test_a_first_load_that_finds_the_addon_gone_says_so() {
        page = rig.stack.push(rig.pageMaker, { stackView: rig.stack, extensionId: client.ids.qbittorrent }, StackView.Immediate)
        client.surfaceFails("extension not found", undefined, { status: 500 })
        if (outOf("secrets") !== null) client.secretsArrive(client.sampleSecrets())
        if (outOf("status") !== null) client.statusArrives(statusWithout(client.ids.qbittorrent))
        if (outOf("catalog") !== null) client.catalogArrives(client.sampleCatalog())
        turns()
        waitForRendering(page)
        compare(page.store.phase, "failed")
        var failed = named(page, "addonLoadFailed")
        verify(seen(failed))
        compare(wordsShown(failed), ["This add-on is not on this server any more."])
        verify(!seenNamed(page, "addonTryAgain"), "nothing to try again")
    }

    // Removed elsewhere and found at "Check again": the page's read fails, the status no longer
    // lists it. The gone line, no failure line, no "Try again", no old status, nothing live, and
    // no further read.
    function test_an_addon_removed_elsewhere_found_at_check_again() {
        open(client.ids.qbittorrent, allKinds())
        page.pickMore("checkAgain")
        verify(outOf("controlSurface") !== null)
        client.surfaceFails("control surface not found", undefined, { status: 500 })
        if (outOf("secrets") !== null) client.secretsArrive(client.sampleSecrets())
        client.statusArrives(statusWithout(client.ids.qbittorrent))
        turns()
        wait(0)
        waitForRendering(page)
        verify(seenNamed(page, "addonGone"))
        compare(named(page, "addonGone").text, "This add-on is not on this server any more.")
        compare(named(page, "addonHeaderLine").said, "", "no line under the head")
        verify(!seenNamed(named(page, "addonHeader"), "actionLineTryAgain"))
        compare(named(page, "addonHeaderStatus").text, "")
        verify(!named(page, "addonHeaderStatus").visible)
        var off = ["addonHeaderAction:test_connection", "addonSelect:downloaderProfile", "addonEntityAction:queue:e1",
                   "addonSectionAction:connection:restart", "addonSectionAction:queue:pause_all",
                   "addonNoticeAction:connection:port_closed", "addonFieldReplace:webPassword", "addonToggle:sharing",
                   "addonAccountField:accountEmail", "addonAccountField:accountToken",
                   "addonRightAction:manualSetup:open_service_ui"]
        off.forEach(function(name) { verify(!named(page, name).enabled, name + " is off") })
        compare(menuItems(), ["checkAgain"])
        verify(!page.store.workWanted, "no further read")
    }

    // A page with nothing to change whose add-on has gone says only that it has gone.
    function test_a_gone_addon_does_not_say_nothing_to_change() {
        open(client.ids.qbittorrent, client.sampleSurface(client.ids.qbittorrent))
        verify(seenNamed(page, "addonNothingHere"))
        page.pickMore("checkAgain")
        verify(outOf("controlSurface") !== null)
        client.surfaceFails("control surface not found", undefined, { status: 500 })
        if (outOf("secrets") !== null) client.secretsArrive(client.sampleSecrets())
        client.statusArrives(statusWithout(client.ids.qbittorrent))
        turns()
        wait(0)
        waitForRendering(page)
        verify(seenNamed(page, "addonGone"))
        verify(!seenNamed(page, "addonNothingHere"), "nothing more is said under the gone line")
    }

    // A set's page left behind after its removal says nothing of opening a part.
    function test_a_gone_sets_page_says_nothing_of_opening_a_part() {
        client.setAddOns({ extensionsInstalled: arrCatalog().installed })
        openArr()
        var setPage = page
        verify(seenNamed(setPage, "addonPartsNote"), "while the set is there its parts' note shows")
        page.pickMore("remove")
        tryVerify(function() { return page.questionSheet.opened })
        page.questionSheet.accept()
        tryVerify(function() { return !page.questionSheet.visible })
        press(named(page, "addonPart:" + client.ids.sonarr))
        compare(rig.stack.depth, 3)
        client.storeUninstallAnswers(client.ids.arrStack)
        answerRemovalReads()
        compare(setPage.store.phase, "gone")
        rig.stack.pop()
        tryVerify(function() { return rig.stack.currentItem === setPage && !rig.stack.busy })
        waitForRendering(setPage)
        verify(seenNamed(setPage, "addonGone"))
        verify(!seenNamed(setPage, "addonPartsNote"), "no word of opening a part")
    }

    // When the row that held the keyboard goes at its own press, the page takes the keyboard, so
    // Up and Down still scroll it.
    function test_the_page_takes_the_keyboard_when_its_holder_goes() {
        open(client.ids.qbittorrent, torrentSurface())
        var more = named(page, "addonEntityMore:queue:e1")
        named(more, "moreButton").forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryVerify(function() { return page.questionSheet !== null && page.questionSheet.opened })
        page.questionSheet.accept()
        compare(count("action"), 1)
        var without = torrentSurface()
        without.sections[1].entities = without.sections[1].entities.filter(function(one) { return one.id !== "e1" })
        client.actionAnswers({ success: true, message: "Removed.", controlSurface: without }, client.ids.qbittorrent)
        turns()
        wait(0)
        turns()
        verify(!page.store.writing)
        tryVerify(function() { return keyboardOnThePage() }, 2000, "the page holds the keyboard")
    }

    // A set whose maker the catalogue does not name: "About it" leaves the row out.
    function test_a_sets_about_draws_no_empty_value() {
        var catalog = arrCatalog()
        for (var i = 0; i < catalog.installed.length; ++i) {
            if (catalog.installed[i].extension_id === client.ids.arrStack) {
                catalog.installed[i].publisher_name = ""
            }
        }
        open(client.ids.arrStack, arrSurface(), client.sampleStatus(), catalog)
        verify(seenNamed(page, "addonAbout"))
        verify(!seenNamed(page, "addonValue:madeBy"), "no maker, no row")
        verify(seenNamed(page, "addonValue:cameFrom"))
        verify(seenNamed(page, "addonValue:parts"))
    }

    // ---- "Check again" on the refusal panel ----

    function test_check_again_on_the_refusal_panel_says_why_it_failed() {
        page = rig.stack.push(rig.pageMaker, { stackView: rig.stack, extensionId: client.ids.qbittorrent }, StackView.Immediate)
        client.refuseOwnerNotTold("controlSurface")
        answerTheRest()
        compare(page.store.phase, "refusedSetUp")
        waitForRendering(page)
        var panel = named(page, "addonsPanel")
        verify(!seenNamed(panel, "addonsPanelFailed"))
        press(named(panel, "addonsPanelButton"))
        client.surfaceFails("Connection refused")
        answerTheRest()
        waitForRendering(page)
        compare(page.store.phase, "refusedSetUp")
        panel = named(page, "addonsPanel")
        verify(seenNamed(panel, "addonsPanelFailed"))
        compare(named(panel, "addonsPanelFailed").text, "Could not check. The server did not answer.")
    }

    // ---- the key sheet before a question ----

    // The key was saved elsewhere while the sheet was open: Save runs the action, whose question
    // is asked with the key sheet closed.
    function test_keys_saved_elsewhere_then_the_question_closes_the_key_sheet() {
        function asking() {
            var surface = prowlarrSurface()
            surface.sections[0].entities[0].actions[0].confirmText = "Add NZBGeek to Prowlarr?"
            return surface
        }
        open(client.ids.prowlarr, asking())
        press(named(page, "addonEntityAction:addConnector:nzbgeek"))
        tryVerify(function() { return page.keySheet !== null && page.keySheet.opened })
        var sheet = page.keySheet
        // Saved elsewhere meanwhile: the page's next read brings it.
        var held = client.sampleSecrets()
        held.push({ secretId: "other-key", scope: "instance", scopeId: prowlarrCopy, key: "indexer.nzbgeek.api_key",
                    createdAt: "2026-11-30T12:00:00Z", rotatable: true })
        page.store.load()
        client.surfaceArrives(asking(), client.ids.prowlarr)
        client.secretsArrive(held)
        client.statusArrives(client.sampleStatus())
        turns()
        var field = findChild(sheet.contentItem, "keySheetField:indexer.nzbgeek.api_key")
        field.takeFocus()
        type("geek-key-9")
        sheet.save()
        tryVerify(function() { return page.questionSheet !== null && page.questionSheet.opened })
        compare(page.questionSheet.message, "Add NZBGeek to Prowlarr?")
        tryVerify(function() { return !sheet.opened }, 2000, "the key sheet is closed before the question")
        compare(field.text, "")
        page.questionSheet.close()
    }

    // ---- a change of profile ----

    // What was typed goes at once: the account's key, its words, a setting's words and an open
    // key sheet.
    function test_a_change_of_profile_forgets_what_was_typed() {
        open(client.ids.qbittorrent, allKinds())
        var token = named(page, "addonAccountField:accountToken")
        token.takeFocus()
        type("person-a-key")
        var email = named(page, "addonAccountField:accountEmail")
        email.takeFocus()
        email.selectAll()
        type("someone@example.test")
        var host = named(page, "extensionControlFieldEditor_host")
        host.takeFocus()
        host.selectAll()
        type("elsewhere")
        var sheet = page.keySheetFor()
        sheet.start({ use: "replace", info: { name: "Web password", extraTitle: "" }, keys: ["s1"],
                      send: function(a, values) { return false } })
        tryCompare(sheet, "opened", true)
        var held = findChild(sheet.contentItem, "keySheetField:s1")
        held.takeFocus()
        type("person-a-other")
        client.selectProfile("p2", "")
        client.profileSelectAnswers("token-2", "owner")
        turns()
        compare(token.text, "", "the account's key is emptied at once")
        tryVerify(function() { return !sheet.visible })
        compare(held.text, "")
        answerLoad(client.ids.qbittorrent, allKinds())
        compare(named(page, "addonAccountField:accountToken").text, "")
        compare(named(page, "addonAccountField:accountEmail").text, "sam@example.test")
        verify(!named(page, "extensionControlAccountSaveButton").enabled, "nothing left to save")
        compare(named(page, "extensionControlFieldEditor_host").text, "qbittorrent.local")
    }

    // ---- the account's wait ----

    function test_connect_is_not_live_while_the_browser_wait_runs() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        page.store.openExternally = function(address) {}
        var connect = named(page, "addonSectionAction:liveAccount:start_live_account_setup")
        press(connect)
        client.accountSetupStarts({ setupId: "s-1", configureUrl: "https://accounts.example.test/connect" })
        turns()
        waitForRendering(page)
        verify(!connect.done, "no done tick: the account is not connected yet")
        verify(!connect.enabled, "not live while the wait runs")
        press(named(page, "addonSetupCancel"))
        verify(connect.enabled, "live again once the wait is cancelled")
    }

    // A wait whose checks reach no server says so, not that the time ran out.
    function test_a_wait_that_reaches_no_server_says_so() {
        var id = client.ids.localChannels
        open(id, client.sampleSurface(id))
        page.store.openExternally = function(address) {}
        press(named(page, "addonSectionAction:liveAccount:start_live_account_setup"))
        client.accountSetupStarts({ setupId: "s-1", configureUrl: "https://accounts.example.test/connect" })
        turns()
        for (var i = 0; i < 3; ++i) {
            page.store.setupTimer.triggered()
            client.accountSetupFails("Connection refused")
            turns()
        }
        waitForRendering(page)
        compare(named(page, "addonSetupWait").said, "Could not reach your server. Connect again when it is back.")
    }

    // ---- the scroll ----

    function test_the_right_column_scrolls_to_its_end() {
        testWindow.height = 600
        var surface = torrentSurface()
        surface.sections = [surface.sections[2], surface.sections[3], surface.sections[4]]
        verify(surface.sections[0].id === "manualSetup")
        var many = []
        for (var i = 0; i < 14; ++i) {
            many.push(metric("m" + i, "Value " + i, String(i)))
        }
        surface.status.telemetry.metrics = many
        open(client.ids.qbittorrent, surface)
        verify(page.twoColumns)
        var flick = named(page, "addonScroller"), right = named(page, "addonRight")
        verify(flick.contentHeight >= right.y + right.height, "the scroll reaches the right column's end: "
               + flick.contentHeight + " against " + (right.y + right.height))
        var link = named(page, "addonRightAction:manualSetup:open_service_ui")
        page.reveal(link)
        var top = link.mapToItem(flick, 0, 0).y
        verify(top >= 0 && top + link.height <= flick.height, "the link can be scrolled into sight")
    }

    // ---- values ----

    function test_an_empty_value_says_not_set() {
        var surface = torrentSurface()
        surface.status.telemetry.metrics.push(metric("nothing", "Seeding", null))
        surface.status.telemetry.metrics.push(metric("blank", "Ratio", ""))
        surface.sections[3].fields.push(shown("path", "Where", null))
        verify(surface.sections[3].id === "service")
        open(client.ids.qbittorrent, surface)
        compare(named(named(page, "addonValue:nothing"), "valueRowValue").text, "Not set")
        compare(named(named(page, "addonValue:blank"), "valueRowValue").text, "Not set")
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        compare(named(named(page, "addonValue:detail:field:service:path"), "valueRowValue").text, "Not set")
        var says = named(page, "addonValue:detail:serverSays")
        compare(named(says, "valueRowValue").text, "", "the server's words stand under the label alone")
        verify(named(says, "valueRowHelp").text.indexOf("1 instance configured") >= 0)
    }

    // ---- the details' buttons ----

    function test_a_details_button_says_the_servers_sentence() {
        openArr()
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        press(named(page, "addonDetailsAction:create_default_instance"))
        compare(count("action"), 1)
        client.actionAnswers({ success: true, message: "Created.", controlSurface: arrSurface() })
        turns()
        var line = named(page, "addonDetailsLine")
        verify(seen(line))
        compare(named(line, "actionLineText").text, "Created.")
    }

    // A part of a set came with its set.
    function test_a_part_came_with_its_set() {
        open(client.ids.prowlarr, prowlarrSurface())
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        compare(named(named(page, "addonValue:detail:cameFrom"), "valueRowValue").text, "The add-on store, with Arr Stack")
    }

    // What the page says itself (the version, the trust) is not said a second time from the
    // server's own overview; the overview's other fields stay.
    function test_the_details_say_version_and_trust_once() {
        var s = arrSurface()
        for (var i = 0; i < s.sections.length; i++) {
            if (s.sections[i].id === "overview") {
                s.sections[i].fields.push(shown("trustLevel", "Trust", "community"))
                s.sections[i].fields.push(shown("health", "Health", "healthy"))
            }
        }
        open(client.ids.arrStack, s)
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        var rows = named(page, "addonDetails").rows.toList()
        var labels = []
        for (var r = 0; r < rows.length; r++) {
            labels.push(String(rows[r].label))
        }
        compare(labels.filter(function(l) { return l === "Version" }).length, 1)
        compare(labels.filter(function(l) { return l === "Trust" }).length, 1)
        compare(labels.filter(function(l) { return l === "Health" }).length, 1)
    }

    // The details say how far the server trusts the add-on, after its kind.
    function test_the_details_say_the_trust() {
        open(client.ids.prowlarr, prowlarrSurface())
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        var row = named(page, "addonValue:detail:trust")
        verify(row !== null, "the details have a row for the trust")
        compare(named(row, "valueRowLabel").text, "Trust")
        var level = ""
        var items = client.extensionsStatusItems
        for (var i = 0; i < items.length; i++) {
            if (String(items[i].extensionId) === String(client.ids.prowlarr)) {
                level = String(items[i].trustLevel || "")
            }
        }
        verify(level !== "", "the sample part has a trust level")
        compare(named(row, "valueRowValue").text, level.charAt(0).toUpperCase() + level.slice(1).replace(/_/g, " "))
    }

    // ---- the keyboard ----

    // A pick from a row's More: the keyboard stays on More while the row is busy, and after a
    // question too.
    function test_a_pick_from_a_rows_more_keeps_the_keyboard() {
        open(client.ids.qbittorrent, allKinds())
        var more = named(page, "addonEntityMore:queue:e1")
        var button = named(more, "moreButton")
        button.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Return)
        compare(count("action"), 1)
        compare(client.lastRequest("action").actionId, "recheck_item")
        verify(button.activeFocus, "the keyboard stays on More while the row is busy")
        verify(more.items.every(function(one) { return one.enabled === false }), "its entries are dimmed")
        client.actionAnswers({ success: true, message: "Rechecking.", controlSurface: allKinds() })
        turns()
        // The dangerous one, through its question.
        button.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryVerify(function() { return page.questionSheet !== null && page.questionSheet.opened })
        page.questionSheet.accept()
        tryVerify(function() { return !page.questionSheet.visible })
        compare(count("action"), 2)
        tryVerify(function() { return button.activeFocus }, 2000, "the keyboard comes back to More")
    }

    // A save that worked: the keyboard goes from "Save" to its field, and in the account form to
    // the first field.
    function test_a_save_that_worked_hands_the_keyboard_to_its_field() {
        open(client.ids.qbittorrent, allKinds())
        var editor = named(page, "extensionControlFieldEditor_host")
        press(editor)
        keyClick(Qt.Key_End)
        type("2")
        var save = named(page, "extensionControlFieldSaveButton_host")
        save.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(count("saveSettings"), 1)
        client.settingsSaved(allKinds())
        turns()
        tryVerify(function() { return inputOf(editor).activeFocus }, 1000, "the keyboard is back in the field")
        var token = named(page, "addonAccountField:accountToken")
        token.takeFocus()
        type("tok-1")
        var accountSave = named(page, "extensionControlAccountSaveButton")
        accountSave.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(count("saveSettings"), 2)
        client.settingsSaved(allKinds())
        turns()
        tryVerify(function() { return inputOf(named(page, "addonAccountField:accountEmail")).activeFocus }, 1000,
                  "the keyboard is in the first field")
    }

    // A save that failed: the keyboard goes to the line's "Try again", else to the field.
    function test_a_save_that_failed_hands_the_keyboard_on() {
        open(client.ids.qbittorrent, allKinds())
        var editor = named(page, "extensionControlFieldEditor_host")
        press(editor)
        keyClick(Qt.Key_End)
        type("2")
        var save = named(page, "extensionControlFieldSaveButton_host")
        save.forceActiveFocus()
        keyClick(Qt.Key_Space)
        client.saveFails("cannot change it now", undefined, { status: 500 })
        turns()
        var again = named(named(page, "addonField:host"), "rowTryAgain")
        verify(seen(again))
        tryVerify(function() { return again.activeFocus }, 1000, "the keyboard is on Try again")
        // A key alone, refused: no "Try again" for a key, so back to its field.
        var token = named(page, "addonAccountField:accountToken")
        token.takeFocus()
        type("tok-2")
        var accountSave = named(page, "extensionControlAccountSaveButton")
        accountSave.forceActiveFocus()
        keyClick(Qt.Key_Space)
        client.saveFails("token rejected", undefined, { status: 400 })
        turns()
        verify(!seenNamed(named(page, "extensionControlAccountSaveFeedback"), "actionLineTryAgain"))
        tryVerify(function() { return inputOf(token).activeFocus }, 1000, "the keyboard is back in the key's field")
    }

    // Return in a field of the account form: the field keeps the keyboard while its form saves,
    // and cannot be typed in meanwhile.
    function test_a_field_whose_form_is_saving_keeps_the_keyboard() {
        open(client.ids.qbittorrent, allKinds())
        var email = named(page, "addonAccountField:accountEmail")
        email.takeFocus()
        email.selectAll()
        type("someone@example.test")
        keyClick(Qt.Key_Return)
        compare(count("saveSettings"), 1)
        verify(email.enabled)
        verify(email.readOnly, "read-only while its form saves")
        verify(inputOf(email).activeFocus)
        client.settingsSaved(allKinds())
        turns()
        verify(!email.readOnly)
        verify(inputOf(email).activeFocus)
    }

    // ---- "What's wrong" when every copy is off ----

    function copiesOffStatus() {
        return statusWith(client.ids.qbittorrent,
             { severity: "disabled", statusCode: "instances_disabled", label: "Disabled",
               description: "All instances for this extension are turned off.", primaryAction: "finish_setup",
               primaryActionLabel: "Open" })
    }
    function answerSwitchReads() {
        client.instancesArrive(client.sampleInstances())
        client.preferencesArrive({ preferences: {} })
        turns()
    }

    function test_copies_all_off_turn_on_turns_the_copy_on_here() {
        open(client.ids.qbittorrent, torrentSurface(), copiesOffStatus())
        var wrong = named(page, "addonWhatsWrong")
        verify(seen(wrong))
        compare(named(wrong, "addonWhatsWrongText").text, "Everything in it is turned off.")
        compare(named(wrong, "addonWhatsWrongSentenceLine").text, "Turn it back on to use it.")
        compare(named(page, "addonHeaderStatus").text, "Off")
        var button = named(wrong, "addonWhatsWrongAction")
        compare(button.text, "Turn on")
        var depth = rig.stack.depth
        client.forget()
        press(button)
        compare(rig.stack.depth, depth, "nothing is opened")
        // The copies are read first: the details were never opened.
        compare(count("instances"), 1)
        compare(count("instanceEnabled"), 0)
        verify(wrong.ask.busy)
        verify(button.busy)
        verify(page.store.locked, "the page's other controls wait")
        mouseClick(button)
        compare(client.requests.length, 1, "a second press sends nothing")
        client.instancesArrive(client.sampleInstances())
        turns()
        compare(outOf("instanceEnabled").path, "/api/v1/extensions/instances/" + qbCopy)
        compare(outOf("instanceEnabled").body, { enabled: true })
        verify(button.busy)
        client.instanceEnabledAnswers()
        answerSwitchReads()
        verify(!wrong.ask.busy)
        compare(count("status"), 1, "the status is read again")
        client.statusArrives(client.sampleStatus())
        turns()
        waitForRendering(page)
        verify(!seen(wrong), "nothing is wrong any more")
        compare(named(page, "addonHeaderStatus").text, "Ready")
    }

    function test_a_refused_turn_on_says_why_on_its_own_line() {
        open(client.ids.qbittorrent, torrentSurface(), copiesOffStatus())
        var wrong = named(page, "addonWhatsWrong")
        var button = named(wrong, "addonWhatsWrongAction")
        press(button)
        client.instancesArrive(client.sampleInstances())
        turns()
        client.instanceEnabledFails("missing required secrets: instance:" + qbCopy + ":qbittorrent_password", undefined,
                                    { status: 400, code: "bad_request" })
        turns()
        client.statusArrives(copiesOffStatus())
        turns()
        waitForRendering(page)
        verify(seen(wrong))
        var line = named(wrong, "addonWhatsWrongLine")
        verify(seen(line))
        compare(textOf(line), "Couldn't turn it on. It needs a key first.")
        verify(seenNamed(line, "actionLineTryAgain"))
        verify(seen(button))
        compare(button.text, "Turn on")
        verify(!button.busy)
        verify(button.enabled)
        // Pressed again, it goes again.
        client.forget()
        press(button)
        compare(count("instances"), 1)
        verify(button.busy)
    }

    // ---- More follows the store ----

    function test_more_follows_the_store_after_a_failed_check() {
        open(client.ids.qbittorrent, torrentSurface())
        page.pickMore("checkAgain")
        compare(named(page, "addonMore").items[0].enabled, false)
        client.surfaceFails("Connection refused")
        answerTheRest()
        wait(0)
        compare(named(page, "addonMore").items[0].id, "checkAgain")
        compare(named(page, "addonMore").items[0].enabled, true, "Check again is live once its read ended")
    }

    // ---- a press whose own answer takes its row away ----

    function test_a_key_removed_from_its_own_row_frees_the_page() {
        var held = client.sampleSecrets()
        held.push({ secretId: "nzb-key", scope: "instance", scopeId: prowlarrCopy, key: "indexer.nzbgeek.api_key",
                    createdAt: "2026-11-30T12:00:00Z", rotatable: true })
        openArr(held)
        press(named(page, "addonKeyRemove:nzb-key"))
        tryVerify(function() { return page.questionSheet !== null && page.questionSheet.opened })
        page.questionSheet.accept()
        compare(count("deleteSecret"), 1)
        var statuses = count("status")
        client.secretDeleted()
        client.secretsArrive(client.sampleSecrets())
        turns()
        wait(0)
        turns()
        verify(!page.store.writing, "the page is not left writing")
        compare(count("status"), statuses + 1, "one status read follows")
        verify(findChild(page, "addonKey:nzb-key") === null || !seenNamed(page, "addonKey:nzb-key"))
        compare(named(page, "addonMore").items[0].enabled, !page.store.writing && page.store.readTicket === 0)
    }

    // A queue entry removed by its own row's action: the answer no longer lists it, so its row,
    // its More and the Ask its press ran under are gone before the press's end comes. The page is
    // not left writing: every control is live again, the page reads again, and nothing is busy.
    function test_an_entry_removed_by_its_own_action_frees_the_page() {
        open(client.ids.qbittorrent, torrentSurface())
        var more = named(page, "addonEntityMore:queue:e1")
        var button = named(more, "moreButton")
        button.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryVerify(function() { return page.questionSheet !== null && page.questionSheet.opened })
        page.questionSheet.accept()
        compare(count("action"), 1)
        compare(client.lastRequest("action").actionId, "remove_item")
        verify(page.store.writing)
        verify(!named(page, "addonEntityAction:queue:e2").enabled, "another row's button waits meanwhile")
        var statuses = count("status")
        var without = torrentSurface()
        without.sections[1].entities = without.sections[1].entities.filter(function(one) { return one.id !== "e1" })
        client.actionAnswers({ success: true, message: "Removed.", controlSurface: without }, client.ids.qbittorrent)
        turns()
        wait(0)
        turns()
        verify(!page.store.writing, "the page is not left writing")
        compare(page.store.actionOut, "")
        verify(findChild(page, "addonEntity:queue:e1") === null || !seenNamed(page, "addonEntity:queue:e1"), "the row is gone")
        // Every control is live again.
        verify(named(page, "addonHeaderAction:test_connection").enabled)
        verify(named(page, "addonEntityAction:queue:e2").enabled)
        verify(named(named(page, "addonEntityMore:queue:e2"), "moreButton").enabled)
        verify(named(page, "addonSectionAction:queue:pause_all").enabled)
        compare(named(page, "addonMore").items[0].enabled, page.store.readTicket === 0)
        // Nothing is left busy.
        var busy = []
        function walk(item) {
            if (item.busy === true && seen(item)) busy.push(item.objectName || String(item))
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(page)
        compare(busy, [], "nothing is busy")
        // The status is read once after the press, and the page reads again when asked.
        compare(count("status"), statuses + 1, "one status read follows")
        client.statusArrives(client.sampleStatus())
        turns()
        var surfaces = count("controlSurface")
        verify(page.store.read("look", null), "the page reads again")
        compare(count("controlSurface"), surfaces + 1)
    }

    // ---- the refusal panels ----

    function test_refusal_panels() {
        page = rig.stack.push(rig.pageMaker, { stackView: rig.stack, extensionId: client.ids.qbittorrent }, StackView.Immediate)
        client.refuseNotOwner("controlSurface")
        answerTheRest()
        compare(page.store.phase, "refusedOwner")
        waitForRendering(page)
        var panel = named(page, "addonsPanel")
        verify(seen(panel))
        compare(named(panel, "addonsPanelText").text, "Add-ons are looked after by the person who runs this server.")
        verify(!seenNamed(panel, "addonsPanelButton"))
        verify(!seenNamed(page, "addonHeader"))
        rig.stack.pop(StackView.Immediate)
        client.forget()
        page = rig.stack.push(rig.pageMaker, { stackView: rig.stack, extensionId: client.ids.qbittorrent }, StackView.Immediate)
        client.refuseOwnerNotTold("controlSurface")
        answerTheRest()
        compare(page.store.phase, "refusedSetUp")
        waitForRendering(page)
        panel = named(page, "addonsPanel")
        compare(named(panel, "addonsPanelText").text, "This server cannot tell yet who runs it.")
        var again = named(panel, "addonsPanelButton")
        compare(again.text, "Check again")
        var before = count("controlSurface")
        press(again)
        compare(count("controlSurface"), before + 1, "Check again asks once")
    }

    // ---- the details ----

    function test_details_closed_then_open_with_nothing_leading_elsewhere() {
        open(client.ids.qbittorrent, torrentSurface())
        var details = named(page, "addonDetails")
        verify(seen(details))
        var words = wordsShown(details)
        verify(words.indexOf("Details for fixing problems") >= 0)
        verify(words.indexOf("Version 1.0.0") >= 0)
        verify(!seenNamed(page, "addonDetailsBody"))
        compare(count("instances"), 0)
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        compare(count("instances"), 1)
        compare(client.lastRequest("instances").path, "/api/v1/extensions/instances")
        var body = named(page, "addonDetailsBody")
        words = wordsShown(body)
        verify(words.indexOf("Add-on") >= 0)
        verify(words.indexOf("Elixir") >= 0)
        verify(words.indexOf("qbittorrent") >= 0, "the server's sections about its inner workings")
        verify(words.indexOf("Seeded") >= 0, "a section's policy")
        compare(wordsShown(details).indexOf("Version 1.0.0"), -1, "the version beside the words only when closed")
        // No row inside leads on to a page of tools, and the page has no such page to open.
        verify(findChild(page, "addonFixingProblems") === null)
        verify(wordsShown(body).indexOf("For fixing problems") < 0)
        verify(wordsShown(body).indexOf("Tools for when an add-on does not work") < 0)
        verify(details.fixingAsked === undefined)
        verify(page.fixingPage === undefined)
        verify(page.openFixing === undefined)
        compare(rig.stack.currentItem, page)
    }

    // ---- one column under the section's width ----

    function test_one_column_in_a_narrow_window() {
        testWindow.width = 1000 - 232
        testWindow.height = 720
        open(client.ids.qbittorrent, allKinds())
        compare(page.width, 768)
        verify(!page.twoColumns)
        var now = named(page, "addonRightNow"), queue = named(page, "addonSection:queue")
        compare(inPage(now).x, 32)
        compare(now.width, 704)
        compare(named(page, "addonSection:defaults").width, 704)
        verify(inPage(now).y > inPage(queue).y, "the right column comes under the left")
        verify(inPage(named(page, "addonDetails")).y > inPage(named(page, "addonSection:manualSetup")).y, "the details last")
        var widest = 0
        function walk(item) {
            if (!item.visible) return
            if (item.width > 0) widest = Math.max(widest, item.mapToItem(page, item.width, 0).x)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        var inner = named(page, "addonScroller").contentItem
        for (var k = 0; k < inner.children.length; ++k) walk(inner.children[k])
        verify(widest <= 768, "nothing wider than the page: " + widest)
    }

    // ---- sight ----

    function test_page_tells_its_stores_when_in_sight() {
        open(client.ids.qbittorrent, torrentSurface())
        verify(page.store.active)
        var surfaces = count("controlSurface"), statuses = count("status")
        rig.stack.push(rig.otherMaker, {}, StackView.Immediate)
        verify(!page.visible)
        verify(!page.store.active)
        rig.stack.pop(StackView.Immediate)
        verify(page.store.active)
        compare(count("controlSurface"), surfaces + 1, "one read of the page on coming back")
        compare(count("status"), statuses + 1)
    }

    // ---- the page's states, by name ----

    function test_loading_failed_nothing_here() {
        page = rig.stack.push(rig.pageMaker, { stackView: rig.stack, extensionId: client.ids.qbittorrent }, StackView.Immediate)
        waitForRendering(page)
        verify(seenNamed(page, "addonLoading"))
        compare(wordsShown(named(page, "addonLoading")).indexOf("Loading this add-on…") >= 0, true)
        verify(!seenNamed(page, "addonHeader"))
        client.surfaceFails("internal error", undefined, { status: 500 })
        answerTheRest()
        waitForRendering(page)
        compare(page.store.phase, "failed")
        var failed = named(page, "addonLoadFailed")
        verify(seen(failed))
        verify(wordsShown(failed).join(" ").indexOf("Could not load this add-on.") === 0)
        var before = count("controlSurface")
        press(named(page, "addonTryAgain"))
        compare(count("controlSurface"), before + 1)
        answerLoad(client.ids.qbittorrent, client.sampleSurface(client.ids.qbittorrent))
        verify(seenNamed(page, "addonNothingHere"))
        compare(named(page, "addonNothingHere").text, "This add-on has nothing to change here.")
        compare(named(page, "addonHeaderStatus").text, "Ready")
    }

    // ---- the names of the page's parts, for tests and capture plans ----

    function test_names_of_the_page() {
        open(client.ids.localChannels, client.sampleSurface(client.ids.localChannels))
        var names = ["addonHeader", "addonHeaderStatus", "addonMore", "addonHeaderLine", "addonSection:liveAccount",
         "addonAccountField:accountEmail", "addonAccountField:accountToken", "extensionControlAccountSaveButton",
         "extensionControlAccountSaveIndicator", "extensionControlAccountSaveFeedback",
         "addonSectionAction:liveAccount:start_live_account_setup", "addonSectionAction:liveAccount:disconnect_live_account",
         "addonField:guideDays", "addonSelect:guideDays", "addonField:showEndedEvents", "addonToggle:showEndedEvents",
         "addonDetails", "addonScroller"]
        names.forEach(function(name) { named(page, name) })
        compare(named(page, "addonHeaderStatus").text, "Ready")
        compare(named(page, "addonMore").size, 32)
        compare(page.store.workTimer.objectName, "addonWorkTimer")
        compare(page.store.setupTimer.objectName, "addonSetupTimer")
        // A question of the server's own: the kit's question, as it is.
        press(named(page, "addonSectionAction:liveAccount:disconnect_live_account"))
        tryVerify(function() { return page.questionSheet !== null && page.questionSheet.opened })
        compare(page.questionSheet.objectName, "confirmSheet")
        compare(page.questionSheet.title, "Disconnect account")
        compare(page.questionSheet.message, "Disconnect this provider account? This does not cancel the upstream subscription.")
        verify(page.questionSheet.destructive)
        compare(count("action"), 0, "nothing before the answer")
        page.questionSheet.accept()
        compare(count("action"), 1)
        compare(client.lastRequest("action").actionId, "disconnect_live_account")
    }

    // The app's own words on the page never use the words a person should not have to know. The
    // server's own words on its sections are shown as sent and are not looked at here.
    function test_no_words_of_the_never_list() {
        var never = /\b(extensions?|marketplace|instances?|blueprints?|reconcile|runtime|containers?|manifest|capabilit(y|ies)|providers?|endpoint|token|payload)\b/i
        var seenWords = []
        function own(item) {
            var out = []
            function walk(at) {
                if (!at.visible || at.opacity === 0) return
                if (String(at.objectName).indexOf("addonSection:") === 0 || String(at.objectName).indexOf("addonValue:") === 0) return
                if (at.text !== undefined && typeof at.text === "string" && at.font !== undefined && at.text !== "" && at.echoMode === undefined) {
                    out.push(at.text)
                }
                for (var i = 0; i < at.children.length; ++i) walk(at.children[i])
            }
            walk(item)
            return out
        }
        open(client.ids.nzbget, usenetSurface())
        seenWords = seenWords.concat(own(page)).concat(named(page, "addonMore").items.map(function(one) { return one.text }))
        rig.stack.pop(StackView.Immediate)
        client.setAddOns({ extensionsInstalled: arrCatalog().installed, extensionsCore: arrCatalog().core_extensions })
        open(client.ids.arrStack, arrSurface(), client.sampleStatus(), arrCatalog())
        seenWords = seenWords.concat(own(page)).concat(named(page, "addonMore").items.map(function(one) { return one.text }))
        press(named(page, "addonDetailsToggle"))
        tryVerify(function() { return seenNamed(page, "addonDetailsBody") })
        var labels = []
        var body = named(page, "addonDetailsBody")
        function labelsOf(at) {
            if (at.objectName === "valueRowLabel" && at.text !== "") labels.push(at.text)
            for (var i = 0; i < at.children.length; ++i) labelsOf(at.children[i])
        }
        labelsOf(body)
        // The details' own labels; the server's rows there are its words as sent.
        seenWords = seenWords.concat(labels.filter(function(one) {
            return ["Version", "Kind", "Came from", "Copies", "What the server says"].indexOf(one) >= 0 }))
        verify(seenWords.length > 20)
        var bad = seenWords.filter(function(one) { return never.test(one) })
        compare(bad, [])
    }

    // A sign-out while a key is being typed: the sheet closes, its field empty, and nothing is said.
    function test_sign_out_closes_the_sheets_and_says_nothing() {
        openArr()
        press(named(page, "addonExtraAction:" + client.ids.nzbgeek))
        tryVerify(function() { return page.keySheet !== null && page.keySheet.opened })
        var field = findChild(page.keySheet.contentItem, "keySheetField:indexer.nzbgeek.api_key")
        field.takeFocus()
        type("half-typed")
        client.signOut()
        turns()
        tryVerify(function() { return !page.keySheet.visible })
        compare(field.text, "")
        compare(named(page, "addonHeaderLine").said, "")
        compare(named(page, "addonExtraLine:" + client.ids.nzbgeek).said, "")
    }
}
