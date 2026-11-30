import QtQuick
import QtQuick.Controls
import Elixir 1.0
import ".."

// One add-on's own page in the Glasshouse look, and a set's page (Arr Stack), opened in the
// Add-ons place over the list. The server draws the page for an add-on itself; its sections
// become groups, its settings rows, its lists rows with their own small buttons, its notices
// lines with their button. Titles, labels and values are the server's as sent; the app's own
// words come from AddonsText.
//
//   the head      the add-on's tile, name, status word and line; the page's own buttons; More
//                 (Check again, Open its own page, Turn off or Turn on, Remove…)
//   left          "What's wrong" first when the add-on needs the person; the server's sections in
//                 its order; for a set, its parts (each opens its own page on the same stack) and
//                 its extras ("Add key", which saves the key and then turns the extra on); the
//                 saved keys ("Replace…", "Remove…")
//   right         "Right now" (what the server reports), the add-on's own web pages, and for a
//                 set "About it"
//   foot          "Details for fixing problems", closed, leading on to today's page of tools
// Below a content width of 1100 everything is one column: the left, then the right, then the
// details.
//
// The page owns its words and its two stores, and tells the stores when it is in sight. The
// store keeps its own copy of the add-on's page (the client keeps one slot for every add-on) and
// sends each save and button under the Ask of the control that was pressed: the control goes
// busy, then done or back, and the reason is said on that control's own row. One save or button
// at a time: while one is out, the other controls are not live; nor are they once the add-on is
// gone (the store is `locked`), when the head says no status and a set's parts open nothing. A
// sheet (a key, the values an action needs, a question) is built the first time it is wanted;
// every sheet closes when the store says to forget what was typed (a sign-out, another person).
Item {
    id: root
    objectName: "extensionControlView"             // the frame lights "Add-ons" by it

    // ---- what the opener hands in ----
    property StackView stackView: null
    property string extensionId: ""
    property string instanceId: ""

    // ---- what the frame reads ----
    readonly property bool seeThrough: true        // drawn on the window's own wash

    // What the page opens on its stack. A test may put stand-ins here.
    property var addonPage: addonStore.addonPageUrl
    property var fixingPage: addonStore.expertPageUrl

    // ---- the words and the stores ----
    readonly property bool active: visible && apiClient !== null && apiClient !== undefined
                                   && String(apiClient.authToken || "") !== ""
    readonly property alias text: pageWords
    readonly property alias store: addonStore
    readonly property alias keys: keyStore
    AddonsText { id: pageWords }
    AddonStore {
        id: addonStore
        extensionId: root.extensionId
        instanceId: root.instanceId
        text: pageWords
        active: root.active
        stackView: root.stackView
        page: root
        keysStore: keyStore
    }
    KeysStore {
        id: keyStore
        text: pageWords
        namesFrom: addonStore
        scopes: addonStore.keyScopes
        onlyKeys: addonStore.keyOnly
    }

    // ---- measures ----
    readonly property real contentWidth: Math.max(0, width - 2 * Tokens.margin)
    readonly property bool twoColumns: contentWidth >= 1100
    readonly property real leftWidth: twoColumns ? 744 : contentWidth
    readonly property real rightWidth: twoColumns ? contentWidth - 768 : contentWidth

    // ---- what is drawn when ----
    readonly property string phase: addonStore.phase
    readonly property bool showPage: phase === "ready" || phase === "gone"
    readonly property string panelKind: phase === "refusedOwner" ? "notOwner" : phase === "refusedSetUp" ? "ownerNotTold" : ""
    readonly property var wrong: addonStore.whatsWrong
    readonly property bool showWrong: showPage && wrong.shown === true
    readonly property bool nothingHere: phase === "ready" && !showWrong && !addonStore.isSet && addonStore.leftSections.count === 0
                                        && !addonStore.missing && !addonStore.lost
                                        && addonStore.rightSections.count === 0 && addonStore.metrics.count === 0
    readonly property var tile: {
        var look = pageWords.iconOf(addonStore.catalogRow, addonStore.item)
        var hue = look && Tokens[look.tone] !== undefined ? Tokens[look.tone] : Tokens.grey
        return { icon: look && look.icon ? look.icon : "grid", tone: hue }
    }

    // The page's own buttons, keyed by their id, so that an answer keeps each button and its press.
    KeyedListModel { id: headerList; keyFields: ["id"]; fields: ["id", "label", "kind", "action"] }
    function feedHeader() {
        var given = addonStore.headerActions || []
        var rows = []
        for (var i = 0; i < given.length; ++i) {
            if (given[i]) {
                rows.push({ id: String(given[i].id), label: String(given[i].label || ""), kind: String(given[i].kind || ""),
                            action: JSON.parse(JSON.stringify(given[i])) })
            }
        }
        headerList.setItems(rows)
    }
    // More, with what cannot be pressed while a save or button is out.
    readonly property var moreItems: {
        var given = addonStore.menu || []
        var waiting = addonStore.writing || header.menuAsk.busy
        var out = []
        for (var i = 0; i < given.length; ++i) {
            var one = given[i]
            out.push({ id: one.id, text: one.text, destructive: one.destructive === true,
                       enabled: one.enabled !== false && (one.id === "openOwnPage" || !waiting) })
        }
        return out
    }

    // ---- the presses ----

    // The Ask of the control pressed last: what the question of an action, asked after its keys
    // or its values, runs under.
    property Item pressing: null

    // Runs a button of the server's page and opens what its road asks for.
    function run(ask, action) {
        if (!ask || !action) {
            return
        }
        pressing = ask
        follow(ask, addonStore.runAction(ask, action))
    }
    function runWhatsWrong(ask) {
        pressing = ask
        follow(ask, addonStore.runWhatsWrong(ask))
    }
    function follow(ask, road) {
        var way = road && road.road ? road.road : ""
        if (way === "prompt") {
            openPrompt(ask, road.action)
        } else if (way === "keys") {
            openKeysFor(ask, road)
        } else if (way === "renewing") {
            say(ask, road.words)
        }
    }
    // Words on a control's own line that are not an answer of the server.
    function say(ask, plain) {
        if (!ask || ask.busy || String(plain || "") === "") {
            return
        }
        ask.again = null
        ask.retryVia = null
        ask.fail(plain)
    }
    function pickMore(id) {
        var ask = header.menuAsk
        if (id === "checkAgain") {
            addonStore.checkAgain(ask)
        } else if (id === "openOwnPage") {
            say(ask, addonStore.openOwn())
        } else if (id === "turnOff") {
            addonStore.turnOff(ask)
        } else if (id === "turnOn") {
            addonStore.turnOn(ask)
        } else if (id === "remove") {
            askRemove()
        } else if (String(id).indexOf("action:") === 0) {
            run(ask, addonStore.menuAction(id))
        }
    }
    // A set's parts open their own page, but not once the set is gone.
    readonly property bool partsOpen: addonStore.phase !== "gone" && !addonStore.missing
    function openPart(id) {
        if (partsOpen && stackView && String(id) !== "" && String(id) !== extensionId) {
            stackView.push(addonPage, { stackView: stackView, extensionId: String(id) })
        }
    }
    function openFixing() {
        if (stackView && extensionId !== "") {
            stackView.push(fixingPage, { stackView: stackView, focusExtensionId: extensionId })
        }
    }

    // ---- the sheets and the questions, each built the first time it is wanted ----
    readonly property var keySheet: keySlot.item
    readonly property var promptSheet: promptSlot.item
    readonly property var questionSheet: questionSlot.item

    function ask(question) {
        questionSlot.active = true
        questionSlot.item.ask(question)
    }
    function askRemove() {
        var q = pageWords.removeQuestion(addonStore.name, extensionId)
        var asking = header.menuAsk
        ask({ icon: "trash", title: q.title, message: q.message, confirmText: q.confirmText, cancelText: q.cancelText,
              destructive: true, accepted: function() { addonStore.remove(asking) } })
    }
    function askKeyRemove(secretId, name, extraTitle, rowAsk) {
        var q = pageWords.keyRemoveQuestion(name, extraTitle, addonStore.name)
        ask({ icon: "trash", title: q.title, message: q.message, confirmText: q.confirmText, cancelText: q.cancelText,
              destructive: true, accepted: function() { keyStore.remove(rowAsk, secretId) } })
    }
    function keySheetFor() {
        keySlot.active = true
        return keySlot.item
    }
    function openKeysFor(ask, road) {
        var missing = road.missing || []
        var keyNames = [], fieldNames = []
        for (var i = 0; i < missing.length; ++i) {
            keyNames.push(String(missing[i].key))
            fieldNames.push(String(missing[i].requiredField))
        }
        var action = road.action, params = road.params
        keySheetFor().start({ use: "action", info: { label: String(action.label || ""), requiredFields: fieldNames }, keys: keyNames,
                              ask: ask, send: function(a, values) { return addonStore.keysThenRun(a, action, values, params) } })
    }
    function openExtra(extensionId, rowAsk) {
        var extra = addonStore.extraOf(extensionId)
        if (extra === null) {
            return
        }
        var scope = String(extra.secretScopeInstanceId || "")
        var wanted = extra.secretKeys || []
        var required = extra.requiredFields || []
        var missing = scope !== "" ? addonStore.missingKeys(scope, wanted) : []
        if (missing.length === 0) {
            pressing = rowAsk
            addonStore.addExtra(rowAsk, extensionId, [])
            return
        }
        var fieldNames = []
        for (var i = 0; i < missing.length; ++i) {
            var at = -1
            for (var k = 0; k < wanted.length; ++k) {
                if (String(wanted[k]) === missing[i]) {
                    at = k
                }
            }
            fieldNames.push(at >= 0 && at < required.length ? String(required[at]) : missing[i])
        }
        var id = String(extensionId)
        pressing = rowAsk
        keySheetFor().start({ use: "extra", info: { title: String(extra.title || ""), description: String(extra.description || ""),
                                                    requiredFields: fieldNames },
                              keys: missing, ask: rowAsk,
                              send: function(a, values) { return addonStore.addExtra(a, id, values) } })
    }
    function openReplace(secretId, key, name, extraTitle, rowAsk) {
        var id = String(secretId)
        keySheetFor().start({ use: "replace", info: { name: name, extraTitle: extraTitle }, keys: [String(key)], ask: rowAsk,
                              send: function(a, values) { return keyStore.replace(a, id, values[0].value) } })
    }
    function askSecret(field, rowAsk) {
        var copy = JSON.parse(JSON.stringify(field))
        keySheetFor().start({ use: "field", info: { label: String(copy.label || ""), description: String(copy.description || "") },
                              keys: [String(copy.id)], ask: rowAsk,
                              send: function(a, values) { return addonStore.saveField(a, copy, values[0].value) } })
    }
    function openPrompt(ask, action) {
        promptSlot.active = true
        var asked = JSON.parse(JSON.stringify(action))
        promptSlot.item.start({ action: asked, ask: ask,
                                send: function(a, values) { return addonStore.continueAction(a, asked, addonStore.mergeParams(asked, values)).road !== "" } })
    }
    function closeSheets() {
        if (keySlot.item !== null) {
            keySlot.item.close()
        }
        if (promptSlot.item !== null) {
            promptSlot.item.close()
        }
        if (questionSlot.item !== null) {
            questionSlot.item.close()
        }
    }

    Connections {
        target: addonStore
        // The action asks its question now: after its values or its keys, or at once. A sheet
        // still open is closed first, so that the question is never asked over it.
        function onConfirmWanted(action, params) {
            var asking = root.pressing
            if (promptSlot.item !== null && promptSlot.item.opened) {
                promptSlot.item.close()
            }
            if (keySlot.item !== null && keySlot.item.opened) {
                keySlot.item.close()
            }
            var label = String(action.label || "")
            root.ask({ title: label, message: String(action.confirmText || ""), confirmText: label,
                       destructive: String(action.kind || "") === "danger",
                       accepted: function() { addonStore.sendAction(asking, action, params) } })
        }
        function onSignedOut() { root.closeSheets() }
        function onForgetTyped() { root.closeSheets() }
        function onHeaderActionsChanged() { root.feedHeader() }
        function onPhaseChanged() { root.takeKeyboard(false) }
    }
    Component.onCompleted: feedHeader()
    onVisibleChanged: takeKeyboard(true)

    // On opening, once the page is ready, the page itself takes the keyboard: Up and Down scroll it
    // at once and no control is ringed, as on the Add-ons page, until Tab is pressed. Coming back
    // into sight from a page above it, it takes the keyboard again when the keyboard is nowhere or
    // was left on one of its controls, so that nothing is ringed then either.
    property bool keyboardTaken: false
    function takeKeyboard(comingBack) {
        if (!visible || phase !== "ready" || (keyboardTaken && !comingBack)) {
            return
        }
        keyboardTaken = true
        Qt.callLater(function() {
            if (root.visible && (!comingBack || root.keyboardNowhereOrHere())) {
                root.forceActiveFocus()
            }
        })
    }
    // When the control that held the keyboard goes with its row, or a question closes whose
    // opener has gone, the keyboard is left with nobody. The page takes it then, a turn later,
    // so that Up and Down still scroll it and the next Tab starts at its first control.
    function keyboardWithNobody() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || (window && at === window.contentItem)) {
            return true
        }
        for (var up = root.parent; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true                 // a scope that holds the page, not a control
            }
        }
        return false
    }
    function rescueKeyboard() {
        if (root.visible && (root.phase === "ready" || root.phase === "gone") && root.keyboardWithNobody()) {
            root.forceActiveFocus()
        }
    }
    Connections {
        target: root.Window.window
        ignoreUnknownSignals: true
        function onActiveFocusItemChanged() {
            if (root.visible && root.keyboardTaken) {
                Qt.callLater(function() { root.rescueKeyboard() })
            }
        }
    }
    // No item has the keyboard, or only the window, a scope that holds the page, or something in it.
    function keyboardNowhereOrHere() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || (window && at === window.contentItem)) {
            return true
        }
        for (var up = root; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        for (var down = at; down !== null && down !== undefined; down = down.parent) {
            if (down === root) {
                return true
            }
        }
        return false
    }
    // The first Tab from the page goes to "What's wrong"'s button when it shows, else to the first
    // of the head's buttons; when neither is there, the window's own order goes on.
    function firstControl() {
        if (showWrong && wrongBlock.button.visible && wrongBlock.button.enabled) {
            return wrongBlock.button
        }
        var first = showPage ? header.firstButton() : null
        return first !== null && first !== undefined && first.visible && first.enabled ? first : null
    }
    Keys.onTabPressed: function(event) {
        var target = root.activeFocus && root.Window.window && root.Window.window.activeFocusItem === root
                     ? root.firstControl() : null
        if (target === null) {
            event.accepted = false
            return
        }
        target.forceActiveFocus(Qt.TabFocusReason)
    }

    // Up and Down scroll the page.
    Keys.onUpPressed: flick.contentY = Math.max(0, flick.contentY - 120)
    Keys.onDownPressed: flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + 120))

    // ---- the page ----

    // A group of the page that is not one of the server's sections: its title, its rows, a note.
    component Block: Column {
        id: block
        property string title: ""
        property string countWords: ""
        property string note: ""
        property string noteIcon: "check-circle"
        property string noteName: ""
        default property alias rows: blockGroup.content
        spacing: 0
        Item {
            width: parent.width; height: 32
            SectionHeader {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                small: true
                title: block.title
                detail: block.countWords
            }
        }
        Item { width: 1; height: 4 }
        Group { id: blockGroup; width: parent.width }
        Item { visible: block.note !== ""; width: 1; height: 10 }
        Row {
            visible: block.note !== ""
            x: 2
            width: parent.width - 4
            spacing: 7
            Icon { id: noteMark; name: block.noteIcon; size: 14; color: Tokens.text3; y: 1 }
            Txt {
                objectName: block.noteName
                width: parent.width - noteMark.width - 7
                text: block.note
                font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
    }

    Flickable {
        id: flick
        objectName: "addonScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.max(height, content.height + 48)
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Item {
            id: content
            x: Tokens.margin
            width: root.contentWidth
            height: {
                var bottom = 0
                if (root.showPage) {
                    // In two columns the right one may reach further down than the left and the
                    // details under it.
                    bottom = details.y + details.height
                    if (root.twoColumns) {
                        bottom = Math.max(bottom, rightColumn.y + rightColumn.height)
                    }
                } else if (panelSlot.active) {
                    bottom = panelSlot.y + panelSlot.height
                } else if (failedBlock.visible) {
                    bottom = failedBlock.y + failedBlock.height
                } else {
                    bottom = loadingRow.y + loadingRow.height
                }
                return bottom
            }

            // ---- before the first answer, and when it did not come ----
            Row {
                id: loadingRow
                objectName: "addonLoading"
                visible: root.phase === "loading"
                y: 24
                spacing: 9
                Spinner { size: 15; color: Tokens.text2; running: loadingRow.visible; anchors.verticalCenter: parent.verticalCenter }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: pageWords.loadingWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
            Item {
                id: failedBlock
                objectName: "addonLoadFailed"
                visible: root.phase === "failed"
                y: 24
                width: parent.width
                height: Math.max(36, failedWords.implicitHeight)
                Icon { x: 2; y: 9; name: "warning"; size: 15; color: Tokens.redText; strokeWidth: 2.0 }
                Txt {
                    id: failedWords
                    x: 26; y: 7
                    width: Math.max(0, parent.width - 26 - (tryAgain.visible ? tryAgain.width + 14 : 0))
                    // An add-on that is not there any more is said to be gone, with nothing to try again.
                    text: addonStore.lost ? pageWords.goneWords
                        : addonStore.failure !== "" ? pageWords.loadFailWords + " " + addonStore.failure : pageWords.loadFailWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Btn {
                    id: tryAgain
                    objectName: "addonTryAgain"
                    anchors.right: parent.right
                    visible: !addonStore.lost
                    text: pageWords.tryAgainWords
                    busy: addonStore.readTicket !== 0
                    onClicked: addonStore.load()
                }
            }

            // ---- a person the server refuses: the Add-ons page's refusal panel, as it is, with why
            // its "Check again" did not work under it ----
            Loader {
                id: panelSlot
                active: root.panelKind !== ""
                visible: active
                x: Math.round((parent.width - width) / 2)
                y: Math.max(24, Math.round((flick.height - height) / 2) - 24)
                sourceComponent: AddonsPanel {
                    text: pageWords
                    kind: root.panelKind
                    busy: addonStore.readTicket !== 0
                    failWords: addonStore.checkWords
                    onClicked: addonStore.load()
                }
            }

            // ---- the head ----
            AddonHeader {
                id: header
                visible: root.showPage
                y: 24
                width: parent.width
                words: pageWords
                icon: root.tile.icon
                tone: root.tile.tone
                name: addonStore.name
                statusWords: addonStore.status.words
                statusTone: addonStore.status.tone
                line: addonStore.line
                actions: headerList
                menuItems: root.moreItems
                blocked: addonStore.locked
                doneWordsFor: function(actionId) { return addonStore.doneWordsFor(actionId) }
                waitsFor: function(action) { return addonStore.waitsForAccount(action) }
                onActionAsked: function(action, ask) { root.run(ask, action) }
                onMenuPicked: function(id) { root.pickMore(id) }
            }
            Txt {
                id: goneLine
                objectName: "addonGone"
                visible: root.showPage && addonStore.goneLine !== ""
                x: 72
                y: header.y + header.height + 4
                width: Math.max(0, parent.width - 72)
                text: addonStore.goneLine
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            readonly property real bodyY: header.y + header.height + 28 + (goneLine.visible ? goneLine.height + 8 : 0)

            // ---- the left column ----
            Column {
                id: leftColumn
                objectName: "addonLeft"
                visible: root.showPage
                y: content.bodyY
                width: root.leftWidth
                spacing: 22

                Item {
                    visible: root.showWrong
                    width: parent.width
                    height: wrongBlock.height + 4
                    WhatsWrong {
                        id: wrongBlock
                        width: parent.width
                        words: pageWords
                        tone: root.wrong.tone || "calm"
                        text: root.wrong.text || ""
                        line: root.wrong.line || ""
                        buttonWords: root.wrong.buttonWords || ""
                        doneWords: addonStore.doneWordsFor(root.wrong.actionId || "")
                        blocked: addonStore.locked
                                 || (!!root.wrong.surfaceAction && addonStore.waitsForAccount(root.wrong.surfaceAction))
                        onPressed: root.runWhatsWrong(wrongBlock.ask)
                    }
                }

                Repeater {
                    model: addonStore.leftSections
                    AddonSection {
                        required property var model
                        width: root.leftWidth
                        sectionId: String(model.id)
                        title: String(model.title)
                        isAccount: model.isAccount === true
                        fields: model.fields
                        entities: model.entities
                        notices: model.notices
                        actions: model.actions
                        emptyWords: String(model.emptyWords)
                        countWords: String(model.countWords)
                        note: String(model.note)
                        store: addonStore
                        words: pageWords
                        onRunAsked: function(action, ask) { root.run(ask, action) }
                        onSecretAsked: function(field, ask) { root.askSecret(field, ask) }
                    }
                }

                // A set: its parts, then its extras.
                Item {
                    visible: addonStore.isSet && addonStore.parts.count > 0
                    width: parent.width
                    height: partsBlock.height + 4
                    Block {
                        id: partsBlock
                        objectName: "addonParts"
                        width: parent.width
                        title: pageWords.partsTitle(addonStore.name)
                        countWords: String(addonStore.parts.count)
                        note: addonStore.usesWords
                        noteIcon: "info"
                        noteName: "addonUses"
                        Repeater {
                            model: addonStore.parts
                            PartRow {
                                required property var model
                                required property int index
                                width: partsBlock.width
                                extensionId: String(model.id)
                                title: String(model.name)
                                line: String(model.line)
                                statusWords: String(model.statusWords)
                                statusTone: String(model.statusTone)
                                icon: root.partIcon(String(model.id))
                                tone: Tokens.indigo
                                opens: root.partsOpen
                                last: index === addonStore.parts.count - 1
                                onOpened: function(id) { root.openPart(id) }
                            }
                        }
                    }
                }
                Block {
                    objectName: "addonExtras"
                    visible: addonStore.isSet && addonStore.extras.count > 0
                    width: parent.width
                    title: pageWords.extrasTitle
                    Repeater {
                        model: addonStore.extras
                        EntityRow {
                            id: extraRow
                            required property var model
                            required property int index
                            width: root.leftWidth
                            form: "extra"
                            rowId: String(model.id)
                            title: String(model.title)
                            line: String(model.description)
                            statusWords: String(model.statusWords)
                            statusTone: String(model.statusTone)
                            actionWords: String(model.buttonWords)
                            extraAction: String(model.action) === "open" ? "open" : ""
                            note: addonStore.extraNote.extensionId === String(model.id) ? addonStore.extraNote.words : ""
                            noteTone: "bad"
                            store: addonStore
                            words: pageWords
                            last: index === addonStore.extras.count - 1
                            onExtraAsked: function(id) { root.openExtra(id, extraRow.ask) }
                            onOpenAsked: function(id) { root.openPart(id) }
                        }
                    }
                }

                // The keys saved for it.
                Block {
                    objectName: "addonKeys"
                    visible: keyStore.count > 0
                    width: parent.width
                    title: pageWords.keysTitle
                    Repeater {
                        model: keyStore.keys
                        EntityRow {
                            id: keyRow
                            required property var model
                            required property int index
                            width: root.leftWidth
                            form: "key"
                            rowId: String(model.secretId)
                            title: String(model.name)
                            line: String(model.addedWords)
                            store: addonStore
                            words: pageWords
                            last: index === keyStore.count - 1
                            onReplaceAsked: function(id) {
                                root.openReplace(id, String(keyRow.model.key), String(keyRow.model.name),
                                                 String(keyRow.model.extraTitle), keyRow.ask)
                            }
                            onRemoveAsked: function(id) {
                                root.askKeyRemove(id, String(keyRow.model.name), String(keyRow.model.extraTitle), keyRow.ask)
                            }
                        }
                    }
                }

                Txt {
                    objectName: "addonNothingHere"
                    visible: root.nothingHere
                    width: parent.width
                    text: pageWords.nothingHereWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
            }

            // ---- the right column (under the left one in a narrow window) ----
            Column {
                id: rightColumn
                objectName: "addonRight"
                visible: root.showPage
                x: root.twoColumns ? 768 : 0
                y: root.twoColumns ? content.bodyY
                                   : leftColumn.y + (leftColumn.height > 0 ? leftColumn.height + 22 : 0)
                width: root.rightWidth
                spacing: 22

                Block {
                    id: rightNow
                    objectName: "addonRightNow"
                    visible: addonStore.metrics.count > 0
                    width: parent.width
                    title: pageWords.rightNow
                    Repeater {
                        model: addonStore.metrics
                        ValueRow {
                            required property var model
                            required property int index
                            width: rightNow.width
                            valueId: String(model.id)
                            label: String(model.label)
                            // Nothing reported says "Not set".
                            value: model.value === undefined || model.value === null || model.value === "" ? null : model.value
                            words: pageWords
                            last: index === addonStore.metrics.count - 1
                        }
                    }
                }
                Repeater {
                    model: addonStore.rightSections
                    AddonSection {
                        required property var model
                        width: root.rightWidth
                        links: true
                        sectionId: String(model.id)
                        title: String(model.title)
                        actions: model.actions
                        store: addonStore
                        words: pageWords
                        onRunAsked: function(action, ask) { root.run(ask, action) }
                    }
                }
                Column {
                    visible: addonStore.isSet
                    width: parent.width
                    spacing: 12
                    Block {
                        id: about
                        objectName: "addonAbout"
                        width: parent.width
                        title: pageWords.aboutTitle
                        // A row whose value the app does not have is left out.
                        ValueRow {
                            visible: value !== ""
                            width: about.width
                            valueId: "madeBy"
                            label: pageWords.madeBy
                            value: addonStore.catalogRow ? String(addonStore.catalogRow.publisher_name || "").trim() : ""
                            strong: true
                            words: pageWords
                        }
                        ValueRow {
                            width: about.width
                            valueId: "cameFrom"
                            label: pageWords.cameFromLabel
                            value: root.cameFromWords
                            words: pageWords
                            last: !partsRow.visible
                        }
                        ValueRow {
                            id: partsRow
                            visible: addonStore.parts.count > 0
                            width: about.width
                            valueId: "parts"
                            label: pageWords.partsLabel
                            value: String(addonStore.parts.count)
                            words: pageWords
                            last: true
                        }
                    }
                    Txt {
                        objectName: "addonPartsNote"
                        // Only while there is a part to open: not on the page of a set that has gone.
                        visible: addonStore.phase !== "gone" && !addonStore.missing && addonStore.parts.count > 0
                        x: 2
                        width: parent.width - 4
                        text: pageWords.partsNote
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                    }
                }
            }

            // ---- the details, last ----
            AddonDetails {
                id: details
                visible: root.showPage
                y: root.twoColumns ? leftColumn.y + leftColumn.height + (leftColumn.height > 0 ? 14 : 0)
                                   : rightColumn.y + rightColumn.height + (rightColumn.height > 0 ? 14 : 0)
                width: root.leftWidth
                store: addonStore
                words: pageWords
                onOpened: addonStore.openDetails()
                onFixingAsked: root.openFixing()
                onRunAsked: function(action, ask) { root.run(ask, action) }
            }
        }
    }

    // Where it came from: a part says its set, by the name the status gives the set.
    readonly property string cameFromWords: {
        var held = addonStore.item
        var set = held ? String(held.bundleId || "") : ""
        if (set === extensionId) {
            set = ""
        }
        return pageWords.cameFrom(extensionId, coreIds, set, set !== "" ? addonStore.setNameOf(held) : "")
    }
    // What Elixir brings itself, for "Came from".
    readonly property var coreIds: {
        var given = apiClient ? apiClient.extensionsCore : null
        return given ? JSON.parse(JSON.stringify(given)) : []
    }
    // A part's tile, as its card on Add-ons has it.
    function partIcon(id) {
        var rows = addonStore.catalogue || []
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i] && String(rows[i].extension_id) === String(id)) {
                var look = pageWords.iconOf(rows[i], null)
                return look && look.icon ? look.icon : "grid"
            }
        }
        return "grid"
    }

    // The keyboard moved to a part of the page out of sight: it is scrolled into sight.
    function reveal(item) {
        var inner = flick.contentItem
        var up = item
        while (up !== null && up !== undefined && up !== inner) {
            up = up.parent
        }
        if (up !== inner) {
            return
        }
        var top = item.mapToItem(inner, 0, 0).y
        var y = flick.contentY
        if (top + item.height > y + flick.height) {
            y = top + item.height - flick.height + 16
        }
        if (top < y) {
            y = top - 16
        }
        flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y))
    }
    Connections {
        target: root.visible ? root.Window.window : null
        function onActiveFocusItemChanged() {
            var window = root.Window.window
            if (window && window.activeFocusItem) {
                root.reveal(window.activeFocusItem)
            }
        }
    }

    // The sheets and the questions are centred on this, above the page.
    Item {
        id: sheetLayer
        objectName: "addonSheets"
        anchors.fill: parent
        z: 10
        Loader {
            id: keySlot
            active: false
            sourceComponent: KeySheet {
                parent: sheetLayer
                words: pageWords
                blocked: addonStore.writing && !ask.busy
            }
        }
        Loader {
            id: promptSlot
            active: false
            sourceComponent: PromptSheet {
                parent: sheetLayer
                words: pageWords
                blocked: addonStore.writing && !ask.busy
            }
        }
        Loader {
            id: questionSlot
            active: false
            sourceComponent: ConfirmSheet {
                parent: sheetLayer
            }
        }
    }
}
