import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The store of an add-on's saved keys, on the stand-in client: which keys a page shows, their
// names and the day each was added, which keys an action still needs, a key replaced and
// removed with the list read again after, and that a typed key is held by nothing once it is
// sent. The client hands its lists out as the real one does, and keeps no key's value.
TestCase {
    id: testCase
    name: "GlasshouseKeysStore"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: rigMaker
        Item {
            property alias client: apiClient
            property alias store: addon
            property alias keys: keyStore
            property alias loose: looseKeys
            property alias ask: askKey
            property alias askRemove: askRemove
            Support.AddonsClient { id: apiClient }
            Addons.AddonStore { id: addon; loadLimit: 500 }
            // The page's keys, named from the page's store.
            Addons.KeysStore { id: keyStore; namesFrom: addon; scopes: addon.keyScopes; onlyKeys: addon.keyOnly }
            // Keys with no page behind them, for the filters alone.
            Addons.KeysStore { id: looseKeys }
            Glasshouse.Ask { id: askKey; canRetry: false }
            Glasshouse.Ask { id: askRemove }
        }
    }

    property var rig: null
    property var client: null
    property var store: null
    property var keys: null
    property var loose: null

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        store = rig.store
        keys = rig.keys
        loose = rig.loose
    }

    readonly property string prowlarrCopy: "dc3eaad6-0ec7-57cb-9180-87b3498f4bbb"
    readonly property string qbCopy: "25dc0b1c-74ca-5e3b-aaf0-8bfd3984ce0b"

    function turns() {
        for (var i = 0; i < 12; ++i) {
            if (client.turn() === 0) {
                break
            }
        }
    }
    function keysShown(of) {
        var out = []
        for (var i = 0; i < of.keys.count; ++i) {
            out.push(of.keys.get(i).key)
        }
        return out
    }
    function qbSurface() {
        return { extensionId: client.ids.qbittorrent, name: "Torrent downloader", version: "1.0.0", kind: "module",
                 trustLevel: "community", enabled: true, instanceId: qbCopy, instanceName: "default",
                 status: { health: "healthy", summary: "Ready", details: [] },
                 sections: [{ id: "login", title: "Sign-in", fields: [
                     { id: "qbittorrent_password", label: "Web password", description: "", fieldType: "password",
                       value: "saved", required: false, readonly: false, secret: true, options: [] }],
                     entities: [], actions: [] }],
                 actions: [] }
    }
    function open(id, surface, secrets) {
        store.extensionId = id
        store.active = true
        client.surfaceArrives(surface || client.sampleSurface(id), id)
        client.secretsArrive(secrets || client.sampleSecrets())
        client.statusArrives(client.sampleStatus())
        if (client.newestOut(function(one) { return one.kind === "catalog" }) !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        client.forget()
    }

    function test_filters_by_scopeId() {
        loose.scopes = ["copy-a"]
        client.setAddOns({ extensionsSecrets: [
            { secretId: "1", scope: "instance", scopeId: "copy-a", key: "first_key", createdAt: "2026-11-01T10:00:00Z", rotatable: true },
            { secretId: "2", scope: "instance", scope_id: "copy-a", key: "snake_key", createdAt: "2026-11-01T10:00:00Z", rotatable: true },
            { secretId: "3", scope: "instance", scopeId: "copy-b", key: "other_copy", createdAt: "2026-11-01T10:00:00Z", rotatable: true },
            { secretId: "4", scope: "global", scopeId: "copy-a", key: "global_key", createdAt: "2026-11-01T10:00:00Z", rotatable: true }
        ] })
        compare(keysShown(loose), ["first_key"])
        compare(loose.count, 1)
        verify(loose.loaded)
        compare(loose.keys.get(0).name, "First key")
        verify(loose.has("copy-b", "other_copy"))
        verify(!loose.has("copy-a", "snake_key"))
        verify(!loose.has("copy-a", "global_key"))
    }

    function test_only_keys_of_extras_on_a_set() {
        var secrets = client.sampleSecrets().concat([
            { secretId: "geek", scope: "instance", scopeId: prowlarrCopy, key: "indexer.nzbgeek.api_key",
              createdAt: "2026-11-30T09:00:00Z", rotatable: true }])
        open(client.ids.arrStack, null, secrets)
        compare(JSON.stringify(store.keyScopes), JSON.stringify([prowlarrCopy]))
        compare(keysShown(keys), ["indexer.nzbgeek.api_key"])
        compare(keys.keys.get(0).name, "Key for NZBGeek")
        compare(keys.keys.get(0).extraTitle, "NZBGeek")
        compare(keys.keys.get(0).secretId, "geek")
        // Prowlarr's own key is on its own page, not on the set's.
        verify(keys.has(prowlarrCopy, "api_key"))
    }

    function test_missing_keeps_order() {
        client.setAddOns({ extensionsSecrets: client.sampleSecrets() })
        compare(loose.missing(prowlarrCopy, ["c_key", "api_key", "b_key"]), ["c_key", "b_key"])
        compare(loose.missing(prowlarrCopy, ["api_key"]), [])
        compare(loose.missing("no-such-copy", ["api_key"]), ["api_key"])
    }

    function test_replace_and_remove_follow_with_the_list() {
        open(client.ids.qbittorrent, qbSurface())
        // By name: "Qbittorrent username", then the field's own label "Web password".
        compare(keysShown(keys), ["qbittorrent_username", "qbittorrent_password"])
        compare(keys.keys.get(keys.keys.indexOfKey("7a33ede5-ca9e-5aa3-b803-1802d2ef34e1")).name, "Web password")
        verify(keys.replace(rig.ask, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", "new-SECRET-1"))
        var patch = client.lastRequest("updateSecret")
        compare(patch.method, "PATCH")
        compare(patch.path, "/api/v1/extensions/secrets/7a33ede5-ca9e-5aa3-b803-1802d2ef34e1")
        compare(patch.body.value, "<hidden>")
        client.secretUpdated()
        compare(client.lastRequest("secrets").path, "/api/v1/extensions/secrets")
        client.secretsArrive(client.sampleSecrets())
        turns()
        verify(rig.ask.done)
        compare(keys.count, 2)
        verify(keys.remove(rig.askRemove, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1"))
        compare(client.lastRequest("deleteSecret").method, "DELETE")
        client.secretDeleted()
        client.secretsArrive(client.sampleSecrets().filter(function(one) { return one.secretId !== "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1" }))
        turns()
        compare(keys.count, 1)
        compare(keysShown(keys), ["qbittorrent_username"])
        // The last key removed: an empty list from the store's own press is taken.
        verify(keys.remove(rig.askRemove, "976eef9f-76b0-5da5-858d-52233f54f3e3"))
        client.secretDeleted()
        client.secretsArrive([])
        turns()
        compare(keys.count, 0)
    }

    function test_emptied_list_not_taken() {
        open(client.ids.qbittorrent, qbSurface())
        compare(keys.count, 2)
        client.selectProfile("profile-2", "")
        turns()
        compare(client.extensionsSecrets.length, 0)
        compare(keys.count, 2)
    }

    function test_added_words() {
        loose.scopes = [prowlarrCopy, qbCopy]
        loose.now = new Date(2026, 10, 30, 12, 0, 0)
        client.setAddOns({ extensionsSecrets: client.sampleSecrets().concat([
            { secretId: "old", scope: "instance", scopeId: qbCopy, key: "older_key", createdAt: "2025-10-30T12:00:00Z", rotatable: true }]) })
        compare(loose.keys.get(loose.keys.indexOfKey("e91f36d5-bf1f-585a-b6af-a56c9babe26c")).addedWords, "Added 30 Oct")
        compare(loose.keys.get(loose.keys.indexOfKey("old")).addedWords, "Added 30 Oct 2025")
        compare(loose.addedWords("2026-11-30T12:00:00Z"), "Added 30 Nov")
    }

    // Every property of an object, as text, that holds `value`; "" when none does.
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

    function test_typed_key_never_readable_after_save() {
        var typed = "pa55-WORD-xyz-9"
        open(client.ids.qbittorrent, qbSurface())
        verify(keys.replace(rig.ask, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", typed))
        compare(rig.ask.again, null)
        compare(holder(store, typed), "")
        compare(holder(keys, typed), "")
        compare(holder(rig.ask, typed), "")
        client.secretUpdated()
        client.secretsArrive(client.sampleSecrets())
        turns()
        compare(holder(store, typed), "")
        compare(holder(keys, typed), "")
        compare(holder(rig.ask, typed), "")
        verify(!rig.ask.offersRetry)
        compare(client.timesSent(typed), 1)
        compare(JSON.stringify(client.requests).indexOf(typed), -1)
        compare(JSON.stringify(client.calls).indexOf(typed), -1)
        // A key sent before an action is held by nothing either.
        var action = { id: "connect", label: "Connect", secretScopeInstanceId: prowlarrCopy,
                       secretKeys: ["indexer.x.api_key"], requiredFields: ["api_key"] }
        var second = "an0ther-KEY-7"
        verify(store.keysThenRun(rig.ask, action, [{ key: "indexer.x.api_key", value: second }], ({})))
        compare(holder(store, second), "")
        compare(holder(keys, second), "")
        compare(holder(rig.ask, second), "")
        compare(client.timesSent(second), 1)
    }

    // The Ask keeps only a function made apart from the press to word a failure; it still words
    // it the same.
    function test_a_failed_replace_words_its_failure() {
        open(client.ids.qbittorrent, qbSurface())
        verify(keys.replace(rig.ask, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", "first-SECRET-1"))
        verify(typeof rig.ask.explain === "function")
        client.secretFails("secret already exists", undefined, { status: 409, code: "conflict" })
        turns()
        compare(rig.ask.error, store.text.keyExistsWords)
        verify(keys.replace(rig.ask, "7a33ede5-ca9e-5aa3-b803-1802d2ef34e1", "second-SECRET-2"))
        client.secretFails("database is locked", undefined, { status: 500 })
        turns()
        compare(rig.ask.error, store.text.keyFailed({ failures: [{ endpoint: "/api/v1/extensions/secrets/x", message: "database is locked" }] }))
        verify(rig.ask.error.indexOf(store.text.keyFailWords) === 0)
    }

    // A sign-in that comes back on the same server, for a person who has no keys: the page reads
    // anew and its own read's empty list is taken, not the last person's kept.
    function test_a_sign_in_that_comes_back_takes_the_new_list() {
        open(client.ids.qbittorrent, qbSurface())
        compare(keys.count, 2)
        client.signOut()
        turns()
        compare(keys.count, 2)
        client.forget()
        client.authToken = "token-2"
        compare(client.newestOut(function(one) { return one.kind === "secrets" }) !== null, true)
        client.surfaceArrives(qbSurface(), client.ids.qbittorrent)
        client.secretsArrive([])
        client.statusArrives(client.sampleStatus())
        if (client.newestOut(function(one) { return one.kind === "catalog" }) !== null) {
            client.catalogArrives(client.sampleCatalog())
        }
        turns()
        compare(store.phase, "ready")
        compare(keys.count, 0)
    }
}
