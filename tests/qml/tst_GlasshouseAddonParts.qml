import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The parts one add-on's page is made of, each built in a window and looked at as it is: the one
// field for every key and password (dots, the eye, which closes when the keyboard leaves it or
// its sheet closes), the key sheet in its uses (emptied the moment it is saved, holding the key
// nowhere after; Save live only when every field holds more than spaces; the keyboard), the
// sheet for an action's values, a control's own line, a setting's row (a switch or a choice that
// moves only once the server has taken it; a text field that shows the server's value until the
// person types), a list's row with its own small buttons (busy, then done or back, with the
// reason on that row), a saved key's row and an extra's row, a part of a set, a value and a
// notice. Rows fed from keyed lists keep their object when their values change. The parts run on
// the real stores and the stand-in client, which keeps no key's value.
TestCase {
    id: testCase
    name: "GlasshouseAddonParts"
    when: windowShown

    Window {
        id: testWindow
        width: 1000; height: 760
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client, the page's two stores, and the makers of each part. The parts are made
    // here so that they find the client as the page's parts do.
    Component {
        id: rigMaker
        Item {
            id: rigRoot
            anchors.fill: parent
            property alias client: apiClient
            property alias store: addon
            property alias keys: keyStore
            property alias words: addonsWords
            property alias area: area
            property alias ask: looseAsk
            property alias entityModel: entityModel
            property alias entityRepeater: entityRepeater
            property alias fieldModel: fieldModel
            property alias fieldRepeater: fieldRepeater
            property var fakeStack: stackStandIn

            property Component keyFieldMaker: Component { Addons.KeyField { width: 400 } }
            property Component keySheetMaker: Component {
                Addons.KeySheet { words: addonsWords; blocked: addon.writing && !ask.busy }
            }
            property Component promptSheetMaker: Component {
                Addons.PromptSheet { words: addonsWords; blocked: addon.writing && !ask.busy }
            }
            property Component actionLineMaker: Component { Addons.ActionLine { width: 600 } }
            property Component fieldRowMaker: Component { Addons.FieldRow { width: 744; store: addon } }
            property Component valueRowMaker: Component { Addons.ValueRow { width: 376 } }
            property Component entityRowMaker: Component { Addons.EntityRow { width: 744; store: addon } }
            property Component partRowMaker: Component { Addons.PartRow { width: 744 } }
            property Component noticeMaker: Component { Addons.NoticeLine { width: 744; store: addon } }
            property Component detailsMaker: Component { Addons.AddonDetails { width: 744; store: addon } }
            property Component sectionMaker: Component { Addons.AddonSection { width: 744; store: addon } }
            property Component buttonMaker: Component { Glasshouse.Btn { text: "Elsewhere" } }

            Support.AddonsClient {
                id: apiClient
                // Not in the stand-in: whether the sign-in is about to run out, and its renewal.
                function accessTokenExpired(skew) { return false }
                function expireAuth(message) {}
            }
            QtObject {
                id: stackStandIn
                property var currentItem: null
                property var pushed: []
                function push(url, properties) {
                    pushed = pushed.concat([{ url: String(url), properties: properties }])
                    return null
                }
                function pop() {}
            }
            Item { id: pageItem }
            Addons.AddonsText { id: addonsWords }
            Addons.AddonStore {
                id: addon
                text: addonsWords
                stackView: stackStandIn
                page: pageItem
                keysStore: keyStore
                loadLimit: 500
                openExternally: function(address) {}
            }
            Addons.KeysStore { id: keyStore; text: addonsWords; namesFrom: addon; scopes: addon.keyScopes; onlyKeys: addon.keyOnly }
            Glasshouse.Ask { id: looseAsk; failWords: "Could not check." }

            Item { id: area; anchors.fill: parent }

            // Rows fed from keyed lists, as the page feeds them.
            KeyedListModel { id: entityModel; keyFields: ["id"]; fields: ["id", "title", "subtitle", "details", "actions"] }
            Column {
                y: 20; width: 744
                Repeater {
                    id: entityRepeater
                    model: entityModel
                    Addons.EntityRow {
                        required property var model
                        width: 744
                        store: addon
                        form: "entity"
                        sectionId: "queue"
                        rowId: model.id
                        title: model.title
                        lead: model.subtitle
                        details: model.details
                        actions: model.actions
                    }
                }
            }
            KeyedListModel { id: fieldModel; keyFields: ["id"]; fields: ["id", "field"] }
            Column {
                y: 400; width: 744
                Repeater {
                    id: fieldRepeater
                    model: fieldModel
                    Addons.FieldRow {
                        required property var model
                        width: 744
                        store: addon
                        sectionId: "connection"
                        field: model.field
                    }
                }
            }
        }
    }

    property var rig: null
    property var client: null
    property var store: null
    property var words: null

    function init() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        store = rig.store
        words = rig.words
    }
    function cleanup() {
        rig = null
        client = null
        store = null
        words = null
    }

    // ---- the server's shapes ----

    readonly property string qbCopy: "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b"
    readonly property string prowlarrCopy: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb"

    function localChannels(showEnded, guideDays) {
        var surface = client.sampleSurface(client.ids.localChannels)
        if (showEnded !== undefined) {
            surface.sections[1].fields[1].value = showEnded
        }
        if (guideDays !== undefined) {
            surface.sections[1].fields[0].value = guideDays
        }
        return surface
    }
    // A downloader's page with settings typed as words and a number, and a key of its own.
    function hostSurface(hostValue, portValue) {
        return {
            extensionId: client.ids.qbittorrent, name: "Torrent downloader", version: "1.0.0", kind: "module",
            trustLevel: "community", enabled: true, instanceId: qbCopy, instanceName: "default",
            status: { health: "healthy", summary: "Ready", details: [] },
            sections: [
                { id: "connection", title: "Connection", description: "Where it is.",
                  fields: [{ id: "host", label: "Host", description: "The name of its computer.", fieldType: "text",
                             value: hostValue, required: true, readonly: false, secret: false, options: [] },
                           { id: "port", label: "Port", description: "", fieldType: "number",
                             value: portValue === undefined ? 8080 : portValue, required: false, readonly: false,
                             secret: false, options: [] },
                           { id: "webPassword", label: "Web password", description: "For its own page.",
                             fieldType: "password", value: "saved", required: false, readonly: false, secret: true,
                             options: [] },
                           { id: "apiToken", label: "API token", description: "", fieldType: "text",
                             value: null, required: false, readonly: false, secret: true, options: [] },
                           { id: "mode", label: "Mode", description: "", fieldType: "select", value: "fast",
                             required: false, readonly: true, secret: false,
                             options: [{ value: "fast", label: "Fast" }, { value: "safe", label: "Safe" }] },
                           { id: "seen", label: "Seen", description: "", fieldType: "toggle", value: true,
                             required: false, readonly: true, secret: false, options: [] }],
                  entities: [], actions: [] },
                { id: "queue", title: "Queue", description: "", fields: [],
                  entities: [{ id: "e1", title: "Ember.Street.S01E05", subtitle: "Downloading · 18%",
                               details: ["Category: tv", "Size: 2.1 GiB"],
                               actions: [{ id: "pause_item", label: "Pause", kind: "secondary", params: { itemId: "e1" } },
                                         { id: "recheck_item", label: "Recheck", kind: "secondary", params: { itemId: "e1" } },
                                         { id: "remove_item", label: "Remove", kind: "danger", params: { itemId: "e1" },
                                           confirmText: "Remove Ember.Street.S01E05 from qBittorrent?" }] }],
                  actions: [] }
            ],
            actions: [{ id: "test_connection", label: "Test connection", kind: "secondary" }]
        }
    }
    function debridWithToken() {
        var surface = client.sampleSurface(client.ids.debrid)
        surface.sections[0].fields = [{ id: "realDebridToken", label: "Real-Debrid API token",
                                        description: "From your Real-Debrid account.", fieldType: "password",
                                        value: null, required: false, readonly: false, secret: true, options: [] }]
        return surface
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
    // The sample catalogue with the set's extra installed and off.
    function arrCatalog() {
        var catalog = client.sampleCatalog()
        catalog.installed.push({ extension_id: client.ids.nzbgeek, name: "NZBGeek", version: "1.2.0", kind: "connector",
                                 publisher_name: "Elixir Community", trust_level: "community",
                                 enabled: false, installed_at: "2026-10-30T10:00:00Z",
                                 manifest_json: { description: "NZBGeek for Prowlarr", provides: [] } })
        return catalog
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
    function open(id, surface, catalog) {
        store.extensionId = id
        store.active = true
        client.surfaceArrives(surface || client.sampleSurface(id), id)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (outOf("catalog") !== null) {
            client.catalogArrives(catalog || client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        client.forget()
    }
    function make(maker, properties) {
        var made = createTemporaryObject(maker, rig.area, properties || ({}))
        verify(made !== null, "the part was made")
        if (made.opened === undefined) {
            waitForRendering(made)                  // a sheet is drawn when it opens
        }
        return made
    }
    function named(within, name) {
        var found = findChild(within, name)
        verify(found !== null, "an item named " + name)
        return found
    }
    function shown(item) {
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
    function type(letters) {
        for (var i = 0; i < letters.length; ++i) {
            keyClick(letters.charAt(i))
        }
    }
    // Every visible text's words under an item.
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
    function sheetShows(sheet) {
        return wordsShown(sheet.contentItem)
    }
    // The name of a property of `object` that holds `value` (in words, or inside a list or a map
    // it holds); "" when none does. Items are not looked into: they are walked by `holderBelow`.
    function holder(object, value) {
        for (var name in object) {
            var held
            try {
                held = object[name]
            } catch (unreadable) {
                continue
            }
            if (typeof held === "function" || held === null || held === undefined) {
                continue
            }
            if (typeof held === "string") {
                if (held.indexOf(value) >= 0) {
                    return name
                }
                continue
            }
            if (typeof held === "object" && typeof held.objectName !== "string") {
                var said = ""
                try {
                    said = JSON.stringify(held) || ""
                } catch (cyclic) {
                    said = ""
                }
                if (said.indexOf(value) >= 0) {
                    return name
                }
            }
        }
        return ""
    }
    // The same for an item and every item under it: "<objectName or kind>.<property>".
    function holderBelow(item, value) {
        var where = holder(item, value)
        if (where !== "") {
            return String(item.objectName || item) + "." + where
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) {
            var below = holderBelow(kids[i], value)
            if (below !== "") {
                return below
            }
        }
        return ""
    }

    // ---- the one field for every key ----

    function test_key_field_shows_dots() {
        var field = make(rig.keyFieldMaker, { key: "api_key", label: "Key", words: words })
        compare(field.objectName, "keySheetField:api_key")
        compare(field.revealName, "keySheetReveal:api_key")
        compare(field.errorName, "keySheetError:api_key")
        compare(field.lockLine, "Kept on your server. It is never shown again.")
        verify(wordsShown(field).indexOf("Kept on your server. It is never shown again.") >= 0)
        mouseClick(field)
        verify(inputOf(field).activeFocus)
        type("pa55word9")
        compare(field.text, "pa55word9")
        verify(field.holdsSomething)
        compare(inputOf(field).echoMode, TextInput.Password)
        compare(inputOf(field).displayText, "•••••••••")
        compare(inputOf(field).font.pixelSize, 20)
        compare(wordsShown(field).join(" ").indexOf("pa55word9"), -1)
        compare(named(field, "keySheetReveal:api_key").label, "Show the key")
        field.empty()
        compare(field.text, "")
        verify(!field.holdsSomething)
        verify(!inputOf(field).canUndo, "nothing typed can be brought back")
    }

    function test_key_field_eye_closes_when_the_keyboard_leaves() {
        var field = make(rig.keyFieldMaker, { key: "k", words: words })
        var other = make(rig.buttonMaker, { y: 200 })
        mouseClick(field)
        type("hush")
        var eye = named(field, "keySheetReveal:k")
        mouseClick(eye)
        verify(field.revealed)
        compare(inputOf(field).echoMode, TextInput.Normal)
        compare(inputOf(field).displayText, "hush")
        compare(eye.label, "Hide the key")
        // The keyboard on the eye is still the field's.
        keyClick(Qt.Key_Tab)
        verify(eye.activeFocus)
        verify(field.revealed)
        // Anywhere else: the words are hidden again.
        other.forceActiveFocus()
        verify(!field.revealed)
        compare(inputOf(field).echoMode, TextInput.Password)
        // The eye pressed while the keyboard is elsewhere brings the keyboard into the field.
        mouseClick(eye)
        verify(field.revealed)
        verify(inputOf(field).activeFocus)
        // The field leaves sight: hidden.
        field.visible = false
        verify(!field.revealed)
        field.visible = true
        mouseClick(eye)
        verify(field.revealed)
        // The window loses the keyboard: hidden.
        field.empty()
        verify(!field.revealed)
    }

    // ---- the key sheet ----

    function test_key_sheet_eye_closes_when_the_sheet_closes() {
        var sheet = make(rig.keySheetMaker)
        sheet.start({ use: "replace", info: { name: "Web password", extraTitle: "" }, keys: ["s1"],
                      send: function(ask, values) { return false } })
        tryCompare(sheet, "opened", true)
        var field = named(sheet.contentItem, "keySheetField:s1")
        verify(inputOf(field).activeFocus, "the keyboard starts in the field")
        type("abc")
        mouseClick(named(sheet.contentItem, "keySheetReveal:s1"))
        verify(field.revealed)
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)
        verify(!field.revealed)
        compare(field.text, "")
        sheet.start({ use: "replace", info: { name: "Web password", extraTitle: "" }, keys: ["s1"],
                      send: function(ask, values) { return false } })
        tryCompare(sheet, "opened", true)
        field = named(sheet.contentItem, "keySheetField:s1")
        verify(!field.revealed)
        compare(field.text, "")
    }

    function test_key_sheet_save_empties_at_once_and_keeps_nothing() {
        var typed = "rd55secret77"
        open(client.ids.debrid, debridWithToken())
        var sheet = make(rig.keySheetMaker)
        var field = fieldOf(store.surface, "realDebridToken")
        sheet.start({ use: "field", info: { label: field.label, description: field.description }, keys: [field.id],
                      send: function(ask, values) { return store.saveField(ask, field, values[0].value) } })
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Real-Debrid API token")
        verify(sheetShows(sheet).indexOf("From your Real-Debrid account.") >= 0)
        var keyField = named(sheet.contentItem, "keySheetField:realDebridToken")
        type(typed)
        var save = named(sheet.contentItem, "keySheetSave")
        compare(save.text, "Save")
        verify(save.enabled)
        mouseClick(save)
        compare(keyField.text, "", "the field is empty the moment Save is pressed")
        verify(!inputOf(keyField).canUndo)
        compare(client.timesSent(typed), 1)
        compare(client.lastRequest("saveSettings").body.values.realDebridToken, "<hidden>")
        compare(holderBelow(sheet.contentItem, typed), "")
        compare(holder(sheet, typed), "")
        compare(holder(sheet.ask, typed), "")
        compare(sheet.ask.again, null)
        compare(holder(store, typed), "")
        // While the key is on its way neither Escape nor the close mark closes the sheet.
        verify(sheet.busy)
        compare(save.text, "Saving…")
        verify(save.busy)
        verify(!named(sheet.contentItem, "sheetClose").enabled)
        verify(!named(sheet.contentItem, "keySheetCancel").enabled)
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened)
        // Refused: the sheet stays, empty, the reason under the field.
        client.saveFails("token rejected", client.ids.debrid)
        turns()
        verify(!sheet.busy)
        verify(sheet.opened)
        compare(keyField.text, "")
        compare(keyField.error, "Could not save. The server said: “token rejected”.")
        verify(shown(named(sheet.contentItem, "keySheetError:realDebridToken")))
        verify(!save.enabled, "nothing typed, nothing to save")
        // Typed again and saved: the sheet closes.
        mouseClick(keyField)
        type(typed)
        compare(keyField.error, "", "typing again puts the reason away")
        keyClick(Qt.Key_Return)
        compare(keyField.text, "")
        compare(client.timesSent(typed), 2)
        var saved = debridWithToken()
        saved.sections[0].fields[0].value = "saved"
        client.settingsSaved(saved, client.ids.debrid)
        turns()
        tryCompare(sheet, "visible", false)
        compare(holderBelow(sheet.contentItem, typed), "")
        compare(holder(sheet, typed), "")
        compare(holder(sheet.ask, typed), "")
        compare(holder(store, typed), "")
        compare(JSON.stringify(client.requests).indexOf(typed), -1)
    }

    function test_key_sheet_save_live_only_when_every_field_holds_something() {
        var sent = 0
        var sheet = make(rig.keySheetMaker)
        sheet.start({ use: "action", info: { label: "Add indexer", requiredFields: ["api_key", "username"] },
                      keys: ["indexer.x.api_key", "indexer.x.username"],
                      send: function(ask, values) { sent += 1; return false } })
        tryCompare(sheet, "opened", true)
        var save = named(sheet.contentItem, "keySheetSave")
        var first = named(sheet.contentItem, "keySheetField:indexer.x.api_key")
        var second = named(sheet.contentItem, "keySheetField:indexer.x.username")
        verify(!save.enabled)
        type("   ")
        verify(!save.enabled, "spaces are not a key")
        type("k")
        verify(!save.enabled, "the second field is still empty")
        keyClick(Qt.Key_Return)
        compare(sent, 0, "Return does nothing while Save is not live")
        mouseClick(second)
        type("  ")
        verify(!save.enabled)
        type("u")
        verify(save.enabled)
        keyClick(Qt.Key_Return)
        compare(sent, 1, "Return presses Save once it is live")
        compare(first.text, "")
        compare(second.text, "")
    }

    function test_key_sheet_words_in_each_use() {
        open(client.ids.arrStack, null, arrCatalog())
        var sheet = make(rig.keySheetMaker)
        var rowAsk = rig.ask
        sheet.start({ use: "extra", info: { title: "NZBGeek", description: "Add your NZBGeek account to Prowlarr for more Usenet search results.",
                                            requiredFields: ["api_key"] },
                      keys: ["indexer.nzbgeek.api_key"], ask: rowAsk,
                      send: function(ask, values) { return store.addExtra(ask, client.ids.nzbgeek, values) } })
        tryCompare(sheet, "opened", true)
        compare(sheet.width, 520)
        compare(sheet.title, "Add a key for NZBGeek")
        var said = sheetShows(sheet)
        verify(said.indexOf("Add your NZBGeek account to Prowlarr for more Usenet search results.") >= 0)
        verify(said.indexOf("Key") >= 0)
        verify(said.indexOf("Paste the key") >= 0)
        verify(said.indexOf("Kept on your server. It is never shown again.") >= 0)
        var save = named(sheet.contentItem, "keySheetSave")
        var cancel = named(sheet.contentItem, "keySheetCancel")
        compare(save.text, "Save and turn on")
        compare(save.width, 160)
        compare(cancel.text, "Cancel")
        compare(cancel.width, 110)
        compare(save.variant, "primary")
        type("geek5key")
        mouseClick(save)
        compare(save.text, "Saving…")
        verify(save.busy)
        // The key stored: the sheet closes; turning the extra on goes on under the row's own Ask.
        client.secretCreated("indexer.nzbgeek.api_key")
        client.secretsArrive(client.sampleSecrets())
        turns()
        tryCompare(sheet, "visible", false)
        verify(rowAsk.busy)
        compare(count("catalog"), 1)

        sheet.start({ use: "replace", info: { name: "Key for NZBGeek", extraTitle: "NZBGeek" }, keys: ["geek"],
                      send: function(ask, values) { return false } })
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Replace the key for NZBGeek")
        verify(sheetShows(sheet).indexOf("The new key takes the place of the old one.") >= 0)
        compare(named(sheet.contentItem, "keySheetSave").text, "Save")
        compare(named(sheet.contentItem, "keySheetSave").width, 110)
        verify(sheet.ask !== rowAsk, "a sheet started without an Ask uses its own")
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)

        sheet.start({ use: "action", info: { label: "Add indexer", requiredFields: ["api_key", "username"] },
                      keys: ["a", "b"], send: function(ask, values) { return false } })
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Add indexer")
        said = sheetShows(sheet)
        verify(said.indexOf("Add what it needs first. It is kept on your server.") >= 0)
        verify(said.indexOf("User name") >= 0)
        compare(named(sheet.contentItem, "keySheetSave").text, "Add indexer")
    }

    function test_key_sheet_keyboard() {
        var before = make(rig.buttonMaker, { y: 300 })
        before.forceActiveFocus()
        var sent = 0
        var sheet = make(rig.keySheetMaker)
        sheet.start({ use: "replace", info: { name: "Web password", extraTitle: "" }, keys: ["s1"],
                      send: function(ask, values) { sent += 1; return false } })
        tryCompare(sheet, "opened", true)
        var field = named(sheet.contentItem, "keySheetField:s1")
        verify(inputOf(field).activeFocus)
        type("x")
        keyClick(Qt.Key_Tab)
        verify(named(sheet.contentItem, "keySheetReveal:s1").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named(sheet.contentItem, "keySheetCancel").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named(sheet.contentItem, "keySheetSave").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(named(sheet.contentItem, "sheetClose").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(inputOf(field).activeFocus)
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)
        compare(sent, 0)
        verify(before.activeFocus, "the keyboard goes back where it was")
        // Cancel closes it, and empties it.
        sheet.start({ use: "replace", info: { name: "Web password", extraTitle: "" }, keys: ["s1"],
                      send: function(ask, values) { sent += 1; return false } })
        tryCompare(sheet, "opened", true)
        type("y")
        mouseClick(named(sheet.contentItem, "keySheetCancel"))
        tryCompare(sheet, "visible", false)
        compare(named(sheet.contentItem, "keySheetField:s1").text, "")
        compare(sent, 0)
    }

    // ---- the sheet for an action's values ----

    function test_prompt_sheet_hides_password_and_empties_it_on_send() {
        var secret = "usenet55pass"
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var action = { id: "add_provider", label: "Add provider", kind: "primary",
                       params: { promptTitle: "Add a Usenet server", submitLabel: "Add server", other: "x",
                                 promptFields: [
                                     { id: "host", label: "Host", description: "The server's name.", fieldType: "text",
                                       value: "", required: true, readonly: false, secret: false, options: [] },
                                     { id: "port", label: "Port", description: "", fieldType: "number", value: 563,
                                       required: false, readonly: false, secret: false, options: [] },
                                     { id: "ssl", label: "Use SSL", description: "", fieldType: "toggle", value: true,
                                       required: false, readonly: false, secret: false, options: [] },
                                     { id: "password", label: "Password", description: "", fieldType: "password",
                                       value: null, required: false, readonly: false, secret: true, options: [] },
                                     { id: "connections", label: "Connections", description: "", fieldType: "select",
                                       value: 8, required: false, readonly: false, secret: false,
                                       options: [{ value: 4, label: "4" }, { value: 8, label: "8" }] }] } }
        var sheet = make(rig.promptSheetMaker)
        sheet.start({ action: action,
                      send: function(ask, values) { return store.continueAction(ask, action, store.mergeParams(action, values)).road !== "" } })
        tryCompare(sheet, "opened", true)
        compare(sheet.objectName, "promptSheet")
        compare(sheet.width, 560)
        compare(sheet.title, "Add a Usenet server")
        var submit = named(sheet.contentItem, "promptSubmit")
        compare(submit.text, "Add server")
        compare(named(sheet.contentItem, "promptCancel").text, "Cancel")
        var hostField = named(sheet.contentItem, "promptField:host")
        verify(inputOf(hostField).activeFocus, "the keyboard starts in the first field")
        compare(named(sheet.contentItem, "promptField:port").text, "563")
        var password = named(sheet.contentItem, "promptField:password")
        compare(inputOf(password).echoMode, TextInput.Password)
        verify(named(sheet.contentItem, "promptField:ssl").checked)
        compare(named(sheet.contentItem, "promptField:connections").value, 8)
        // A required field left empty: said under it, nothing sent.
        mouseClick(submit)
        compare(hostField.error, "Enter Host.")
        compare(count("action"), 0)
        mouseClick(hostField)
        type("news")
        mouseClick(password)
        type(secret)
        compare(wordsShown(sheet.contentItem).join(" ").indexOf(secret), -1)
        mouseClick(named(sheet.contentItem, "promptField:ssl"))
        verify(!named(sheet.contentItem, "promptField:ssl").checked, "here the switch flips at once")
        keyClick(Qt.Key_Return)
        compare(password.text, "", "the password is emptied the moment it is sent")
        compare(count("action"), 1)
        var sentAction = client.lastRequest("action")
        compare(sentAction.body.params.host, "news")
        compare(sentAction.body.params.port, 563)
        compare(sentAction.body.params.ssl, false)
        compare(sentAction.body.params.connections, 8)
        compare(sentAction.body.params.other, "x")
        compare(sentAction.body.params.promptFields, undefined)
        compare(client.timesSent(secret), 1)
        compare(holderBelow(sheet.contentItem, secret), "")
        compare(holder(sheet, secret), "")
        compare(holder(sheet.ask, secret), "")
        verify(sheet.busy)
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened, "Escape waits while it is out")
        client.actionFails("the server refused the login", client.ids.qbittorrent)
        turns()
        verify(sheet.opened)
        compare(password.text, "")
        verify(named(sheet.contentItem, "promptProblem").text.indexOf("Add provider did not work.") === 0)
        mouseClick(password)
        type(secret)
        mouseClick(submit)
        client.actionAnswers({ success: true, message: "Server added.", controlSurface: hostSurface("qbittorrent") }, client.ids.qbittorrent)
        turns()
        tryCompare(sheet, "visible", false)
        compare(holder(sheet, secret), "")
        compare(holder(sheet.ask, secret), "")
        compare(holder(store, secret), "")
    }

    // ---- a control's own line ----

    function test_action_line_says_busy_done_and_why() {
        var ask = rig.ask
        var line = make(rig.actionLineMaker, { ask: ask, busyWords: "Checking…", doneWords: "Checked." })
        verify(!line.shown)
        compare(line.height, 0)
        ask.run(function() { client.fetchExtensionStatusSummary() })
        verify(line.shown)
        compare(line.showing, "busy")
        compare(named(line, "actionLineText").text, "Checking…")
        client.statusFails("the engine is down")
        turns()
        compare(line.showing, "error")
        compare(named(line, "actionLineText").text, "Could not check. The server said: “the engine is down”.")
        var again = named(line, "actionLineTryAgain")
        verify(shown(again))
        compare(again.text, "Try again")
        waitForRendering(line)
        mouseClick(again)
        verify(ask.busy)
        client.statusArrives(client.sampleStatus())
        turns()
        compare(line.showing, "done")
        compare(named(line, "actionLineText").text, "Checked.")
        // A standing line with its own button.
        var pressed = 0
        var waiting = make(rig.actionLineMaker, { words: "Finish connecting in your browser.", wordsBusy: true,
                                                  buttonWords: "Cancel", buttonName: "addonSetupCancel" })
        waiting.buttonPressed.connect(function() { pressed += 1 })
        compare(waiting.showing, "words")
        compare(named(waiting, "actionLineText").text, "Finish connecting in your browser.")
        mouseClick(named(waiting, "addonSetupCancel"))
        compare(pressed, 1)
    }

    // ---- a setting's row ----

    function test_switch_and_choice_move_only_when_the_server_took_them() {
        open(client.ids.localChannels, localChannels(false, 3))
        var toggleRow = make(rig.fieldRowMaker, { sectionId: "ownedSettingsSeeded" })
        var held = store
        toggleRow.field = Qt.binding(function() { return fieldOf(held.surface, "showEndedEvents") })
        var selectRow = make(rig.fieldRowMaker, { sectionId: "ownedSettingsSeeded", y: 120 })
        selectRow.field = Qt.binding(function() { return fieldOf(held.surface, "guideDays") })
        compare(toggleRow.objectName, "addonField:showEndedEvents")
        compare(toggleRow.title, "Show ended events")
        compare(toggleRow.help, "Keep events that already ended in the guide.")
        var toggle = named(toggleRow, "addonToggle:showEndedEvents")
        var select = named(selectRow, "addonSelect:guideDays")
        compare(select.width, 150)
        compare(select.shown, "3 days")
        compare(toggle.checked, false)
        mouseClick(toggle)
        compare(client.lastRequest("saveSettings").body.values.showEndedEvents, true)
        compare(toggle.checked, false, "the old value, until the server has taken the new one")
        verify(toggle.busy)
        verify(!select.enabled, "one save of the page at a time")
        client.settingsSaved(localChannels(true, 3), client.ids.localChannels)
        turns()
        compare(toggle.checked, true)
        verify(!toggle.busy)
        verify(select.enabled)
        verify(shown(named(toggleRow, "rowSaved")))
        // A choice: the same.
        select.picked(7)
        compare(client.lastRequest("saveSettings").body.values.guideDays, 7)
        compare(select.value, 3)
        compare(select.shown, "3 days")
        verify(select.busy)
        verify(!toggle.enabled)
        client.settingsSaved(localChannels(true, 7), client.ids.localChannels)
        turns()
        compare(select.shown, "7 days")
        verify(!select.busy)
        // Refused: the old value stays, the reason on the row, with "Try again".
        mouseClick(toggle)
        client.saveFails("the guide is busy", client.ids.localChannels)
        turns()
        compare(toggle.checked, true)
        compare(named(toggleRow, "rowProblemText").text, "Could not save. The server said: “the guide is busy”.")
        var again = named(toggleRow, "rowTryAgain")
        verify(shown(again))
        waitForRendering(toggleRow)
        mouseClick(again)
        compare(count("saveSettings"), 4)
        verify(toggle.busy)
    }

    function test_text_field_shows_the_server_value_until_typed() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var row = make(rig.fieldRowMaker, { sectionId: "connection" })
        var held = store
        row.field = Qt.binding(function() { return fieldOf(held.surface, "host") })
        verify(row.stacked)
        var editor = named(row, "extensionControlFieldEditor_host")
        var save = named(row, "extensionControlFieldSaveButton_host")
        compare(editor.text, "qbittorrent")
        compare(save.text, "Save")
        verify(!save.enabled, "nothing typed, nothing to save")
        verify(editor.x + editor.width < save.x, "the field and its Save side by side")
        // A later answer, while untouched: the field follows it.
        verify(store.checkAgain(rig.ask))
        client.surfaceArrives(hostSurface("qb-two"), client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        turns()
        compare(editor.text, "qb-two")
        // Typed: the typed words stay through another answer.
        waitForRendering(row)
        mouseClick(editor)
        editor.selectAll()
        type("nasbox")
        compare(editor.text, "nasbox")
        verify(save.enabled)
        verify(store.checkAgain(rig.ask))
        client.surfaceArrives(hostSurface("qb-three"), client.ids.qbittorrent)
        client.secretsArrive(client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        turns()
        compare(editor.text, "nasbox")
        verify(inputOf(editor).activeFocus)
        // Escape puts the server's value back.
        keyClick(Qt.Key_Escape)
        compare(editor.text, "qb-three")
        verify(!save.enabled)
        // Typed and saved with Return; the server's value comes back with the answer.
        editor.selectAll()
        type("nasbox")
        keyClick(Qt.Key_Return)
        compare(client.lastRequest("saveSettings").body.values.host, "nasbox")
        verify(save.busy)
        compare(save.text, "Saving…")
        client.settingsSaved(hostSurface("nasbox.local"), client.ids.qbittorrent)
        turns()
        compare(editor.text, "nasbox.local")
        verify(save.done)
        verify(!save.enabled || save.done)
        // A required field left empty: said under the field, nothing sent.
        editor.selectAll()
        keyClick(Qt.Key_Backspace)
        keyClick(Qt.Key_Return)
        compare(named(row, "rowProblemText").text, "Enter Host.")
        compare(count("saveSettings"), 1)
    }

    function test_secret_and_read_only_rows() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var asked = []
        var saved = make(rig.fieldRowMaker, { sectionId: "connection", field: fieldOf(store.surface, "webPassword") })
        saved.secretAsked.connect(function(field, ask) { asked.push({ id: field.id, ask: ask }) })
        compare(saved.objectName, "addonField:webPassword")
        compare(named(saved, "addonFieldValue:webPassword").text, "Saved")
        var replace = named(saved, "addonFieldReplace:webPassword")
        compare(replace.text, "Replace…")
        mouseClick(replace)
        compare(asked.length, 1)
        compare(asked[0].id, "webPassword")
        verify(asked[0].ask === saved.ask)
        var notSet = make(rig.fieldRowMaker, { sectionId: "connection", field: fieldOf(store.surface, "apiToken"), y: 100 })
        compare(named(notSet, "addonFieldValue:apiToken").text, "Not set")
        compare(named(notSet, "addonFieldReplace:apiToken").text, "Add…")
        var readOnly = make(rig.fieldRowMaker, { sectionId: "connection", field: fieldOf(store.surface, "mode"), y: 200 })
        compare(named(readOnly, "addonFieldValue:mode").text, "Fast")
        compare(findChild(readOnly, "addonSelect:mode"), null)
        var seen = make(rig.fieldRowMaker, { sectionId: "connection", field: fieldOf(store.surface, "seen"), y: 300 })
        compare(named(seen, "addonFieldValue:seen").text, "On")
        compare(findChild(seen, "addonToggle:seen"), null)
        compare(wordsShown(seen).indexOf("Read only"), -1)
    }

    // ---- a list's row and its buttons ----

    function test_row_button_busy_then_done_or_back_with_the_reason() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var entity = hostSurface("qbittorrent").sections[1].entities[0]
        var row = make(rig.entityRowMaker, { form: "entity", sectionId: "queue", rowId: entity.id, title: entity.title,
                                             lead: entity.subtitle, details: entity.details, actions: entity.actions })
        var other = make(rig.entityRowMaker, { form: "entity", sectionId: "queue", rowId: "e2", title: "Iron.Meadow",
                                               lead: "Stalled", details: [], y: 100,
                                               actions: [{ id: "pause_item", label: "Pause", kind: "secondary" }] })
        var runs = []
        row.runAsked.connect(function(action) { runs.push(action.id); store.runAction(row.ask, action) })
        var held = store
        row.doneWords = Qt.binding(function() { return held.doneWordsFor("pause_item") })
        compare(row.objectName, "addonEntity:queue:e1")
        compare(row.height, 58)
        var said = wordsShown(row)
        verify(said.indexOf("Ember.Street.S01E05") >= 0)
        verify(said.indexOf("Downloading · 18%") >= 0)
        verify(said.indexOf("Category: tv  ·  Size: 2.1 GiB") >= 0)
        var button = named(row, "addonEntityAction:queue:e1")
        compare(button.text, "Pause")
        var more = named(row, "addonEntityMore:queue:e1")
        compare(more.items.length, 2)
        compare(more.items[1].text, "Remove")
        verify(more.items[1].destructive)
        mouseClick(button)
        compare(runs, ["pause_item"])
        verify(button.busy)
        verify(!named(other, "addonEntityAction:queue:e2").enabled, "one button of the page at a time")
        client.actionFails("item not found", client.ids.qbittorrent)
        turns()
        verify(!button.busy)
        var line = named(row, "addonEntityLine:queue:e1")
        verify(shown(line))
        compare(named(line, "actionLineText").text, "Pause did not work. The server said: “item not found”.")
        verify(row.height > 58, "the reason has its own room on the row")
        var again = named(line, "actionLineTryAgain")
        waitForRendering(row)
        mouseClick(again)
        compare(count("action"), 2)
        verify(button.busy)
        client.actionAnswers({ success: true, message: "Paused.", controlSurface: hostSurface("qbittorrent") }, client.ids.qbittorrent)
        turns()
        verify(button.done)
        compare(named(line, "actionLineText").text, "Paused.")
        // More's actions reach the page the same way.
        more.picked("recheck_item")
        compare(runs, ["pause_item", "recheck_item"])
    }

    function test_rows_keep_their_object_when_their_values_change() {
        rig.entityModel.setItems([
            { id: "e1", title: "One", subtitle: "Downloading · 18%", details: ["a"], actions: [{ id: "p", label: "Pause", kind: "secondary" }] },
            { id: "e2", title: "Two", subtitle: "Stalled", details: ["b"], actions: [{ id: "p", label: "Pause", kind: "secondary" }] },
            { id: "e3", title: "Three", subtitle: "Paused", details: ["c"], actions: [{ id: "r", label: "Resume", kind: "secondary" }] }])
        var first = rig.entityRepeater.itemAt(0), second = rig.entityRepeater.itemAt(1), third = rig.entityRepeater.itemAt(2)
        compare(second.objectName, "addonEntity:queue:e2")
        rig.entityModel.setItems([
            { id: "e1", title: "One", subtitle: "Downloading · 18%", details: ["a"], actions: [{ id: "p", label: "Pause", kind: "secondary" }] },
            { id: "e2", title: "Two", subtitle: "Downloading · 40%", details: ["b"], actions: [{ id: "p", label: "Pause", kind: "secondary" }] },
            { id: "e3", title: "Three", subtitle: "Paused", details: ["c"], actions: [{ id: "r", label: "Resume", kind: "secondary" }] }])
        verify(rig.entityRepeater.itemAt(0) === first)
        verify(rig.entityRepeater.itemAt(1) === second)
        verify(rig.entityRepeater.itemAt(2) === third)
        verify(wordsShown(second).indexOf("Downloading · 40%") >= 0)

        // A field being typed in keeps its words and the keyboard when another row's value changes.
        function field(id, value) {
            return { id: id, label: id, description: "", fieldType: "text", value: value, required: false,
                     readonly: false, secret: false, options: [] }
        }
        rig.fieldModel.setItems([{ id: "host", field: field("host", "one") }, { id: "path", field: field("path", "/a") }])
        var hostRow = rig.fieldRepeater.itemAt(0)
        var editor = named(hostRow, "extensionControlFieldEditor_host")
        waitForRendering(editor)
        mouseClick(editor)
        editor.selectAll()
        type("typed")
        rig.fieldModel.setItems([{ id: "host", field: field("host", "one") }, { id: "path", field: field("path", "/b") }])
        verify(rig.fieldRepeater.itemAt(0) === hostRow)
        compare(editor.text, "typed")
        verify(inputOf(editor).activeFocus)
        compare(named(rig.fieldRepeater.itemAt(1), "extensionControlFieldEditor_path").text, "/b")
    }

    function test_saved_key_row_and_extra_row() {
        var key = make(rig.entityRowMaker, { form: "key", rowId: "geek", title: "Key for NZBGeek", line: "Added 30 Nov" })
        var replaced = [], removed = []
        key.replaceAsked.connect(function(id) { replaced.push(id) })
        key.removeAsked.connect(function(id) { removed.push(id) })
        compare(key.objectName, "addonKey:geek")
        var said = wordsShown(key)
        verify(said.indexOf("Key for NZBGeek") >= 0)
        verify(said.indexOf("Added 30 Nov") >= 0)
        verify(said.indexOf("Saved") >= 0)
        var replace = named(key, "addonKeyReplace:geek")
        var remove = named(key, "addonKeyRemove:geek")
        compare(replace.text, "Replace…")
        compare(remove.text, "Remove…")
        verify(replace.x < remove.x)
        mouseClick(replace)
        mouseClick(remove)
        compare(replaced, ["geek"])
        compare(removed, ["geek"])

        var extra = make(rig.entityRowMaker, { form: "extra", rowId: "stack.98a1d7b3.nzbgeek", title: "NZBGeek", y: 100,
                                               line: "Add your NZBGeek account to Prowlarr for more Usenet search results.",
                                               statusWords: "Not set up", statusTone: "quiet", actionWords: "Add key" })
        var added = []
        extra.extraAsked.connect(function(id) { added.push(id) })
        compare(extra.objectName, "addonExtra:stack.98a1d7b3.nzbgeek")
        said = wordsShown(extra)
        verify(said.indexOf("NZBGeek") >= 0)
        verify(said.indexOf("Not set up") >= 0)
        var add = named(extra, "addonExtraAction:stack.98a1d7b3.nzbgeek")
        compare(add.text, "Add key")
        compare(add.variant, "secondary")
        mouseClick(add)
        compare(added, ["stack.98a1d7b3.nzbgeek"])
        extra.note = "The key is saved. Could not turn it on."
        verify(wordsShown(extra).indexOf("The key is saved. Could not turn it on.") >= 0)

        var empty = make(rig.entityRowMaker, { form: "empty", sectionId: "servers", title: "No servers yet.", y: 200 })
        compare(empty.objectName, "addonSectionEmpty:servers")
        compare(empty.height, 52)
        compare(wordsShown(empty), ["No servers yet."])
    }

    // ---- a part of a set, a value, a notice ----

    function test_part_row_says_its_word_and_sentence_and_opens() {
        var row = make(rig.partRowMaker, { extensionId: "stack.98a1d7b3.prowlarr", title: "Prowlarr",
                                           line: "Working normally.", statusWords: "Ready", statusTone: "good" })
        var opened = []
        row.opened.connect(function(id) { opened.push(id) })
        compare(row.objectName, "addonPart:stack.98a1d7b3.prowlarr")
        compare(row.height, 58)
        var said = wordsShown(row)
        compare(said, ["Prowlarr", "Working normally.", "Ready"])
        verify(!/\d/.test(said.join(" ")), "no counts")
        compare(row.Accessible.name, "Prowlarr, Ready")
        mouseClick(row)
        compare(opened, ["stack.98a1d7b3.prowlarr"])
        row.forceActiveFocus()
        verify(shown(named(row, "partRowRing")))
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(opened.length, 3)
    }

    function test_value_row_and_notice_line() {
        var value = make(rig.valueRowMaker, { valueId: "downloadRate", label: "Download rate", value: "15.1 MiB/s" })
        compare(value.objectName, "addonValue:downloadRate")
        compare(value.height, 40)
        var shownValue = named(value, "valueRowValue")
        compare(shownValue.text, "15.1 MiB/s")
        compare(Math.round(shownValue.mapToItem(value, shownValue.width, 0).x), 376 - 18)
        var number = make(rig.valueRowMaker, { label: "Active items", value: 4, y: 50 })
        compare(named(number, "valueRowValue").text, "4")

        var notice = make(rig.noticeMaker, { sectionId: "backups", code: "no_backups", severity: "warning",
                                             title: "No backups yet", message: "Make one before changing its settings.",
                                             action: { id: "backup_now", label: "Back up now", kind: "secondary" }, y: 120 })
        var runs = []
        notice.runAsked.connect(function(action) { runs.push(action.id) })
        compare(notice.objectName, "addonNotice:backups:no_backups")
        var said = wordsShown(notice)
        verify(said.indexOf("No backups yet") >= 0)
        verify(said.indexOf("Make one before changing its settings.") >= 0)
        compare(named(notice, "noticeIcon").name, "warning")
        compare(String(named(notice, "noticeIcon").color), String(Glasshouse.Tokens.orange))
        var button = named(notice, "addonNoticeAction:backups:no_backups")
        compare(button.text, "Back up now")
        mouseClick(button)
        compare(runs, ["backup_now"])
        var calm = make(rig.noticeMaker, { sectionId: "a", code: "b", severity: "info", title: "Heads up", message: "", y: 260 })
        compare(named(calm, "noticeIcon").name, "info")
        verify(!shown(named(calm, "addonNoticeAction:a:b")), "no action, no button")
    }

    // ---- what is drawn: plain words, whole on hover, the keyboard ----

    function secretField(value) {
        return { id: "tok", label: "Token", description: "", fieldType: "password", value: value, required: false,
                 readonly: true, secret: true, options: [] }
    }
    // A key the server marks read-only says "Saved" or "Not set", never the server's own marker.
    function test_a_read_only_secret_says_saved_without_a_button() {
        var row = make(rig.fieldRowMaker, { sectionId: "connection", field: secretField("saved") })
        compare(named(row, "addonFieldValue:tok").text, "Saved")
        verify(findChild(row, "addonFieldReplace:tok") === null || !shown(findChild(row, "addonFieldReplace:tok")))
        row.field = secretField(null)
        compare(named(row, "addonFieldValue:tok").text, "Not set")
    }

    // A long value that cannot be changed here takes at most half the row, cut in the middle,
    // whole on hover and for a screen reader.
    function test_a_long_read_only_value_takes_at_most_half_the_row() {
        var path = "/srv/" + new Array(26).join("volume/") + "downloads/complete"
        verify(path.length > 150)
        var row = make(rig.fieldRowMaker, { sectionId: "connection",
                                            field: { id: "path", label: "Where it keeps its files", description: "",
                                                     fieldType: "text", value: path, required: false, readonly: true,
                                                     secret: false, options: [] } })
        var value = named(row, "addonFieldValue:path")
        verify(value.width <= 372, "at most half the row: " + value.width)
        verify(named(row, "rowTitle").width >= 300, "the title keeps its room: " + named(row, "rowTitle").width)
        verify(value.truncated)
        compare(value.elide, Text.ElideMiddle)
        verify(String(row.Accessible.description).indexOf(path) >= 0, "a screen reader hears the whole value")
        mouseMove(value, 10, value.height / 2)
        tryVerify(function() { return value.ToolTip.visible }, 2000, "the whole value on hover")
        compare(value.ToolTip.text, path)
        mouseMove(rig.area, 990, 750)
    }

    // A row's title and line, a value and a part's name, cut, are whole on hover.
    function test_cut_rows_and_values_are_whole_on_hover() {
        var cut = new Array(6).join("Ember.Street.S01E05.1080p.WEB.x264-STANDIN.") + "end"
        var row = make(rig.entityRowMaker, { form: "entity", sectionId: "queue", rowId: "e9", title: cut, lead: "Downloading",
                                             details: [cut], actions: [{ id: "p", label: "Pause", kind: "secondary" }] })
        var title = named(row, "entityRowTitle"), line = named(row, "entityRowLine")
        verify(title.truncated)
        verify(line.truncated)
        mouseMove(title, 20, title.height / 2)
        tryVerify(function() { return title.ToolTip.visible }, 2000, "the whole title on hover")
        compare(title.ToolTip.text, cut)
        mouseMove(line, 20, line.height / 2)
        tryVerify(function() { return line.ToolTip.visible }, 2000, "the whole line on hover")
        compare(line.ToolTip.text, cut)
        var value = make(rig.valueRowMaker, { valueId: "x", label: "Path", value: cut, y: 100 })
        var shownValue = named(value, "valueRowValue")
        verify(shownValue.truncated)
        mouseMove(shownValue, 10, shownValue.height / 2)
        tryVerify(function() { return shownValue.ToolTip.visible }, 2000, "the whole value on hover")
        compare(shownValue.ToolTip.text, cut)
        var part = make(rig.partRowMaker, { extensionId: "p", title: cut, line: cut, statusWords: "Ready", y: 200 })
        var partTitle = named(part, "partRowTitle")
        verify(partTitle.truncated)
        mouseMove(partTitle, 20, partTitle.height / 2)
        tryVerify(function() { return partTitle.ToolTip.visible }, 2000, "the whole name on hover")
        compare(partTitle.ToolTip.text, cut)
        mouseMove(rig.area, 990, 750)
        // Not cut: no tooltip.
        row.title = "Short"
        mouseMove(title, 10, title.height / 2)
        wait(900)
        verify(!title.ToolTip.visible)
        mouseMove(rig.area, 990, 750)
    }

    // The details' toggle says whether it is open.
    function test_the_details_toggle_says_whether_it_is_open() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var details = make(rig.detailsMaker)
        var toggle = named(details, "addonDetailsToggle")
        verify(toggle.Accessible.checkable)
        verify(!toggle.Accessible.checked)
        mouseClick(toggle)
        verify(details.open)
        verify(toggle.Accessible.checked)
        mouseClick(toggle)
        verify(!toggle.Accessible.checked)
    }

    // A long section title is cut before the section's own buttons.
    function test_a_long_section_title_is_cut_before_its_buttons() {
        var title = new Array(5).join("The queue of everything this downloader holds ")
        verify(title.length > 120)
        var section = make(rig.sectionMaker, { sectionId: "queue", title: title,
                                               actions: [{ id: "pause_all", label: "Pause all", kind: "secondary" },
                                                         { id: "resume_all", label: "Resume all", kind: "secondary" }] })
        waitForRendering(section)
        var said = named(section, "sectionTitle")
        var first = named(section, "addonSectionAction:queue:pause_all")
        verify(said.mapToItem(section, said.width, 0).x <= first.mapToItem(section, 0, 0).x,
               "the title ends before the buttons: " + said.mapToItem(section, said.width, 0).x + " and " + first.mapToItem(section, 0, 0).x)
        verify(said.truncated)
    }

    // A required choice left empty says so and sends nothing.
    function test_a_required_choice_left_empty_says_so() {
        var sent = 0
        var sheet = make(rig.promptSheetMaker)
        sheet.start({ action: { id: "add", label: "Add", kind: "primary",
                                params: { promptFields: [{ id: "kind", label: "Kind", description: "", fieldType: "select", value: null,
                                                           required: true, readonly: false, secret: false,
                                                           options: [{ value: "a", label: "A" }, { value: "b", label: "B" }] }] } },
                      send: function(ask, values) { sent += 1; return false } })
        tryCompare(sheet, "opened", true)
        mouseClick(named(sheet.contentItem, "promptSubmit"))
        compare(sent, 0)
        var problem = named(sheet.contentItem, "promptProblem")
        verify(shown(problem))
        compare(problem.text, "Choose Kind.")
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)
    }

    // A row's More stays live while the row is busy, its entries dimmed.
    function test_a_busy_rows_more_stays_live_with_its_entries_dimmed() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var entity = hostSurface("qbittorrent").sections[1].entities[0]
        var row = make(rig.entityRowMaker, { form: "entity", sectionId: "queue", rowId: entity.id, title: entity.title,
                                             lead: entity.subtitle, details: entity.details, actions: entity.actions })
        row.runAsked.connect(function(action) { store.runAction(row.ask, action) })
        var more = named(row, "addonEntityMore:queue:e1")
        more.picked("recheck_item")
        verify(row.ask.busy)
        verify(more.enabled, "More stays live")
        verify(more.items.every(function(one) { return one.enabled === false }), "its entries are dimmed")
        client.actionAnswers({ success: true, message: "Rechecking.", controlSurface: hostSurface("qbittorrent") }, client.ids.qbittorrent)
        turns()
        verify(more.items.every(function(one) { return one.enabled === true }))
    }

    // What was typed in a setting goes back to the server's value when the store says to forget it.
    function test_a_setting_forgets_what_was_typed() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var row = make(rig.fieldRowMaker, { sectionId: "connection" })
        var held = store
        row.field = Qt.binding(function() { return fieldOf(held.surface, "host") })
        var editor = named(row, "extensionControlFieldEditor_host")
        waitForRendering(row)
        mouseClick(editor)
        editor.selectAll()
        type("nasbox")
        verify(row.edited)
        store.forgetTyped()
        compare(editor.text, "qbittorrent")
        verify(!row.edited)
    }

    // A button that connects an account waits while the browser wait runs; every write control
    // is off once the page is locked.
    function test_buttons_wait_for_the_account_and_for_a_locked_page() {
        open(client.ids.qbittorrent, hostSurface("qbittorrent"))
        var connect = { id: "start_live_account_setup", label: "Connect account", kind: "secondary",
                        params: { accountSetup: "external" } }
        var notice = make(rig.noticeMaker, { sectionId: "a", code: "b", severity: "info", title: "Connect", message: "",
                                             action: connect })
        var row = make(rig.entityRowMaker, { form: "entity", sectionId: "s", rowId: "r1", title: "One", y: 80,
                                             actions: [connect] })
        var plain = make(rig.entityRowMaker, { form: "entity", sectionId: "s", rowId: "r2", title: "Two", y: 160,
                                               actions: [{ id: "pause_item", label: "Pause", kind: "secondary" }] })
        var setting = make(rig.fieldRowMaker, { sectionId: "connection", field: fieldOf(store.surface, "webPassword"), y: 240 })
        var buttons = [named(notice, "addonNoticeAction:a:b"), named(row, "addonEntityAction:s:r1"), named(plain, "addonEntityAction:s:r2"),
                       named(setting, "addonFieldReplace:webPassword")]
        buttons.forEach(function(one) { verify(one.enabled, one.objectName + " is live at first") })
        store.setup = { state: "waiting", words: "", setupId: "s-1", instanceId: qbCopy }
        verify(!buttons[0].enabled, "the notice's connect waits")
        verify(!buttons[1].enabled, "the row's connect waits")
        verify(buttons[2].enabled, "another button does not")
        store.setup = { state: "", words: "", setupId: "", instanceId: "" }
        verify(buttons[0].enabled && buttons[1].enabled)
        store.missing = true
        verify(store.locked)
        buttons.forEach(function(one) { verify(!one.enabled, one.objectName + " is off on a locked page") })
    }
}
