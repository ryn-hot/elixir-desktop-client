import QtQuick
import Elixir 1.0
import ".."

// The keys saved for an add-on, as its page shows them: each key's name as the add-on names it,
// the day it was added, and "Replace…" and "Remove…". Not visual.
//
// The server never sends a key's value back, only that one is saved: its id, the copy of the
// add-on it belongs to (`scopeId`), its name and when it was added. The client keeps one list of
// them for every page; this store copies the rows of the copies the page names (`scopes`) and,
// for a set's page, only the extras' keys (`onlyKeys`).
//
// A typed key is never kept here. It goes from the sheet's field to the client in the same turn,
// and the Ask that sent it keeps no way to send it again:
//     keys.replace(replacing, secretId, field.text)     // then the sheet empties its field
//     keys.remove(removing, secretId)                    // after the question
// Both go through the page's store as the page's one write, and the status is read once after.
Item {
    id: root
    visible: false

    property var text: ownWords                // the page's AddonsText
    property var scopes: []                    // the copies whose keys are shown
    property var onlyKeys: []                  // [] shows every key of those copies
    property var namesFrom: null               // the page's AddonStore: what names a key
    property var now: null                     // a Date for tests; the time now when null

    AddonsText { id: ownWords }

    // One row per key, by name: secretId (the row's key), scopeId, key (the server's name),
    // name (the add-on's), addedWords ("Added 30 Nov"), extraTitle (the set's extra whose key it
    // is, or "").
    KeyedListModel {
        id: list
        keyFields: ["secretId"]
        fields: ["secretId", "scopeId", "key", "name", "addedWords", "extraTitle"]
    }
    readonly property alias keys: list
    property int count: 0
    property bool loaded: false                // the list has been taken once in this visit
    // A copy of every key saved on a copy of an add-on, whichever page it belongs to: what an
    // action still needs is looked up here.
    property var held: []

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }

    // Copies the client's list. Not before the page's first good answer (the client may hold
    // another person's list until then), and a list the client emptied by itself (a sign-out,
    // another profile) is not taken: only the end of the page's own request may empty it.
    function take(own) {
        if (namesFrom !== null && namesFrom.answered !== true && own !== true) {
            return
        }
        var given = apiClient.extensionsSecrets
        var rows = given ? JSON.parse(JSON.stringify(given)) : []
        if (rows.length === 0 && held.length > 0 && own !== true) {
            return
        }
        var kept = []
        for (var i = 0; i < rows.length; ++i) {
            var row = rows[i]
            // The server sends the copy as scopeId; a row without it belongs to no copy.
            if (!row || said(row.scope) !== "instance" || said(row.scopeId) === "") {
                continue
            }
            kept.push({ secretId: said(row.secretId), scopeId: said(row.scopeId), key: said(row.key),
                        createdAt: said(row.createdAt) })
        }
        held = kept
        loaded = true
        show()
    }
    // The rows of the page's copies, named and in order.
    function show() {
        var wanted = listOf(scopes)
        var only = listOf(onlyKeys)
        var rows = []
        for (var i = 0; i < held.length; ++i) {
            var one = held[i]
            if (wanted.indexOf(one.scopeId) < 0 || (only.length > 0 && only.indexOf(one.key) < 0)) {
                continue
            }
            rows.push({ secretId: one.secretId, scopeId: one.scopeId, key: one.key, name: name(one.key),
                        addedWords: addedWords(one.createdAt), extraTitle: extraTitleOf(one.key) })
        }
        rows.sort(function(a, b) {
            var left = a.name.toLowerCase(), right = b.name.toLowerCase()
            return left < right ? -1 : left > right ? 1 : (a.secretId < b.secretId ? -1 : a.secretId > b.secretId ? 1 : 0)
        })
        list.setItems(rows)
        count = rows.length
    }

    function has(scopeId, key) {
        for (var i = 0; i < held.length; ++i) {
            if (held[i].scopeId === said(scopeId) && held[i].key === said(key)) {
                return true
            }
        }
        return false
    }
    // The keys of `keys` not saved on that copy, in the order given.
    function missing(scopeId, keys) {
        var out = []
        var wanted = listOf(keys)
        for (var i = 0; i < wanted.length; ++i) {
            var key = said(wanted[i])
            if (key !== "" && !has(scopeId, key) && out.indexOf(key) < 0) {
                out.push(key)
            }
        }
        return out
    }
    function namesSource() {
        return namesFrom !== null && namesFrom.namesSource ? namesFrom.namesSource : ({})
    }
    function name(key) {
        return root.text.keyName(key, namesSource())
    }
    // The title of the set's extra whose key this is, or "".
    function extraTitleOf(key) {
        var from = namesSource()
        var items = []
        if (from.item) {
            items.push(from.item)
        }
        var more = listOf(from.items)
        for (var m = 0; m < more.length; ++m) {
            items.push(more[m])
        }
        for (var i = 0; i < items.length; ++i) {
            var extras = items[i] ? listOf(items[i].optionalAddons) : []
            for (var e = 0; e < extras.length; ++e) {
                if (extras[e] && listOf(extras[e].secretKeys).indexOf(said(key)) >= 0) {
                    return said(extras[e].title)
                }
            }
        }
        return ""
    }
    function addedWords(createdAt) {
        return now instanceof Date ? root.text.addedWords(createdAt, now) : root.text.addedWords(createdAt)
    }

    // Replaces a saved key's value. `value` is the sheet's field, read at the press; nothing
    // here keeps it.
    function replace(ask, secretId, value) {
        if (!ask || said(secretId) === "" || said(value).trim() === "") {
            return false
        }
        var id = said(secretId)
        ask.failWords = root.text.keyFailWords
        ask.explain = root.text.keyFailExplainer()
        var sent = send(ask, function() { apiClient.updateSecret(id, value) }, "keyReplace", true)
        if (sent) {
            ask.again = null
            ask.retryVia = null
        }
        return sent
    }
    // Removes a saved key, after the question.
    function remove(ask, secretId) {
        if (!ask || said(secretId) === "") {
            return false
        }
        var id = said(secretId)
        ask.failWords = root.text.removeFailWords
        ask.explain = null
        return send(ask, function() { apiClient.deleteSecret(id) }, "keyRemove", false)
    }
    function send(ask, call, kind, secret) {
        var sent = namesFrom !== null ? namesFrom.write(ask, call, kind, ({}), secret) : ask.run(call)
        if (sent) {
            watch(ask)
        }
        return sent
    }
    // The list as it is at the end of this store's own press, which may be empty.
    function watch(ask) {
        var handler = function(worked, result) {
            ask.finished.disconnect(handler)
            if (worked) {
                root.take(true)
            }
        }
        ask.finished.connect(handler)
    }

    onScopesChanged: show()
    onOnlyKeysChanged: show()
    Connections {
        target: apiClient
        function onExtensionsSecretsChanged() { root.take(false) }
    }
    Connections {
        target: root.namesFrom
        ignoreUnknownSignals: true
        // The page's first good answer of a visit, or after it started anew, is the end of its
        // own read of every key: the list it brought is taken, even empty.
        function onAnsweredChanged() { root.take(root.namesFrom.answered === true) }
        function onNamesSourceChanged() { root.show() }
    }
    Component.onCompleted: take(false)
}
