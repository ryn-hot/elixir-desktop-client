import QtQuick
import Elixir 1.0
import ".."
import "../settings"
import "../Plain.js" as Plain

// What one add-on's page shows, and everything a press on it sends. Not visual.
//
// The server draws the page for an add-on itself: its sections, their settings, rows and
// notices, and its buttons. The client keeps that page in ONE slot for the whole app, and every
// read, save and button of any add-on's page takes a number from one counter: only the newest
// answer is kept, an older one is thrown away while its request still ends well. So this store
// keeps its own copy (`surface`) and takes the slot only when it holds this add-on, and only
// once the page's own first read has ended well: before that the slot may hold another
// person's or another server's answer.
//
// The page binds to the plain values below and calls the functions; each press runs through the
// Ask of the control that was pressed, so the answer and its failure belong to that control and
// are matched by the Ask's request ticket, never by an address:
//     store.saveField(switching, field, wanted)
//     var road = store.runAction(pressing, action)      // then opens what road.road asks for
//
// One save or button of the page at a time (`writing`); no read of the page goes while one is
// out, since the read would take the newest number and the save's own answer would be thrown
// away. After a save, a button, a key replaced or removed, an extra turned on and a copy turned
// on, the status is read once, because the header's word comes from the status and not from the
// page. The page is read again every 2.5 seconds only while the add-on is busy with something and
// the page is in sight, and once each time the page comes back into sight.
//
// A typed key or password is never kept here: it goes from the sheet's field to the client in
// the same turn, and the Ask that sent it keeps no way to send it again.
Item {
    id: root
    visible: false

    // ---- handed in by the page ----
    property string extensionId: ""
    property string instanceId: ""             // "" unless the opener named a copy
    property var text: ownWords                // the page's AddonsText
    property bool active: false                // the page in sight, and signed in
    property var stackView: null
    property var page: null                    // the page itself, to tell whether it is on top
    property var keysStore: null               // the page's KeysStore, for the keys an action needs
    // How long a read is waited for. The app's requests have no limit of their own.
    property int loadLimit: 60000
    // How long a save or a button is waited for when no Ask is left to wait for it: just over
    // the longest an Ask of the page waits, so a live Ask always gives up first.
    property int writeLimit: 610000
    // Opens an address in the outside browser. Swapped by tests.
    property var openExternally: function(address) { Qt.openUrlExternally(address) }
    property string addonPageUrl: Qt.resolvedUrl("AddonPage.qml")
    property string storePageUrl: Qt.resolvedUrl("StorePage.qml")

    AddonsText { id: ownWords }

    // ---- what the page shows ----
    // loading | ready | failed (the first read failed) | refusedOwner (403) | refusedSetUp (409)
    // | gone (removed from this page)
    property string phase: "loading"
    property string failure: ""                // why the first read failed, in plain words
    // The first read failed and the status it brought does not list the add-on: the page says
    // it is gone in place of the failure, with nothing to try again.
    property bool lost: false
    // Under the refusal panel's "Check again" when its read failed without a refusal.
    property string checkWords: ""
    property var surface: null                 // this page's own copy of its add-on's page
    property var item: null                    // a copy of its status item
    property var catalogRow: null              // a copy of its row of the installed add-ons
    property var statusItems: []               // a copy of every status item, as last taken
    property bool missing: false               // the status no longer lists it
    // A set's page stays a set's page once it is gone: what it last showed is kept.
    property bool isSet: false
    // Nothing on the page may be pressed: a save or button is out, or the add-on is gone.
    readonly property bool locked: writing || phase === "gone" || missing
    property string name: ""
    property string line: ""                   // the add-on's own line, from the catalogue
    property bool removing: false
    property var status: root.text.statusOf(null, ({}))
    property var whatsWrong: root.text.whatsWrongOf(null, null, false)
    property var headerActions: []             // at most two of the page's own buttons
    property var detailActions: []             // the page's buttons that belong in the details
    property var menu: []                      // More: [{ id, text, destructive, enabled }]
    property string ownPageUrl: ""             // the app's own page, when the add-on has one
    property var instanceIds: []               // its copies, once the details were opened
    property var copyRows: []                  // the same copies as [{ id, name }]
    property bool copiesDoubted: false         // a copy's switch was refused: read the copies first
    property var secretFieldIds: []
    property var keyScopes: []                 // the copies whose keys the page shows
    property var keyOnly: []                   // for a set: only the extras' keys
    property string usesWords: ""
    property bool workGoingOn: false
    readonly property string goneLine: phase === "gone" || missing ? root.text.goneWords : ""
    // What names a saved key: the status item, every status item and the page.
    readonly property var namesSource: ({ item: root.item, items: root.statusItems, surface: root.surface })

    KeyedListModel {
        id: leftList
        keyFields: ["id"]
        fields: ["id", "title", "isAccount", "fields", "entities", "notices", "actions", "emptyWords", "countWords", "note"]
    }
    KeyedListModel {
        id: rightList
        keyFields: ["id"]
        fields: ["id", "title", "isAccount", "fields", "entities", "notices", "actions", "emptyWords", "countWords", "note"]
    }
    KeyedListModel {
        id: detailList
        keyFields: ["id"]
        fields: ["id", "title", "isAccount", "fields", "entities", "notices", "actions", "emptyWords", "countWords", "note"]
    }
    KeyedListModel { id: metricList; keyFields: ["id"]; fields: ["id", "label", "value"] }
    KeyedListModel { id: partList; keyFields: ["id"]; fields: ["id", "name", "statusWords", "statusTone", "line"] }
    KeyedListModel {
        id: extraList
        keyFields: ["id"]
        fields: ["id", "title", "description", "statusWords", "statusTone", "buttonWords", "missingKeys", "action"]
    }
    readonly property alias leftSections: leftList
    readonly property alias rightSections: rightList
    readonly property alias detailSections: detailList
    readonly property alias metrics: metricList
    readonly property alias parts: partList
    readonly property alias extras: extraList

    // ---- what is out ----
    property double readTicket: 0
    property string readKind: ""               // load | look | work | settle
    property double writeTicket: 0
    property string writeKind: ""
    readonly property bool writing: writeTicket !== 0
    property bool settling: false              // reading the page again after an answer thrown away
    property double statusTicket: 0
    property bool statusAgain: false
    property double detailsTicket: 0
    property bool detailsAsked: false
    property bool answered: false              // this visit has had a good answer
    property bool visited: false
    property var lostReads: []                 // reads given up on, whose answer may still come

    // The server's sentence for the button that ran last: { actionId, words }.
    property var actionDone: ({ actionId: "", words: "" })
    property string actionOut: ""

    // Connecting an account in the browser: state "" | starting | waiting | done | ranOut | failed.
    property var setup: ({ state: "", words: "", setupId: "", instanceId: "" })
    property double setupTicket: 0
    property int setupMisses: 0
    property bool readAfterSetup: false
    // Why a connect the server started did not open the browser; said on the press's own line
    // when its ticket ends.
    property string connectSaid: ""
    property bool wasSignedOut: false

    // An extra turned on: the step it is at ("" | keys | catalog | turnOn | settingUp), and words
    // for its row when it could not be done after its key was stored.
    property string extraStep: ""
    property var extraNote: ({ extensionId: "", words: "" })

    signal keysStored(var action)              // the keys an action needed are stored
    signal confirmWanted(var action, var params)    // stored; now the action asks its question
    signal extraFinished(string extensionId, bool ok)
    signal signedOut()                         // close every sheet and empty its fields
    // Another person or profile, or a sign-out: every typed key and changed field goes, and
    // every sheet closes.
    signal forgetTyped()

    readonly property alias workTimer: workTimer
    readonly property alias setupTimer: setupTimer
    readonly property alias setupDoneTimer: setupDoneTimer

    // ---- small helpers ----

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function copy(value) {
        if (value === undefined || value === null) {
            return null
        }
        return JSON.parse(JSON.stringify(value))
    }
    function refused() {
        return phase === "refusedOwner" || phase === "refusedSetUp"
    }
    function isStoreId(id) {
        return said(id).indexOf("elx:") === 0
    }
    // An Ask that ran a server button before keeps that button's patience and limit; a press of
    // another kind under it waits as long as an Ask does by itself.
    function plainWait(ask) {
        ask.patience = 0
        ask.limit = 600000
    }
    // Whether the status read of a finished ticket failed.
    function statusFailedIn(result) {
        var failures = result && result.failures ? result.failures : []
        for (var i = 0; i < failures.length; ++i) {
            if (said(failures[i].endpoint).indexOf("/extensions/status-summary") >= 0) {
                return true
            }
        }
        return false
    }
    function lists(items, id) {
        var given = listOf(items)
        for (var i = 0; i < given.length; ++i) {
            if (given[i] && said(given[i].extensionId) === said(id)) {
                return true
            }
        }
        return false
    }
    // The name of the set a part belongs to, from the status items as last taken.
    function setNameOf(one) {
        var bundle = one ? said(one.bundleId) : ""
        for (var i = 0; bundle !== "" && i < statusItems.length; ++i) {
            if (statusItems[i] && said(statusItems[i].extensionId) === bundle) {
                return said(statusItems[i].name)
            }
        }
        return ""
    }
    // The head's word for an add-on that is gone: none. The gone line says why.
    function goneStatus() {
        return { words: "", tone: "quiet", group: "gone", action: "", actionWords: "", actionStyle: "" }
    }
    // The connect button of an account, while the browser wait it began is still going.
    function waitsForAccount(action) {
        if (setup.state !== "starting" && setup.state !== "waiting") {
            return false
        }
        return !!action && !!action.params && said(action.params.accountSetup).toLowerCase() === "external"
    }

    // ---- reading ----

    // The first read of a visit, and "Try again" and "Check again": the page, the keys (all of
    // them, so the shared list stays whole for every page), the status, and the catalogue when
    // it does not hold this add-on yet. Nothing when signed out, while a read or a write is out,
    // or once the add-on is gone.
    function load() {
        return read("load", null)
    }
    // "Check again" from More, under the header's Ask.
    function checkAgain(ask) {
        if (!ask) {
            return load()
        }
        ask.failWords = root.text.checkFailWords
        ask.explain = null
        plainWait(ask)
        ask.retryVia = function() { return root.checkAgain(ask) }
        var sent = read("load", ask)
        if (sent) {
            watchCheck(ask)
        }
        return sent
    }
    // A "Check again" that finds the add-on gone says nothing on its own line and offers no
    // "Try again": the gone line says why.
    function watchCheck(ask) {
        var handler = function(worked, result) {
            ask.finished.disconnect(handler)
            root.quietIfGone(ask)
            Qt.callLater(function() { root.quietIfGone(ask) })
        }
        ask.finished.connect(handler)
    }
    function quietIfGone(ask) {
        if (ask && !ask.busy && ask.error !== "" && (missing || lost)) {
            ask.again = null
            ask.retryVia = null
            ask.clear()
        }
    }
    function catalogueHolds() {
        var installed = listOf(apiClient.extensionsInstalled)
        for (var i = 0; i < installed.length; ++i) {
            if (installed[i] && said(installed[i].extension_id) === extensionId) {
                return true
            }
        }
        return false
    }
    function fetchSurface() {
        if (instanceId !== "") {
            apiClient.fetchExtensionControlSurfaceForInstance(extensionId, instanceId)
        } else {
            apiClient.fetchExtensionControlSurface(extensionId)
        }
    }
    // kind: load (everything), look and work (the page and the status), settle (the page).
    function read(kind, ask) {
        if (apiClient.authToken === "" || extensionId === "" || readTicket !== 0 || writing || phase === "gone") {
            return false
        }
        function send() {
            root.fetchSurface()
            if (kind === "load") {
                apiClient.fetchInstanceSecrets()
            }
            if (kind !== "settle") {
                apiClient.fetchExtensionStatusSummary()
            }
            if (kind === "load" && !root.catalogueHolds()) {
                apiClient.fetchExtensionsCatalog()
            }
        }
        if (kind === "settle") {
            settling = true
        }
        if (kind === "load") {
            checkWords = ""
        }
        if (ask) {
            var sent = ask.run(function() {
                root.readTicket = ask.ticket
                root.readKind = kind
                send()
            })
            if (!sent && kind === "settle") {
                settling = false
            }
            return sent
        }
        var opened = apiClient.beginRequestTicket()
        readTicket = opened
        readKind = kind
        send()
        apiClient.endRequestTicket(opened)
        return true
    }
    function readEnded(kind, ok, result) {
        if (kind === "settle") {
            settling = false
        }
        if (result && result.cancelled === true) {
            return
        }
        var worked = ok || Plain.onlyFollowUps(result)
        if (worked) {
            if (phase !== "gone") {
                phase = "ready"
            }
            answered = true
            failure = ""
            lost = false
            checkWords = ""
            take(true)
            if (kind !== "settle") {
                settleIfNotOwn()
            }
            return
        }
        var why = refusalIn(result)
        if (why === "owner") {
            phase = "refusedOwner"
            checkWords = ""
            return
        }
        if (why === "set-up") {
            phase = "refusedSetUp"
            checkWords = ""
            return
        }
        // A refusal shown stays; its "Check again" says why the read did not work.
        if (refused()) {
            checkWords = root.text.checkFailed(result)
            return
        }
        // The status this read brought, when its own part of the ticket worked: the add-on may
        // have been removed since, which is why the page's read failed.
        var statusCame = kind !== "settle" && !statusFailedIn(result)
        if (!answered) {
            phase = "failed"
            if (statusCame && !lists(copy(apiClient.extensionsStatusItems), extensionId)) {
                lost = true
                failure = ""
            } else {
                failure = Plain.reason(Plain.firstMessage(result))
            }
            return
        }
        // A failure after a good answer keeps what is shown; the next read tries again. The
        // status it brought is taken, so an add-on gone since is said to be gone.
        if (statusCame) {
            take(true)
        }
    }
    // "owner", "set-up" or "" for the first of a ticket's failures that is one of the two refusals.
    function refusalIn(result) {
        var failures = result && result.failures ? result.failures : []
        for (var i = 0; i < failures.length; ++i) {
            var kind = Plain.refusal(failures[i].message)
            if (kind !== "") {
                return kind
            }
        }
        return ""
    }

    // The slot holds this add-on's page, and no newer request of the one slot is still out, whose
    // answer would be the one kept: an own answer thrown away leaves the slot with this page's
    // older answer while someone else's newer request is out.
    function slotIsOwn(slot) {
        if (slot === null || said(slot.extensionId) !== extensionId) {
            return false
        }
        return instanceId === "" || said(slot.instanceId) === instanceId
    }
    function settleIfNotOwn() {
        var slot = copy(apiClient.extensionControlSurface)
        if (slotIsOwn(slot) && apiClient.extensionControlLoading !== true) {
            return
        }
        if (active && phase === "ready") {
            read("settle", null)
        }
    }

    // ---- taking what the client holds ----

    // Copies what is this page's own from the client. `own` is true at the end of the page's own
    // request: only then may the add-on be found missing from the status. A change the client
    // tells of by itself is not taken before this visit's first good answer, and a slot it emptied
    // (signed out, another profile, another server) is not taken at all: the page keeps what it
    // shows until its own next read.
    function take(own) {
        if (refused() || phase === "gone") {
            return
        }
        if (!answered && own !== true) {
            return
        }
        var slot = copy(apiClient.extensionControlSurface)
        if (slotIsOwn(slot)) {
            surface = slot
        }
        var items = copy(apiClient.extensionsStatusItems) || []
        if (items.length > 0 || own === true) {
            statusItems = items
            var found = null
            for (var i = 0; i < items.length; ++i) {
                if (said(items[i].extensionId) === extensionId) {
                    found = items[i]
                }
            }
            if (found !== null) {
                item = found
                missing = false
            } else if (own === true) {
                item = null
                missing = true
            }
        }
        var installed = copy(apiClient.extensionsInstalled) || []
        if (installed.length > 0) {
            catalogue = installed
            var row = null
            for (var r = 0; r < installed.length; ++r) {
                if (said(installed[r].extension_id) === extensionId) {
                    row = installed[r]
                }
            }
            // An add-on leaves the catalogue only when it is removed: the details keep what they
            // last showed.
            if (row !== null) {
                catalogRow = row
            }
        }
        takeInstances(own)
        derive()
    }
    property var catalogue: []                 // a copy of the installed add-ons, as last taken
    property var secretsHeld: []               // a copy of the saved keys' names, as last taken

    function takeRemoving() {
        removing = listOf(apiClient.extensionUninstallingIds).indexOf(extensionId) >= 0
        derive()
    }
    function takeInstances(own) {
        if (!detailsAsked) {
            return
        }
        var rows = copy(apiClient.extensionsInstances) || []
        if (rows.length === 0 && own !== true) {
            return
        }
        var mine = copiesIn(rows)
        var ids = []
        for (var i = 0; i < mine.length; ++i) {
            ids.push(mine[i].id)
        }
        copyRows = mine
        instanceIds = ids
    }
    // This add-on's copies in a copy of the client's list of copies, as [{ id, name }].
    function copiesIn(rows) {
        var given = listOf(rows)
        var out = []
        for (var i = 0; i < given.length; ++i) {
            if (given[i] && said(given[i].extension_id) === extensionId && said(given[i].instance_id) !== "") {
                out.push({ id: said(given[i].instance_id), name: said(given[i].instance_name) })
            }
        }
        return out
    }

    // Every value the page binds to, worked out again from the copies.
    function derive() {
        var held = surface
        name = held && said(held.name) !== "" ? said(held.name)
             : item && said(item.name) !== "" ? said(item.name)
             : catalogRow && said(catalogRow.name) !== "" ? said(catalogRow.name)
             : extensionId
        line = root.text.lineOf(catalogRow)
        var gone = phase === "gone" || missing
        if (item !== null) {
            isSet = Number(item.bundleMemberCount) > 0
        }
        status = gone ? goneStatus()
               : root.text.statusOf(item, { removing: removing, isLive: root.text.isLiveOf(catalogRow), previousWords: "" })
        whatsWrong = gone ? root.text.whatsWrongOf(null, null, false)
                   : root.text.whatsWrongOf(item, held, removing, setNameOf(item))
        var inWhatsWrong = whatsWrong.shown && whatsWrong.action === "surface" ? whatsWrong.actionId : ""
        var wrongSection = whatsWrong.sectionId

        // The page's own buttons: at most two in the header, never the one that makes the first
        // copy (it goes in the details), never the one "What's wrong" shows.
        var top = held ? listOf(held.actions) : []
        var shown = [], more = [], details = []
        for (var a = 0; a < top.length; ++a) {
            var action = top[a]
            if (!action) {
                continue
            }
            if (said(action.id) === "create_default_instance") {
                details.push(action)
            } else if (inWhatsWrong !== "" && wrongSection === "" && said(action.id) === inWhatsWrong) {
                continue
            } else if (shown.length < 2) {
                shown.push(action)
            } else {
                more.push(action)
            }
        }
        headerActions = shown
        detailActions = details

        // The sections: the inner workings go to the details, a section of links alone to the
        // right, every other on the left in the server's order.
        var left = [], right = [], inner = [], secrets = []
        var ownPage = ""
        var sections = held ? listOf(held.sections) : []
        for (var s = 0; s < sections.length; ++s) {
            var section = sections[s]
            if (!section) {
                continue
            }
            var id = said(section.id)
            var fields = listOf(section.fields)
            var entities = listOf(section.entities)
            var notices = listOf(section.notices)
            var actions = []
            var onlyLinks = listOf(section.actions).length > 0
            var own = listOf(section.actions)
            for (var o = 0; o < own.length; ++o) {
                if (!own[o]) {
                    continue
                }
                var link = said(own[o].openUrl)
                if (link === "") {
                    onlyLinks = false
                } else if (ownPage === "" && link.indexOf("/ui/start") >= 0) {
                    ownPage = link
                }
                if (inWhatsWrong !== "" && wrongSection === id && said(own[o].id) === inWhatsWrong) {
                    continue
                }
                actions.push(own[o])
            }
            var changing = false
            for (var f = 0; f < fields.length; ++f) {
                var field = fields[f]
                var kind = said(field.fieldType)
                if ((kind === "toggle" || kind === "select") && field.readonly !== true) {
                    changing = true
                }
                if (field.secret === true || kind === "password") {
                    secrets.push(said(field.id))
                }
            }
            var row = {
                id: id,
                title: said(section.title),
                isAccount: id === "liveAccount",
                fields: fields,
                entities: entities,
                notices: notices,
                actions: actions,
                emptyWords: fields.length === 0 && entities.length === 0 && notices.length === 0 ? root.text.emptyWords(id) : "",
                countWords: entities.length > 0 ? String(entities.length) : "",
                note: changing ? root.text.changesSaveThemselves : ""
            }
            if (id === "service" || id === "overview") {
                inner.push(row)
            } else if (onlyLinks && fields.length === 0 && entities.length === 0 && notices.length === 0) {
                right.push(row)
            } else {
                left.push(row)
            }
        }
        leftList.setItems(left)
        rightList.setItems(right)
        detailList.setItems(inner)
        secretFieldIds = secrets
        ownPageUrl = ownPage

        var telemetry = held && held.status && held.status.telemetry ? listOf(held.status.telemetry.metrics) : []
        var values = []
        for (var m = 0; m < telemetry.length; ++m) {
            if (telemetry[m]) {
                values.push({ id: said(telemetry[m].id), label: said(telemetry[m].label), value: telemetry[m].value })
            }
        }
        metricList.setItems(values)

        // A set gone keeps its parts and extras as last shown.
        if (!gone) {
            deriveSet()
        }
        workGoingOn = workOf()
        moreActions = more
        refreshMenu()
    }
    // The page's buttons that did not fit in the header, as last worked out.
    property var moreActions: []
    // More, worked out again; given to the page only when it differs, so an equal answer
    // rebuilds nothing of an open menu.
    function refreshMenu() {
        var next = menuOf(moreActions)
        if (JSON.stringify(next) !== JSON.stringify(menu)) {
            menu = next
        }
    }
    onWritingChanged: refreshMenu()
    onReadTicketChanged: refreshMenu()
    onPhaseChanged: refreshMenu()
    onMissingChanged: refreshMenu()

    // A set: its parts (not its own set-up) with their status word and plain sentence, its extras
    // as the server sends them, and what else it uses.
    function deriveSet() {
        if (!isSet) {
            partList.setItems([])
            extraList.setItems([])
            usesWords = ""
            keyScopes = surface && said(surface.instanceId) !== "" ? [said(surface.instanceId)]
                      : instanceId !== "" ? [instanceId] : []
            keyOnly = []
            return
        }
        var uninstalling = listOf(apiClient.extensionUninstallingIds)
        var parts = [], setUp = null, partIds = []
        for (var i = 0; i < statusItems.length; ++i) {
            var one = statusItems[i]
            if (said(one.bundleId) !== extensionId) {
                continue
            }
            if (said(one.kind) === "blueprint") {
                setUp = one
                continue
            }
            var words = root.text.statusOf(one, { removing: uninstalling.indexOf(said(one.extensionId)) >= 0, isLive: false,
                                                  previousWords: "" })
            parts.push({ id: said(one.extensionId), name: said(one.name), statusWords: words.words, statusTone: words.tone,
                         line: root.text.sentenceOf(one) })
            partIds.push(said(one.extensionId))
        }
        parts.sort(function(a, b) {
            var left = a.name.toLowerCase(), right = b.name.toLowerCase()
            return left < right ? -1 : left > right ? 1 : (a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
        })
        partList.setItems(parts)

        var scopes = [], only = [], rows = []
        var extras = item ? listOf(item.optionalAddons) : []
        for (var e = 0; e < extras.length; ++e) {
            var extra = extras[e]
            if (!extra) {
                continue
            }
            var look = root.text.extraStatusOf(extra)
            var scope = said(extra.secretScopeInstanceId)
            var keys = listOf(extra.secretKeys)
            var wanted = []
            for (var k = 0; k < keys.length; ++k) {
                wanted.push(said(keys[k]))
                if (only.indexOf(said(keys[k])) < 0) {
                    only.push(said(keys[k]))
                }
            }
            if (scope !== "" && scopes.indexOf(scope) < 0) {
                scopes.push(scope)
            }
            rows.push({ id: said(extra.extensionId), title: said(extra.title), description: said(extra.description),
                        statusWords: look.words, statusTone: look.tone, buttonWords: root.text.extraButton(extra),
                        missingKeys: scope !== "" ? missingKeys(scope, wanted) : [], action: said(extra.action) })
        }
        extraList.setItems(rows)
        keyScopes = scopes
        keyOnly = only

        // What the set's own set-up runs that is not one of its parts, by the name the status gives it.
        var names = []
        var setUpRow = null
        for (var c = 0; setUp !== null && c < catalogue.length; ++c) {
            if (said(catalogue[c].extension_id) === said(setUp.extensionId)) {
                setUpRow = catalogue[c]
            }
        }
        var manifest = root.text.manifestOf(setUpRow)
        var runs = manifest && manifest.execution ? listOf(manifest.execution.instances) : []
        for (var r = 0; r < runs.length; ++r) {
            var runId = runs[r] ? said(runs[r].extension_id) : ""
            if (runId === "" || partIds.indexOf(runId) >= 0 || runId === said(setUp.extensionId)) {
                continue
            }
            for (var n = 0; n < statusItems.length; ++n) {
                if (said(statusItems[n].extensionId) === runId && names.indexOf(said(statusItems[n].name)) < 0) {
                    names.push(said(statusItems[n].name))
                }
            }
        }
        usesWords = root.text.usesWords(names)
    }

    // More: "Check again" always; the app's own page where there is one; the page's buttons that
    // did not fit in the header; "Turn off" or "Turn on" where the server can do it; "Remove…"
    // where the server says it may be removed. Nothing until the page is shown, while a refusal
    // is shown or once it is removed from here; only "Check again" once the status no longer
    // lists it.
    function menuOf(more) {
        if (phase !== "ready") {
            return []
        }
        var out = [{ id: "checkAgain", text: root.text.checkAgain, destructive: false, enabled: readTicket === 0 && !writing }]
        if (missing) {
            return out
        }
        if (ownPageUrl !== "") {
            out.push({ id: "openOwnPage", text: root.text.openOwnPage, destructive: false, enabled: true })
        }
        for (var i = 0; i < more.length; ++i) {
            out.push({ id: "action:" + said(more[i].id), text: said(more[i].label), destructive: said(more[i].kind) === "danger",
                       enabled: !writing })
        }
        if (root.text.canTurnOff(item, removing)) {
            out.push({ id: "turnOff", text: root.text.turnOffWords, destructive: false, enabled: true })
        }
        if (root.text.canTurnOn(item, removing)) {
            out.push({ id: "turnOn", text: root.text.turnOnWords, destructive: false, enabled: true })
        }
        if (item !== null && item.canUninstall === true && !removing) {
            out.push({ id: "remove", text: root.text.removeWords, destructive: true, enabled: true })
        }
        return out
    }
    // The page's button for a More item "action:<id>", as a copy; null for any other.
    function menuAction(menuId) {
        var wanted = said(menuId)
        if (wanted.indexOf("action:") !== 0 || !surface) {
            return null
        }
        var top = listOf(surface.actions)
        for (var i = 0; i < top.length; ++i) {
            if (top[i] && "action:" + said(top[i].id) === wanted) {
                return copy(top[i])
            }
        }
        return null
    }

    // ---- is the add-on busy with something ----

    // The status says it is starting, or the page's words say a check or a store task runs. The
    // server gives no field for the second, so the words the classic page looked for are kept here,
    // exactly, and nowhere else.
    function workOf() {
        if (item !== null && said(item.severity) === "progress") {
            return true
        }
        if (isSet) {
            for (var i = 0; i < statusItems.length; ++i) {
                if (said(statusItems[i].bundleId) === extensionId && said(statusItems[i].severity) === "progress") {
                    return true
                }
            }
        }
        return surfaceSaysWork(surface)
    }
    function textSaysWork(value) {
        var lower = said(value).toLowerCase()
        var marker = "certification queued or running:"
        var at = lower.indexOf(marker)
        if (at >= 0) {
            var number = lower.slice(at + marker.length).match(/[0-9]+/)
            return number !== null && parseInt(number[0], 10) > 0
        }
        return lower.indexOf("certifying") >= 0
            || lower.indexOf("marketplace: queued") >= 0
            || lower.indexOf("marketplace: running") >= 0
            || lower.indexOf("marketplace state: certifying") >= 0
    }
    function surfaceSaysWork(given) {
        if (!given) {
            return false
        }
        var texts = []
        if (given.status) {
            texts.push(given.status.summary)
            texts = texts.concat(listOf(given.status.details).slice())
        }
        var sections = listOf(given.sections)
        for (var s = 0; s < sections.length; ++s) {
            var entities = sections[s] ? listOf(sections[s].entities) : []
            for (var e = 0; e < entities.length; ++e) {
                if (entities[e]) {
                    texts.push(entities[e].subtitle)
                    texts = texts.concat(listOf(entities[e].details).slice())
                }
            }
        }
        for (var t = 0; t < texts.length; ++t) {
            if (textSaysWork(texts[t])) {
                return true
            }
        }
        return false
    }

    // The status read after a write has a limit of its own, so the work waits for it.
    readonly property bool workWanted: workGoingOn && active && !writing && readTicket === 0 && !settling
                                       && statusTicket === 0 && !missing
                                       && phase === "ready" && apiClient.authToken !== ""
    function workRead() {
        return workWanted ? read("work", null) : false
    }
    Timer {
        id: workTimer
        objectName: "addonWorkTimer"
        interval: 2500
        repeat: false
        running: root.workWanted
        onTriggered: root.workRead()
    }

    // ---- writes: one at a time ----

    // Sends what `send` sends under the Ask of the pressed control, as the page's one write.
    // Nothing when a write is out or the page is not ready. `secret` is true when a key or a
    // password goes: the Ask then keeps no way to send it again.
    function write(ask, send, kind, info, secret) {
        if (!ask || writing || phase !== "ready" || ask.busy || apiClient.authToken === "") {
            return false
        }
        var sent = ask.run(function() {
            root.writeTicket = ask.ticket
            root.writeKind = kind
            send()
        })
        if (!sent) {
            return false
        }
        if (secret === true) {
            ask.again = null
            ask.retryVia = null
        } else {
            ask.retryVia = function() { return root.write(ask, send, kind, info, false) }
        }
        watchWrite(ask, kind, info)
        return true
    }
    // Hears the end of one write from its Ask. Made apart from write() so that the handler holds
    // nothing that was sent.
    function watchWrite(ask, kind, info) {
        var ticket = ask.ticket
        var handler = function(worked, result) {
            ask.finished.disconnect(handler)
            root.writeEnded(ask, ticket, kind, info, worked, result)
        }
        ask.finished.connect(handler)
    }
    function writeEnded(ask, ticket, kind, info, worked, result) {
        if (writeTicket === ticket) {
            writeTicket = 0
            writeKind = ""
        }
        if (kind === "action") {
            actionOut = ""
        }
        var cancelled = result && result.cancelled === true
        if (kind === "connect") {
            if (setup.state === "starting") {
                setup = worked || cancelled ? ({ state: "", words: "", setupId: "", instanceId: "" })
                      : ({ state: "failed", words: ask.error, setupId: "", instanceId: "" })
            }
            if (worked && connectSaid !== "") {
                // The server started it, but the browser was not opened: the press says why.
                ask.again = null
                ask.retryVia = null
                ask.fail(connectSaid)
            } else if (worked) {
                // Started is not connected: no tick. The wait's own row says what goes on.
                ask.clear()
            }
            connectSaid = ""
        }
        if (cancelled) {
            extraStep = ""
            return
        }
        if (kind === "save" || kind === "action" || kind === "start") {
            if (worked) {
                take(true)
                settleIfNotOwn()
                if (kind !== "start") {
                    readStatus()
                }
            }
            return
        }
        if (kind === "keyReplace" || kind === "keyRemove") {
            if (worked) {
                readStatus()
            }
            return
        }
        if (kind === "keys") {
            if (worked) {
                keysStored(info.action)
                continueAction(ask, info.action, info.params)
            }
            return
        }
        if (kind === "extraKeys" || kind === "extraCatalog" || kind === "extraOn" || kind === "extraSetUp") {
            extraStepEnded(ask, kind, info, worked)
            return
        }
        if (kind === "copiesRead" || kind === "copyOn") {
            copyStepEnded(ask, kind, worked)
        }
    }
    // The end of a write heard by its ticket alone: the answer removed the pressed control's
    // row, and the Ask inside it with it, so writeEnded never ran. A live Ask's own handler has
    // run first and let go of the ticket (or started the next step under a new one), so nothing
    // here runs twice. What the press did is taken and the status read as writeEnded does; what
    // would have been said on the row, and the steps that followed it (the action after its
    // keys, an extra's next step), go with the row.
    function writeLost(ticket, kind, ok, result) {
        if (ticket === 0 || writeTicket !== ticket) {
            return
        }
        writeTicket = 0
        writeKind = ""
        if (kind === "action") {
            actionOut = ""
        }
        var extra = kind === "extraKeys" || kind === "extraCatalog" || kind === "extraOn" || kind === "extraSetUp"
        if (extra) {
            extraStep = ""
        }
        if (kind === "connect") {
            if (setup.state === "starting") {
                cancelConnect()
            }
            connectSaid = ""
        }
        if ((result && result.cancelled === true) || !(ok || Plain.onlyFollowUps(result))) {
            return
        }
        if (kind === "save" || kind === "action" || kind === "start") {
            take(true)
            settleIfNotOwn()
            if (kind !== "start") {
                readStatus()
            }
        } else if (kind === "keyReplace" || kind === "keyRemove" || kind === "extraOn" || kind === "extraSetUp"
                   || kind === "copyOn") {
            readStatus()
        }
    }

    // The status, once, after a write: the header's word comes from it.
    function readStatus() {
        if (apiClient.authToken === "") {
            return
        }
        if (statusTicket !== 0) {
            statusAgain = true
            return
        }
        var opened = apiClient.beginRequestTicket()
        statusTicket = opened
        apiClient.fetchExtensionStatusSummary()
        apiClient.endRequestTicket(opened)
    }

    // ---- saving a setting ----

    // `field` is the row's copy, `raw` what the control holds: a switch's wanted state, a
    // choice's option value, a field's text, a secret field's typed value. Returns true when sent.
    function saveField(ask, field, raw) {
        var f = copy(field)
        if (!ask || !f || f.readonly === true) {
            return false
        }
        var kind = said(f.fieldType)
        var secret = f.secret === true || kind === "password"
        var value
        if (secret) {
            if (said(raw).trim() === "") {
                return false
            }
            value = said(raw)
        } else if (kind === "toggle") {
            value = raw === true
        } else if (kind === "select") {
            value = raw
            var options = listOf(f.options)
            for (var i = 0; i < options.length; ++i) {
                if (options[i] && String(options[i].value) === String(raw)) {
                    value = options[i].value
                }
            }
        } else {
            var typed = said(raw).trim()
            if (typed === "" && f.required === true) {
                if (!writing && !ask.busy) {
                    ask.again = null
                    ask.retryVia = null
                    ask.fail(root.text.enterWords(f.label))
                }
                return false
            }
            if (kind === "number") {
                var number = Number(typed)
                value = typed !== "" && !isNaN(number) ? number : typed
            } else {
                value = said(raw)
            }
        }
        var values = {}
        values[said(f.id)] = value
        ask.failWords = root.text.saveFailWords
        ask.explain = null
        return write(ask, function() { root.sendSettings(values) }, "save", ({}), secret)
    }
    function sendSettings(values) {
        if (instanceId !== "") {
            apiClient.updateExtensionControlSurfaceSettingsForInstance(extensionId, instanceId, values)
        } else {
            apiClient.updateExtensionControlSurfaceSettings(extensionId, values)
        }
    }
    // The account form: `sectionId` its section, `typed` the fields the person changed
    // ({ fieldId: text }), read from the editors at the press. Sent together, in one save.
    function saveAccount(ask, sectionId, typed) {
        if (!ask || !surface) {
            return false
        }
        var section = null
        var sections = listOf(surface.sections)
        for (var s = 0; s < sections.length; ++s) {
            if (sections[s] && said(sections[s].id) === said(sectionId)) {
                section = sections[s]
            }
        }
        if (section === null) {
            return false
        }
        var given = typed || ({})
        var fields = listOf(section.fields)
        var values = {}, any = false, secret = false
        for (var f = 0; f < fields.length; ++f) {
            var field = fields[f]
            var id = said(field.id)
            var kind = said(field.fieldType)
            var hidden = field.secret === true || kind === "password"
            var has = Object.prototype.hasOwnProperty.call(given, id)
            var entered = has ? said(given[id]) : ""
            var changed = has && (hidden ? entered.trim() !== "" : entered !== said(field.value))
            var saved = field.value !== null && field.value !== undefined && said(field.value) !== ""
            if (field.required === true && kind !== "toggle" && kind !== "select" && !saved && (!changed || entered.trim() === "")) {
                if (!writing && !ask.busy) {
                    ask.again = null
                    ask.retryVia = null
                    ask.fail(root.text.enterWords(field.label))
                }
                return false
            }
            if (changed && field.readonly !== true) {
                values[id] = kind === "number" && entered.trim() !== "" && !isNaN(Number(entered.trim())) ? Number(entered.trim()) : entered
                any = true
                secret = secret || hidden
            }
        }
        if (!any) {
            return false
        }
        ask.failWords = root.text.saveFailWords
        ask.explain = null
        return write(ask, function() { root.sendSettings(values) }, "save", ({}), secret)
    }

    // ---- the roads of a button ----

    // The action's params with the values typed for it, less the words of the question itself.
    function mergeParams(action, values) {
        var merged = {}
        var params = action && action.params ? action.params : ({})
        for (var key in params) {
            if (key === "promptFields" || key === "promptTitle" || key === "submitLabel") {
                continue
            }
            merged[key] = copy(params[key])
        }
        var extra = values || ({})
        for (var name in extra) {
            merged[name] = extra[name]
        }
        return merged
    }
    // The keys of `keys` not saved on the copy `scopeId`, in the order given.
    function missingKeys(scopeId, keys) {
        if (keysStore !== null) {
            return keysStore.missing(scopeId, keys)
        }
        var held = copy(apiClient.extensionsSecrets) || []
        var out = []
        var wanted = listOf(keys)
        for (var k = 0; k < wanted.length; ++k) {
            var found = false
            for (var i = 0; i < held.length; ++i) {
                if (said(held[i].scope) === "instance" && said(held[i].scopeId) === said(scopeId) && said(held[i].key) === said(wanted[k])) {
                    found = true
                }
            }
            if (!found && said(wanted[k]) !== "") {
                out.push(said(wanted[k]))
            }
        }
        return out
    }
    // Runs a button of the server's page, in the classic page's order. Gives { road, action, params,
    // missing, words }; road is what happened or what the page must open now:
    //   navigate  another add-on's page was pushed on the stack (nothing sent)
    //   store     the add-on store, with the kind of add-on asked for, was pushed
    //   opened    an address was opened in the outside browser; renewing: it was not, `words` say why
    //   connect   connecting an account in the browser began (see `setup`)
    //   prompt    the page asks for the values first, then calls sendAction with mergeParams()
    //   keys      the page asks for the keys in `missing` ([{ key, requiredField }]) with the key
    //             sheet, then calls keysThenRun()
    //   confirm   the page asks the action's question, then calls sendAction()
    //   sent      the action was sent; "" when nothing could be sent (another write is out)
    function runAction(ask, action) {
        var a = copy(action)
        if (!a) {
            return { road: "" }
        }
        var target = said(a.navigateExtensionId)
        if (target !== "") {
            if (target !== extensionId && stackView) {
                stackView.push(addonPageUrl, { stackView: stackView, extensionId: target })
            }
            return { road: "navigate" }
        }
        if (said(a.navigateView) === "extensions_marketplace") {
            // Over this page on the same stack, so Back comes back here.
            var filters = a.params || ({})
            if (stackView) {
                stackView.push(storePageUrl, {
                    stackView: stackView,
                    filter: { kind: said(filters.marketplaceKind), capability: said(filters.marketplaceTargetCapability),
                              label: said(filters.marketplaceFilterLabel) }
                })
            }
            return { road: "store" }
        }
        if (said(a.openUrl) !== "") {
            var why = openOwnPage(a.openUrl)
            return { road: why === "" ? "opened" : "renewing", words: why }
        }
        var params = mergeParams(a, ({}))
        if (said(params.accountSetup).toLowerCase() === "external") {
            connectInBrowser(ask, a)
            return { road: "connect" }
        }
        var asked = a.params ? listOf(a.params.promptFields) : []
        if (asked.length > 0) {
            return { road: "prompt", action: a, params: params }
        }
        var scope = said(a.secretScopeInstanceId)
        var keys = listOf(a.secretKeys)
        if (scope !== "" && keys.length > 0) {
            var missing = missingKeys(scope, keys)
            if (missing.length > 0) {
                var fieldsOf = listOf(a.requiredFields)
                var rows = []
                for (var m = 0; m < missing.length; ++m) {
                    var at = -1
                    for (var k = 0; k < keys.length; ++k) {
                        if (said(keys[k]) === missing[m]) {
                            at = k
                        }
                    }
                    rows.push({ key: missing[m], requiredField: at >= 0 && at < fieldsOf.length ? said(fieldsOf[at]) : missing[m] })
                }
                return { road: "keys", action: a, params: params, missing: rows }
            }
        }
        return continueAction(ask, a, params)
    }
    // From the question on: asks first when the action has one, else sends it.
    function continueAction(ask, action, params) {
        if (said(action.confirmText) !== "") {
            confirmWanted(copy(action), copy(params) || ({}))
            return { road: "confirm", action: copy(action), params: copy(params) || ({}) }
        }
        return { road: sendAction(ask, action, params) ? "sent" : "" }
    }
    // Sends the action as the page's one write. A value typed into a hidden field of its
    // question goes as a secret: the Ask keeps no way to send it again.
    function sendAction(ask, action, params) {
        var a = copy(action)
        if (!ask || !a || said(a.id) === "") {
            return false
        }
        var p = params || ({})
        var secret = false
        var asked = a.params ? listOf(a.params.promptFields) : []
        for (var i = 0; i < asked.length; ++i) {
            if (asked[i] && (asked[i].secret === true || said(asked[i].fieldType) === "password")) {
                secret = true
            }
        }
        if (writing || phase !== "ready" || ask.busy) {
            return false
        }
        ask.failWords = root.text.actionFailWords(a.label)
        ask.explain = null
        ask.patience = 15000
        ask.stillGoing = root.text.actionStillGoing
        ask.limit = 180000
        var actionId = said(a.id)
        var sent = write(ask, function() {
            root.actionOut = actionId
            if (root.instanceId !== "") {
                apiClient.invokeExtensionControlActionForInstance(root.extensionId, root.instanceId, actionId, p)
            } else {
                apiClient.invokeExtensionControlAction(root.extensionId, actionId, p)
            }
        }, "action", { actionId: actionId }, secret)
        return sent
    }
    // The server's own sentence for the action that is out, as sent.
    function doneWordsFor(actionId) {
        return actionDone.actionId === said(actionId) ? actionDone.words : ""
    }

    // ---- keys an action needs ----

    // `values` is [{ key, value }] from the key sheet, for the keys missing. Only those still
    // missing are stored, under one ticket; when they are, the action runs (asking its question
    // first, when it has one).
    function keysThenRun(ask, action, values, params) {
        var a = copy(action)
        if (!ask || !a) {
            return false
        }
        var scope = said(a.secretScopeInstanceId)
        var still = missingKeys(scope, listOf(a.secretKeys))
        var given = listOf(values)
        var keys = [], typed = []
        for (var i = 0; i < given.length; ++i) {
            var key = given[i] ? said(given[i].key) : ""
            if (key !== "" && still.indexOf(key) >= 0 && said(given[i].value).trim() !== "") {
                keys.push(key)
                typed.push(said(given[i].value))
            }
        }
        var p = copy(params) || mergeParams(a, ({}))
        if (keys.length === 0) {
            return continueAction(ask, a, p).road !== ""
        }
        ask.failWords = root.text.keyFailWords
        ask.explain = root.text.keyFailExplainer()
        return write(ask, function() {
            for (var k = 0; k < keys.length; ++k) {
                apiClient.createInstanceSecret(scope, keys[k], typed[k])
            }
        }, "keys", { action: a, params: p }, true)
    }

    // ---- a set's extra: "Save and turn on" ----

    function extraOf(extraId) {
        var extras = item ? listOf(item.optionalAddons) : []
        for (var i = 0; i < extras.length; ++i) {
            if (extras[i] && said(extras[i].extensionId) === said(extraId)) {
                return copy(extras[i])
            }
        }
        return null
    }
    // Stores the extra's missing keys (`values`, [{ key, value }]), then reads the catalogue,
    // then turns the extra on (or installs it) when it is not on, then sets it up. The extra is
    // turned on only once its keys are stored. One busy on the Ask throughout.
    function addExtra(ask, extraId, values) {
        var extra = extraOf(extraId)
        if (!ask || !extra || writing || phase !== "ready" || ask.busy) {
            return false
        }
        extraNote = ({ extensionId: "", words: "" })
        var scope = said(extra.secretScopeInstanceId)
        var still = scope !== "" ? missingKeys(scope, listOf(extra.secretKeys)) : []
        var given = listOf(values)
        var keys = [], typed = []
        for (var i = 0; i < given.length; ++i) {
            var key = given[i] ? said(given[i].key) : ""
            if (key !== "" && still.indexOf(key) >= 0 && said(given[i].value).trim() !== "") {
                keys.push(key)
                typed.push(said(given[i].value))
            }
        }
        if (keys.length === 0) {
            return extraCatalog(ask, extra, false)
        }
        extraStep = "keys"
        ask.failWords = root.text.keyFailWords
        ask.explain = root.text.keyFailExplainer()
        var sent = write(ask, function() {
            for (var k = 0; k < keys.length; ++k) {
                apiClient.createInstanceSecret(scope, keys[k], typed[k])
            }
        }, "extraKeys", { extra: extra, keysSaved: true }, true)
        if (!sent) {
            extraStep = ""
        }
        return sent
    }
    function extraFailWords(keysSaved) {
        return function(result) {
            return keysSaved ? root.text.keySavedNotOn(result) : root.text.pressFailed("turnOn", result)
        }
    }
    function extraCatalog(ask, extra, keysSaved) {
        extraStep = "catalog"
        ask.failWords = root.text.turnOnFailWords
        ask.explain = extraFailWords(keysSaved)
        var sent = write(ask, function() { apiClient.fetchExtensionsCatalog() }, "extraCatalog",
                         { extra: extra, keysSaved: keysSaved }, false)
        if (!sent) {
            extraStep = ""
        }
        return sent
    }
    function extraStepEnded(ask, kind, info, worked) {
        var extra = info.extra
        var id = said(extra.extensionId)
        if (!worked) {
            extraStep = ""
            if (info.keysSaved === true && kind !== "extraKeys") {
                extraNote = { extensionId: id, words: ask.error }
            }
            extraFinished(id, false)
            return
        }
        if (kind === "extraKeys") {
            extraCatalog(ask, extra, true)
            return
        }
        if (kind === "extraCatalog") {
            var installed = copy(apiClient.extensionsInstalled) || []
            var row = null
            for (var i = 0; i < installed.length; ++i) {
                if (said(installed[i].extension_id) === id) {
                    row = installed[i]
                }
            }
            if (row !== null && row.enabled === true) {
                extraSetUp(ask, info)
                return
            }
            if (row !== null) {
                extraStep = "turnOn"
                write(ask, function() { apiClient.enableExtension(id) }, "extraOn", info, false)
                return
            }
            // The list of what can be installed names each entry by `id`.
            var available = copy(apiClient.extensionsAvailable) || []
            for (var a = 0; a < available.length; ++a) {
                var one = available[a]
                if (said(one.id) === id && (said(one.download_url) !== "" || said(one.package_path) !== "")) {
                    extraStep = "turnOn"
                    var url = said(one.download_url), path = said(one.package_path)
                    write(ask, function() { apiClient.installExtensionSource(url, path) }, "extraOn", info, false)
                    return
                }
            }
            extraStep = ""
            extraNote = { extensionId: id, words: root.text.extraUnavailableWords }
            ask.again = null
            ask.retryVia = null
            ask.fail(root.text.extraUnavailableWords)
            extraFinished(id, false)
            return
        }
        if (kind === "extraOn") {
            extraSetUp(ask, info)
            return
        }
        // Set up: the status is read once, and the extra's row then says what the server says.
        extraStep = ""
        readStatus()
        extraFinished(id, true)
    }
    function extraSetUp(ask, info) {
        extraStep = "settingUp"
        write(ask, function() { apiClient.reconcileNow() }, "extraSetUp", info, false)
    }

    // ---- connecting an account in the browser ----

    function connectInBrowser(ask, action) {
        var a = copy(action)
        if (!ask || !a) {
            return false
        }
        var params = a.params || ({})
        var copyId = instanceId !== "" ? instanceId : said(params.instanceId)
        if (copyId === "") {
            if (!ask.busy) {
                ask.again = null
                ask.retryVia = null
                ask.fail(root.text.notReadyForAccount)
            }
            return false
        }
        if (setup.state === "starting" || setup.state === "waiting") {
            return false
        }
        ask.failWords = root.text.connectFailWords
        ask.explain = null
        var sent = write(ask, function() { apiClient.startExtensionAccountSetup(root.extensionId, copyId) }, "connect", ({}), false)
        if (sent) {
            setupMisses = 0
            setup = { state: "starting", words: "", setupId: "", instanceId: copyId }
        }
        return sent
    }
    // "Cancel": stops asking. Nothing is sent; the server forgets the set-up by itself.
    function cancelConnect() {
        setup = { state: "", words: "", setupId: "", instanceId: "" }
        setupMisses = 0
        readAfterSetup = false
    }
    function checkSetup() {
        if (!setupWanted) {
            return false
        }
        var opened = apiClient.beginRequestTicket()
        setupTicket = opened
        apiClient.checkExtensionAccountSetup(extensionId, setup.instanceId, setup.setupId)
        apiClient.endRequestTicket(opened)
        return true
    }
    function setupEnded(ok, result) {
        if (result && result.cancelled === true) {
            return
        }
        if (ok) {
            if (readAfterSetup) {
                readAfterSetup = false
                read("look", null)
            }
            return
        }
        if (setup.state !== "waiting") {
            return
        }
        var message = Plain.firstMessage(result)
        var why = refusalIn(result)
        if (why !== "") {
            setup = { state: "", words: "", setupId: "", instanceId: "" }
            phase = why === "owner" ? "refusedOwner" : "refusedSetUp"
            return
        }
        // Nothing answered: asked again, twice in a row at most.
        if (Plain.noAnswer(message) && setupMisses < 2) {
            setupMisses += 1
            return
        }
        // The words say why: no server reached, the server's word that the wait is over, or the
        // check's own failure.
        setup = { state: "ranOut", words: root.text.connectWaitEnded(result), setupId: "", instanceId: "" }
    }
    readonly property bool setupWanted: setup.state === "waiting" && active && setupTicket === 0 && phase === "ready"
                                        && apiClient.authToken !== ""
    Timer {
        id: setupTimer
        objectName: "addonSetupTimer"
        interval: 1500
        repeat: false
        running: root.setupWanted
        onTriggered: root.checkSetup()
    }
    // "Account connected." is said for a moment, as a done tick is.
    Timer {
        id: setupDoneTimer
        objectName: "addonSetupDoneTimer"
        interval: 2200
        repeat: false
        running: root.setup.state === "done"
        onTriggered: {
            if (root.setup.state === "done") {
                root.setup = ({ state: "", words: "", setupId: "", instanceId: "" })
            }
        }
    }

    // ---- links ----

    // Opens an address in the outside browser, as the classic page did: an address on the server
    // gets its address in front, and the app's own page of an add-on gets the sign-in added. Gives
    // "" when it opened, or why it did not: a sign-in about to run out is renewed first.
    function openOwnPage(url) {
        var address = said(url)
        if (address === "") {
            return ""
        }
        if (apiClient.accessTokenExpired(30)) {
            apiClient.expireAuth(root.text.sessionExpiredWords)
            return root.text.renewingWords
        }
        var base = said(apiClient.baseUrl)
        if (address.indexOf("http://") !== 0 && address.indexOf("https://") !== 0 && base !== "") {
            address = base + (address.indexOf("/") === 0 ? "" : "/") + address
        }
        var token = said(apiClient.authToken)
        if (token !== "" && address.indexOf(base) === 0
                && address.indexOf("/api/v1/extensions/instances/") >= 0
                && address.indexOf("/ui/start") >= 0
                && address.indexOf("access_token=") < 0
                && address.indexOf("token=") < 0) {
            address += (address.indexOf("?") >= 0 ? "&" : "?") + "access_token=" + encodeURIComponent(token)
        }
        openExternally(address)
        return ""
    }
    // "Open its own page" from More.
    function openOwn() {
        return openOwnPage(ownPageUrl)
    }
    // ---- "What's wrong" ----

    // Runs the button of "What's wrong" under its Ask.
    function runWhatsWrong(ask) {
        var wrong = whatsWrong
        if (!wrong.shown || !ask) {
            return { road: "" }
        }
        if (wrong.action === "turnOn") {
            return { road: turnOn(ask) ? "sent" : "" }
        }
        if (wrong.action === "turnOnCopy") {
            return { road: turnOnCopy(ask) ? "sent" : "" }
        }
        if (wrong.action === "retry") {
            return { road: press(ask, "retry", function() { apiClient.retryExtensionSetup(root.extensionId) }) ? "sent" : "" }
        }
        if (wrong.action === "start") {
            plainWait(ask)
            ask.failWords = root.text.failWordsOf("start")
            ask.explain = function(result) { return root.text.pressFailed("start", result) }
            return { road: write(ask, function() { apiClient.createExtensionInstance(root.extensionId, "default", "") },
                                 "start", ({}), false) ? "sent" : "" }
        }
        if (wrong.action === "surface" && wrong.surfaceAction) {
            return runAction(ask, wrong.surfaceAction)
        }
        return { road: "" }
    }

    // ---- turning off and on, removing ----

    // A press of the header that is not a write of the page: its own ticket, its words.
    function press(ask, kind, send) {
        if (!ask || ask.busy || apiClient.authToken === "") {
            return false
        }
        ask.failWords = root.text.failWordsOf(kind)
        ask.explain = function(result) { return root.text.pressFailed(kind, result) }
        ask.retryVia = null
        plainWait(ask)
        var sent = ask.run(send)
        if (sent) {
            watchPress(ask, kind)
        }
        return sent
    }
    function watchPress(ask, kind) {
        var handler = function(worked, result) {
            ask.finished.disconnect(handler)
            root.pressEnded(ask, kind, worked, result)
        }
        ask.finished.connect(handler)
    }
    function pressEnded(ask, kind, worked, result) {
        if (result && result.cancelled === true) {
            return
        }
        // A second removal while one is out sends nothing, and says nothing.
        if (result && result.notSent === true) {
            ask.clear()
            return
        }
        if (kind === "remove" && worked) {
            phase = "gone"
            menu = []
            derive()
            if (stackView && page !== null && stackView.currentItem === page) {
                stackView.pop()
            }
            return
        }
        if (worked) {
            take(true)
        }
    }
    // "Turn off" asks nothing. Only where the server can do it.
    function turnOff(ask) {
        if (!root.text.canTurnOff(item, removing)) {
            return false
        }
        return press(ask, "turnOff", function() { apiClient.disableExtension(root.extensionId) })
    }
    function turnOn(ask) {
        if (!root.text.canTurnOn(item, removing)) {
            return false
        }
        return press(ask, "turnOn", function() { apiClient.enableExtension(root.extensionId) })
    }

    // ---- "Turn on" when every copy is off ----

    // Turns ONE copy back on: the one the server calls "default" when there is one, else the
    // first (in this state every copy is off). The copies' ids are known only once they were
    // read; when they are not, the press reads them first, under the same Ask, then sends. Each
    // step is the page's one write, heard by its own ticket. When the switch has ended the status
    // is read again, so "What's wrong" and the head say what the server says now.
    function turnOnCopy(ask) {
        if (!ask || ask.busy || writing || phase !== "ready" || apiClient.authToken === "") {
            return false
        }
        ask.failWords = root.text.failWordsOf("turnOnCopy")
        ask.explain = function(result) { return root.text.pressFailed("turnOnCopy", result) }
        plainWait(ask)
        var sent = detailsAsked && copyRows.length > 0 && !copiesDoubted
                 ? sendCopyOn(ask, copyRows)
                 : write(ask, function() { apiClient.fetchExtensionInstances() }, "copiesRead", ({}), false)
        if (sent) {
            ask.retryVia = function() { return root.turnOnCopy(ask) }
        }
        return sent
    }
    function sendCopyOn(ask, rows) {
        var given = listOf(rows)
        if (given.length === 0) {
            return false
        }
        var chosen = given[0]
        for (var i = 0; i < given.length; ++i) {
            if (given[i].name === "default") {
                chosen = given[i]
                break
            }
        }
        var id = said(chosen.id)
        var sent = write(ask, function() { apiClient.setExtensionInstanceEnabled(id, true) }, "copyOn", ({ instanceId: id }), false)
        if (sent) {
            ask.retryVia = function() { return root.turnOnCopy(ask) }
        }
        return sent
    }
    // The end of one step of "Turn on". A read that found no copy, or a switch that could not be
    // sent, ends the press with words; it never waits. A refused switch reads nothing again by
    // itself, so the copies known may be stale (the copy removed elsewhere, say): until the copies
    // are read again, the next press reads them first rather than send the same id once more.
    function copyStepEnded(ask, kind, worked) {
        if (kind === "copyOn") {
            if (!worked) {
                copiesDoubted = true
            }
            readStatus()
            return
        }
        if (!worked) {
            return
        }
        copiesDoubted = false
        takeInstances(true)
        var rows = copiesIn(copy(apiClient.extensionsInstances) || [])
        if (rows.length === 0 || !sendCopyOn(ask, rows)) {
            ask.retryVia = function() { return root.turnOnCopy(ask) }
            ask.fail(rows.length === 0 ? root.text.noCopyWords : root.text.failWordsOf("turnOnCopy"))
        }
    }

    // After the question. An add-on from the store is removed through the store.
    function remove(ask) {
        if (item === null || item.canUninstall !== true) {
            return false
        }
        var id = extensionId
        return press(ask, "remove", function() {
            if (root.isStoreId(id)) {
                apiClient.uninstallMarketplaceExtension(id)
            } else {
                apiClient.uninstallExtension(id)
            }
        })
    }

    // ---- the details ----

    // When the details are opened: the copies, once a visit, all of them (a read for one add-on
    // would empty the shared list for every other page).
    function openDetails() {
        if (detailsAsked || apiClient.authToken === "") {
            return false
        }
        detailsAsked = true
        var opened = apiClient.beginRequestTicket()
        detailsTicket = opened
        apiClient.fetchExtensionInstances()
        apiClient.endRequestTicket(opened)
        return true
    }

    // ---- coming into sight, a sign-out, another profile ----

    function cameIntoSight() {
        if (!active) {
            return
        }
        if (!visited) {
            visited = true
            load()
            return
        }
        if (phase === "ready") {
            read("look", null)
        } else if (phase === "loading") {
            load()
        }
    }
    onActiveChanged: cameIntoSight()
    Component.onCompleted: cameIntoSight()

    // Another person: everything starts anew, and the next read decides. What is shown stays
    // until then; what was typed goes at once. A read still out belongs to the person before:
    // it is let go, and its answer is taken by nobody.
    function startAnew() {
        forgetTyped()
        if (phase === "gone") {
            return
        }
        phase = "loading"
        answered = false
        failure = ""
        lost = false
        checkWords = ""
        missing = false
        settling = false
        connectSaid = ""
        cancelConnect()
        readTicket = 0
        readKind = ""
        menu = []
        if (active) {
            load()
        }
    }

    Connections {
        target: apiClient
        function onExtensionControlSurfaceChanged() { root.take(false) }
        function onExtensionsStatusSummaryChanged() { root.take(false) }
        function onExtensionsCatalogChanged() { root.take(false) }
        function onExtensionUninstallingChanged() { root.takeRemoving() }
        function onExtensionsSecretsChanged() {
            if (root.answered && root.keysStore === null) {
                root.derive()
            }
        }
        function onExtensionsInstancesChanged() {
            root.copiesDoubted = false
            root.takeInstances(false)
        }
        function onExtensionControlActionCompleted(extensionId, actionId, message) {
            if (extensionId === root.extensionId && root.actionOut !== "" && actionId === root.actionOut) {
                root.actionDone = { actionId: actionId, words: root.text.actionDoneWords(message) }
            }
        }
        function onExtensionAccountSetupStarted(extensionId, instanceId, setupId, configureUrl) {
            if (extensionId !== root.extensionId || root.setup.state !== "starting" || instanceId !== root.setup.instanceId) {
                return
            }
            root.setupMisses = 0
            root.setup = { state: "waiting", words: root.text.waitingWords, setupId: setupId, instanceId: instanceId }
            // A sign-in about to run out is renewed first and the browser is not opened: no wait
            // for it, and the press says why when its ticket ends.
            var why = root.openOwnPage(configureUrl)
            if (why !== "") {
                root.cancelConnect()
                root.connectSaid = why
            }
        }
        function onExtensionAccountSetupStatusReceived(extensionId, instanceId, setupId, completed) {
            if (extensionId === root.extensionId && setupId === root.setup.setupId && root.setup.state === "waiting") {
                root.setupMisses = 0
            }
        }
        function onExtensionAccountSetupCompleted(extensionId, instanceId, setupId) {
            if (extensionId !== root.extensionId || setupId !== root.setup.setupId || root.setup.state !== "waiting") {
                return
            }
            root.setup = { state: "done", words: root.text.connectedWords, setupId: "", instanceId: instanceId }
            root.readAfterSetup = true
        }
        function onAuthTokenChanged() {
            if (apiClient.authToken === "") {
                root.cancelConnect()
                root.settling = false
                root.wasSignedOut = true
                root.forgetTyped()
                root.signedOut()
            } else if (root.wasSignedOut) {
                // A sign-in that comes back to a page that was kept: it may be another person.
                root.wasSignedOut = false
                root.startAnew()
            }
        }
        function onProfileSelected(profileId) { root.startAnew() }
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) {
                return
            }
            if (ticket === root.writeTicket) {
                // Heard here as well as by the pressed control's Ask, a turn later, so that a
                // live Ask's own handler has run first.
                var lostKind = root.writeKind
                Qt.callLater(function() { root.writeLost(ticket, lostKind, ok, result) })
            } else if (ticket === root.readTicket) {
                var kind = root.readKind
                root.readTicket = 0
                root.readKind = ""
                root.readEnded(kind, ok, result)
            } else if (ticket === root.statusTicket) {
                root.statusTicket = 0
                if (ok) {
                    root.take(true)
                }
                if (root.statusAgain) {
                    root.statusAgain = false
                    root.readStatus()
                }
            } else if (ticket === root.setupTicket) {
                root.setupTicket = 0
                root.setupEnded(ok, result)
            } else if (ticket === root.detailsTicket) {
                root.detailsTicket = 0
                if (ok) {
                    root.takeInstances(true)
                }
            } else if (root.lostReads.indexOf(ticket) >= 0) {
                // A read given up on answered after all: what it brought is taken.
                root.lostReads = root.lostReads.filter(function(one) { return one !== ticket })
                if (ok && root.phase !== "gone" && !root.refused()) {
                    root.phase = "ready"
                    root.answered = true
                    root.take(true)
                }
            }
        }
    }

    // The keys an extra still needs follow the keys the page's KeysStore holds.
    Connections {
        target: root.keysStore
        ignoreUnknownSignals: true
        function onHeldChanged() {
            if (root.answered) {
                root.derive()
            }
        }
    }

    LoadWatch {
        id: loadWatch
        ticket: root.readTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.readTicket) {
                return
            }
            var kind = root.readKind
            root.lostReads = root.lostReads.concat([ticket])
            root.readTicket = 0
            root.readKind = ""
            if (kind === "settle") {
                root.settling = false
            }
            if (!root.answered && root.phase === "loading") {
                root.phase = "failed"
                root.failure = Plain.reason(loadWatch.said)
            }
        }
    }
    // A save or button whose Ask went with its row and whose ticket never ends is let go.
    LoadWatch {
        id: writeWatch
        ticket: root.writeTicket
        limit: root.writeLimit
        onGaveUp: function(ticket) {
            root.writeLost(ticket, root.writeKind, false, ({ cancelled: true }))
        }
    }
    // The browser wait's check that never answers counts as one not answered.
    LoadWatch {
        id: setupWatch
        ticket: root.setupTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.setupTicket) {
                return
            }
            root.setupTicket = 0
            root.setupEnded(false, ({ failures: [{ endpoint: "", message: setupWatch.said }] }))
        }
    }
    // The status read after a write that never answers is let go, and one asked for meanwhile
    // goes.
    LoadWatch {
        id: statusWatch
        ticket: root.statusTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.statusTicket) {
                return
            }
            root.statusTicket = 0
            if (root.statusAgain) {
                root.statusAgain = false
                root.readStatus()
            }
        }
    }
}
