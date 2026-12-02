import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The install sheet, on the install's store and the stand-in client, built and opened the way the
// frame builds and opens it: a layer the size of the frame, a Loader made active at the first
// install, the store's "Open it" heard by the frame. What the drawings show at each step, the
// typed key that is hidden and emptied at the press and at every close, the keyboard (on the sheet
// itself when it opens, never left with nobody), the question before an install is stopped, the
// steps that are patched and never rebuilt, the moving bar, the line on Add-ons. Every timer of
// the store is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseInstallSheet"
    when: windowShown

    // A fresh stand-in for each test; the store finds it by this name, as it finds the app's.
    property var apiClient: null
    property var rig: null
    property var store: null

    Component { id: clientMaker; Support.AddonsClient {} }
    Component { id: barMaker; Addons.RunningBar { width: 478 } }

    // The frame, as far as the sheet sees it: the one install store, the layer the sheet is centred
    // on, the Loader that builds the sheet at its first use, openInstall and seeInstall, and
    // openAddon, which hears the store's "Open it".
    Component {
        id: rigMaker
        Item {
            id: frameStandIn
            anchors.fill: parent
            property alias store: installStore
            property alias sheetLayer: installLayer
            property alias slot: installSheetSlot
            property alias pageButton: pageButton
            property alias line: installLine
            property var opened: []
            property int seeCalls: 0
            readonly property var navigationStack: stackStandIn

            function openAddon(extensionId) { opened = opened.concat([extensionId]) }
            function openInstall(request) {
                var began = installStore.begin(request)
                if (!began && !installStore.unfinished) {
                    return false
                }
                installSheetSlot.active = true
                installSheetSlot.item.open()
                return true
            }
            function seeInstall() {
                seeCalls += 1
                if (installStore.kind === "") {
                    return false
                }
                installStore.reopen()
                installSheetSlot.active = true
                installSheetSlot.item.open()
                return true
            }

            Addons.StoreText { id: installText }
            Addons.InstallStore { id: installStore; words: installText }
            Connections {
                target: installStore
                function onOpenAddonAsked(extensionId) { frameStandIn.openAddon(extensionId) }
            }
            // The page under the sheet: where the keyboard was, and the page on top of the stack.
            Item {
                id: pageStandIn
                width: 400; height: 300
                Glasshouse.Btn { id: pageButton; objectName: "standInPageButton"; text: "Get more add-ons" }
                Addons.InstallLine { id: installLine; y: 60; store: installStore }
            }
            QtObject {
                id: stackStandIn
                property var currentItem: pageStandIn
            }
            Item {
                id: installLayer
                objectName: "installSheets"
                anchors.fill: parent
                Loader {
                    id: installSheetSlot
                    active: false
                    sourceComponent: Addons.InstallSheet { parent: installLayer; store: installStore; frame: frameStandIn }
                }
            }
        }
    }

    Window {
        id: testWindow
        width: 1440; height: 900
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }

    function init() {
        testWindow.width = 1440
        testWindow.height = 900
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        apiClient = createTemporaryObject(clientMaker, testCase)
        rig = createTemporaryObject(rigMaker, host)
        store = rig.store
        store.now = function() { return Date.parse("2026-11-30T12:00:00Z") }
    }
    function cleanup() {
        if (rig !== null && rig.slot.item !== null && rig.slot.item.opened) {
            store.startAnew()
            tryVerify(function() { return !rig.slot.item.visible }, 2000)
        }
        rig = null
        store = null
    }

    // ---- helpers ----

    function ids() { return apiClient.ids }
    function pass() {
        for (var i = 0; i < 6; ++i) {
            apiClient.turn()
            wait(0)
        }
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function fire(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        found.triggered()
        pass()
    }
    function view(phase, fields) {
        return apiClient.sampleInstallation(phase, fields)
    }
    function request(extra) {
        var made = { kind: "store", extensionId: ids().subtitleFinder, releaseId: ids().subtitleRelease,
                     name: "Subtitle Finder", publisher: "Harbour Labs", version: "2.3.1",
                     downloadUrl: "", packagePath: "", previewId: "" }
        for (var key in extra) {
            made[key] = extra[key]
        }
        return made
    }
    function searched() {
        apiClient.startMarketplaceSearch("", [])
        apiClient.storeSearchStarted(ids().queryId)
        apiClient.storeSearchArrives(apiClient.sampleStoreSearch(ids().queryId))
        pass()
    }
    function sheet() {
        verify(rig.slot.item !== null, "the sheet is built")
        return rig.slot.item
    }
    // Install pressed on a row of the store: the frame opens the sheet, the targets answer.
    function pressInstall(targets) {
        searched()
        verify(rig.openInstall(request()))
        tryCompare(sheet(), "opened", true)
        verify(apiClient.storeTargetsArrive(targets === undefined ? apiClient.sampleStoreTargets() : targets) !== 0)
        pass()
    }
    // The install started from the sheet, and the start's own read answered with `phase`.
    function openAt(phase, fields) {
        pressInstall()
        compare(count("storeStart"), 1)
        apiClient.storeStartAnswers(ids().operationId)
        answerWith(view(phase, fields))
    }
    function answerWith(given) {
        verify(apiClient.storeInstallationArrives(given) !== 0)
        pass()
        waitForRendering(sheet().contentItem)
    }
    function named(within, name) {
        var found = findChild(within, name)
        verify(found !== null, "an item named " + name)
        return found
    }
    function inSheet(name) {
        return named(sheet().contentItem, name)
    }
    function absent(name) {
        var found = findChild(sheet().contentItem, name)
        return found === null || !shown(found)
    }
    function shown(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible || at.opacity === 0) {
                return false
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
    // Every visible text's words under an item (a text input's own words left out).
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
    // A screen reader's name or description of any item under `within` that holds `value`.
    function spokenHolding(within, value) {
        var out = ""
        function walk(item) {
            if (out !== "") return
            var spoken = null
            try {
                spoken = item.Accessible
            } catch (none) {
                spoken = null
            }
            if (spoken) {
                if (String(spoken.name || "").indexOf(value) >= 0 || String(spoken.description || "").indexOf(value) >= 0) {
                    out = String(item.objectName || item)
                    return
                }
            }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(within)
        return out
    }
    function focusHolder() {
        return testWindow.activeFocusItem
    }
    function holdsFocusWithin(item) {
        for (var at = focusHolder(); at !== null && at !== undefined; at = at.parent) {
            if (at === item) {
                return true
            }
        }
        return false
    }
    // Any of the sheet's buttons holding the keyboard (it would be ringed).
    function ringedButton() {
        var names = ["installPrimary", "installSecondary", "installCancel", "installNoticeCheck", "sheetClose"]
        for (var i = 0; i < names.length; ++i) {
            var button = findChild(sheet().contentItem, names[i])
            if (button !== null && button.activeFocus) {
                return names[i]
            }
        }
        return ""
    }
    readonly property string copyId: "a1b2c3d4-e5f6-5a7b-8c9d-0e1f2a3b4c5d"
    function copyTargets() {
        var answer = apiClient.sampleStoreTargets()
        answer.new_instance = { expected_revision: 0, controls: { kind: "new_instance", extension_revision: 1 } }
        answer.instances = [{ instance_id: copyId, name: "Subtitles at home", enabled: true, expected_revision: 1,
                              controls: { kind: "existing", extension_revision: 1, instance_revision: 1 }, pending: false }]
        return answer
    }
    readonly property string setRunId: "73705517-cd00-523e-b1ab-67da8e26b5a3"

    // ---- 1. the drawing at "Allow what it needs" ----

    function test_allow_drawn() {
        openAt("awaiting_approval")
        var s = sheet()
        compare(s.objectName, "installSheet")
        compare(s.title, "Install Subtitle Finder")
        compare(s.subtitle, "by Harbour Labs")
        compare(named(s.contentItem, "sheetTitle").text, "Install Subtitle Finder")
        compare(named(s.contentItem, "sheetSubtitle").text, "by Harbour Labs")
        compare(inSheet("installStepDone:1").text, "Checked against its public source")
        verify(shown(inSheet("installStepDone:1")))
        compare(inSheet("installStep:2").mark, "wait")
        var said = wordsShown(s.contentItem)
        verify(said.indexOf("It will be able to:") >= 0, said)
        verify(said.indexOf("Reach the internet") >= 0, said)
        verify(said.indexOf("It asks for:") >= 0, said)
        verify(said.indexOf("Subtitle service key") >= 0, said)
        verify(said.indexOf("Details") >= 0, said)
        verify(said.indexOf("Version 2.3.1 · the limits it asks for") >= 0, said)
        verify(shown(inSheet("installAbility:network.egress")))
        verify(shown(inSheet("installAsk:subtitle_service_key")))
        var tick = inSheet("installAutoUpdates")
        compare(tick.text, "Update it by itself when there is a new version")
        verify(!tick.checked)
        compare(inSheet("installCancel").text, "Cancel install")
        verify(shown(inSheet("installCancel")))
        compare(inSheet("installPrimary").text, "Allow and continue")
        verify(shown(inSheet("installPrimary")))
        compare(s.width, 560)
        // The tick follows the store: a press asks, the store holds the choice.
        mouseClick(tick)
        verify(store.autoUpdates)
        tryCompare(tick, "checked", true)
        // Details opens on a press and is built only then.
        verify(absent("installDetailsBody"))
        mouseClick(inSheet("installDetails"))
        tryVerify(function() { return !absent("installDetailsBody") })
        compare(inSheet("installDetailsRow:memory").label, "Memory")
        verify(said.indexOf("Allow and continue") >= 0)
        // Allow sends the tick with it.
        mouseClick(inSheet("installPrimary"))
        compare(count("storeAction"), 1)
        compare(apiClient.lastRequest("storeAction").body.request.automatic_updates, true)
        verify(inSheet("installPrimary").busy)
        verify(!inSheet("installCancel").enabled)
        verify(!inSheet("installAutoUpdates").enabled)
        verify(s.busy)
    }

    // ---- 2. the key step: one hidden field, and Continue ----

    function test_key_step_drawn_and_field_hidden() {
        openAt("awaiting_setup")
        compare(inSheet("installStep:3").mark, "wait")
        compare(inSheet("installKeysLine").text, "Subtitle Finder asks for one key.")
        var field = inSheet("keySheetField:subtitle_service_key")
        compare(field.label, "Subtitle service key")
        compare(field.placeholder, "Leave empty to skip")
        compare(inputOf(field).echoMode, TextInput.Password)
        verify(shown(inSheet("keySheetReveal:subtitle_service_key")))
        var lockLine = named(field, "keyFieldLockLine")
        verify(shown(lockLine))
        verify(wordsShown(lockLine).indexOf("Kept on your server. It is never shown again.") >= 0)
        tryVerify(function() { return inputOf(field).activeFocus }, 2000, "typing is what the step is for")
        var typed = "s3cretKeyValue"
        type(typed)
        compare(field.text, typed)
        var said = wordsShown(sheet().contentItem)
        for (var i = 0; i < said.length; ++i) {
            verify(said[i].indexOf(typed) < 0, "shown as words: " + said[i])
        }
        compare(spokenHolding(sheet().contentItem, typed), "")
        compare(inSheet("installPrimary").text, "Continue")
        verify(inSheet("installPrimary").enabled)
    }

    function test_continue_reads_the_fields_and_empties_them_at_once() {
        openAt("awaiting_setup")
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        var typed = "k3y-at-the-press"
        type(typed)
        mouseClick(inSheet("installPrimary"))
        compare(field.text, "", "the field is empty the moment Continue is pressed")
        verify(!inputOf(field).canUndo)
        compare(count("storeAction"), 1)
        compare(apiClient.lastRequest("storeAction").action, "setup")
        compare(apiClient.lastRequest("storeAction").body.request.credentials[0].value, "<hidden>")
        compare(apiClient.timesSent(typed), 1)
        compare(store.keysTyped, 1)
        verify(inSheet("installPrimary").busy)
        apiClient.storeActionAnswers("setup")
        answerWith(view("awaiting_commit"))
        compare(inSheet("installStepDone:3").text, "Key saved")
        compare(inSheet("installPrimary").text, "Turn on")
    }

    function test_continue_during_a_check_keeps_the_key_until_it_goes() {
        openAt("awaiting_setup")
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("owed-key")
        // "See steps" again: the app's own check goes out.
        verify(rig.seeInstall())
        verify(apiClient.marketplaceInstallationPolling)
        mouseClick(inSheet("installPrimary"))
        verify(store.owed)
        compare(count("storeAction"), 0)
        verify(inSheet("installPrimary").busy, "the press is said on its own button")
        verify(!inSheet("installCancel").enabled)
        compare(field.text, "owed-key", "the key stays in its field until the set-up really goes")
        answerWith(view("awaiting_setup"))
        compare(count("storeAction"), 1)
        compare(apiClient.lastRequest("storeAction").action, "setup")
        compare(apiClient.timesSent("owed-key"), 1)
        compare(field.text, "")
    }

    function test_return_in_a_key_field_presses_continue() {
        openAt("awaiting_setup")
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("abc")
        keyClick(Qt.Key_Return)
        compare(count("storeAction"), 1)
        compare(field.text, "")
    }

    // ---- 3. the board of states ----

    function test_states_board_data() {
        return [{ tag: "started" }, { tag: "still working" }, { tag: "the download failed" },
                { tag: "a set after it is turned on" }, { tag: "ready to turn on" }, { tag: "installed" }]
    }
    function test_states_board(data) {
        if (data.tag === "started" || data.tag === "still working") {
            openAt("awaiting_approval", { phase: "queued", available_actions: ["cancel"] })
            compare(inSheet("installStep:1").mark, "busy")
            verify(shown(inSheet("installStepBar:1")))
            compare(inSheet("installStepWords:1").text, "Waiting its turn. This can take a few minutes.")
            verify(absent("installStepCanClose:1"))
            compare(inSheet("installCancel").text, "Cancel install")
            verify(absent("installPrimary"))
            if (data.tag === "still working") {
                fire("installSlowTimer")
                compare(inSheet("installStepWords:1").text, "Still working. This can take a while.")
                compare(inSheet("installStepCanClose:1").text, "You can close this. The install carries on.")
                verify(shown(inSheet("installStepCanClose:1")))
            }
        } else if (data.tag === "the download failed") {
            openAt("recovery_required")
            compare(inSheet("installStep:1").mark, "fail")
            compare(inSheet("installStepProblem:1").text, "Could not get it.")
            compare(inSheet("installStepLine:1").text, "No server that shares it could be reached, or the copy did not match its public source. Nothing was installed.")
            compare(inSheet("installStep:1").Accessible.description,
                    "Could not get it. No server that shares it could be reached, or the copy did not match its public source. Nothing was installed.")
            compare(inSheet("installCancel").text, "Cancel install")
            compare(inSheet("installPrimary").text, "Try again")
        } else if (data.tag === "a set after it is turned on") {
            verify(store.lookOnce())
            answerOnly(apiClient.sampleSetInstallation("awaiting_commit"))
            verify(rig.seeInstall())
            tryCompare(sheet(), "opened", true)
            pass()
            compare(inSheet("installPrimary").text, "Turn on")
            mouseClick(inSheet("installPrimary"))
            apiClient.storeActionAnswers("activate")
            answerWith(apiClient.sampleSetInstallation("activated"))
            compare(store.state, "setRun")
            verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
            pass()
            fire("installSetTimer")
            apiClient.runsArrive([{ run_id: setRunId, source: "blueprint", status: "running",
                                    plan_json: { blueprint_id: ids().setupPart }, created_at: "2026-11-30T12:00:30Z" }])
            pass()
            fire("installSetTimer")
            apiClient.storeRunDetailArrives(apiClient.sampleSetRun(3))
            pass()
            waitForRendering(sheet().contentItem)
            for (var n = 1; n <= 4; ++n) {
                compare(inSheet("installStep:" + n).mark, "done")
            }
            compare(inSheet("installStepDone:2").text, "Allowed")
            compare(inSheet("installStepDone:3").text, "Nothing to set up")
            verify(shown(inSheet("installSetBlock")))
            compare(inSheet("installBlockTitle").text, "Arr Stack is setting up its apps.")
            compare(inSheet("installSetCount").text, "3 of 8: starting its apps")
            verify(wordsShown(sheet().contentItem).indexOf("This can take a few minutes. You can close this.") >= 0)
            compare(inSheet("installSecondary").text, "Open it")
            compare(inSheet("installPrimary").text, "Done")
        } else if (data.tag === "ready to turn on") {
            openAt("awaiting_commit")
            compare(inSheet("installStep:4").mark, "wait")
            var said = wordsShown(sheet().contentItem)
            verify(said.indexOf("Ready to turn on.") >= 0, said)
            verify(said.indexOf("Nothing runs until you turn it on.") >= 0, said)
            compare(inSheet("installPrimary").text, "Turn on")
            compare(inSheet("installCancel").text, "Cancel install")
        } else {
            openAt("activated")
            compare(store.state, "installed")
            verify(shown(inSheet("installInstalled")))
            compare(inSheet("installBlockTitle").text, "Subtitle Finder is installed.")
            compare(inSheet("installBlockLine").text, "It shows with your other add-ons.")
            compare(inSheet("installSecondary").text, "Open it")
            compare(inSheet("installPrimary").text, "Done")
            compare(inSheet("installPrimary").width, 96)
            verify(absent("installCancel"))
        }
    }
    function answerOnly(given) {
        verify(apiClient.storeInstallationArrives(given) !== 0)
        pass()
    }

    // ---- 4. the keyboard ----

    function test_sheet_opens_with_no_ring() {
        rig.pageButton.forceActiveFocus()
        openAt("awaiting_approval")
        tryVerify(function() { return holdsFocusWithin(sheet().contentItem) }, 2000, "the sheet holds the keyboard")
        compare(ringedButton(), "")
        verify(!inSheet("installDetails").activeFocus)
        verify(!inSheet("installAutoUpdates").activeFocus)
        verify(inSheet("installBody").activeFocus)
        // Down scrolls the body, when it scrolls; Tab reaches the first control.
        keyClick(Qt.Key_Tab)
        verify(focusHolder() !== inSheet("installBody"))
        verify(holdsFocusWithin(sheet().contentItem))
    }

    function test_sheet_opens_on_the_key_field_at_the_key_step() {
        verify(store.lookOnce())
        answerOnly(view("awaiting_setup"))
        verify(rig.seeInstall())
        tryCompare(sheet(), "opened", true)
        pass()
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        compare(ringedButton(), "")
    }

    function test_keyboard_moves_when_its_button_goes() {
        openAt("awaiting_approval")
        var primary = inSheet("installPrimary")
        primary.forceActiveFocus()
        verify(primary.activeFocus)
        keyClick(Qt.Key_Return)
        compare(count("storeAction"), 1)
        apiClient.storeActionAnswers("approve")
        answerWith(view("awaiting_approval", { phase: "staging", available_actions: ["cancel"], preparation: null,
                                               latest_action: { request_id: apiClient.lastRequest("storeAction").mutationId,
                                                                kind: "approve", status: "acknowledged" } }))
        compare(inSheet("installStep:3").mark, "busy")
        verify(absent("installPrimary"))
        tryVerify(function() { return holdsFocusWithin(sheet().contentItem) }, 2000, "the keyboard is not left with nobody")
        verify(focusHolder() !== testWindow.contentItem)
        // The step now waits for a key: the key field takes the keyboard.
        fire("installCheckTimer")
        answerWith(view("awaiting_setup"))
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000, "the keyboard is on step 3's control")
    }

    // The keyboard is on a part a person can see and use: the sheet's body, or a live control
    // shown in it. Never on a step's frame or on a part that is no longer shown.
    function keyboardOnALivePart() {
        var at = focusHolder()
        if (at === null || at === undefined || !holdsFocusWithin(sheet().contentItem) || !shown(at)) {
            return false
        }
        if (at === inSheet("installBody")) {
            return true
        }
        return at.activeFocusOnTab === true && at.enabled === true
    }
    function holderName() {
        var at = focusHolder()
        var path = []
        for (var up = at; up !== null && up !== undefined && path.length < 4; up = up.parent) {
            path.push(String(up.objectName || up))
        }
        return path.join(" < ")
    }

    // When the step that holds the keyboard closes, the keyboard goes to the step now open's first
    // control, else the main button, else the sheet's body; never to the closed step's frame.
    function test_keyboard_leaves_a_step_that_closes_data() {
        return [{ tag: "the key step, after Continue" }, { tag: "the review, after Allow" }]
    }
    function test_keyboard_leaves_a_step_that_closes(data) {
        if (data.tag === "the key step, after Continue") {
            openAt("awaiting_setup")
            var field = inSheet("keySheetField:subtitle_service_key")
            tryVerify(function() { return inputOf(field).activeFocus }, 2000)
            type("abc")
            keyClick(Qt.Key_Return)
            compare(count("storeAction"), 1)
            apiClient.storeActionAnswers("setup")
            answerWith(view("awaiting_commit"))
            compare(inSheet("installStep:4").mark, "wait")
            tryVerify(keyboardOnALivePart, 2000, "the keyboard is on " + holderName())
            verify(!holdsFocusWithin(inSheet("installStep:3")), "not on the closed step: " + holderName())
            compare(focusHolder(), inSheet("installPrimary"))
            compare(inSheet("installPrimary").text, "Turn on")
        } else {
            openAt("awaiting_approval")
            var details = inSheet("installDetails")
            details.forceActiveFocus()
            verify(details.activeFocus)
            inSheet("installPrimary").clicked()
            compare(count("storeAction"), 1)
            details.forceActiveFocus()
            apiClient.storeActionAnswers("approve")
            answerWith(view("awaiting_approval", { phase: "staging", available_actions: ["cancel"], preparation: null,
                                                   latest_action: { request_id: apiClient.lastRequest("storeAction").mutationId,
                                                                    kind: "approve", status: "acknowledged" } }))
            compare(inSheet("installStep:3").mark, "busy")
            tryVerify(keyboardOnALivePart, 2000, "the keyboard is on " + holderName())
            verify(!holdsFocusWithin(inSheet("installStep:2")), "not on the closed step: " + holderName())
        }
    }

    // ---- 6, 7. closing ----

    function test_close_empties_the_key_fields() {
        openAt("awaiting_setup")
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("typed-then-closed")
        mouseClick(inSheet("keySheetReveal:subtitle_service_key"))
        verify(field.revealed)
        mouseClick(inSheet("sheetClose"))
        tryVerify(function() { return !sheet().visible }, 2000)
        compare(field.text, "")
        verify(!field.revealed)
        verify(!store.sheetOpen)
        compare(apiClient.timesSent("typed-then-closed"), 0)
        // Opened again ("See steps"), typed again, closed with Escape.
        verify(rig.seeInstall())
        tryCompare(sheet(), "opened", true)
        pass()
        field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("again")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet().visible }, 2000)
        compare(field.text, "")
        // Opened again and signed out: the store forgets; the sheet closes, the field empty.
        verify(rig.seeInstall())
        tryCompare(sheet(), "opened", true)
        pass()
        field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("third")
        var lastText = field.text
        field.textChanged.connect(function() { lastText = field.text })
        apiClient.signOut()
        pass()
        tryVerify(function() { return !sheet().visible }, 2000)
        compare(lastText, "", "emptied before the store let the step go")
        compare(apiClient.timesSent("third"), 0)
        compare(store.state, "idle")
    }

    function test_close_waits_while_a_press_is_out() {
        openAt("awaiting_approval")
        mouseClick(inSheet("installPrimary"))
        verify(store.pressing)
        verify(sheet().busy)
        verify(!inSheet("sheetClose").enabled)
        keyClick(Qt.Key_Escape)
        wait(100)
        verify(sheet().opened)
        mouseClick(inSheet("sheetClose"))
        wait(100)
        verify(sheet().opened)
        verify(store.sheetOpen)
    }

    // ---- 8. the question before stopping ----

    function test_cancel_question_words_and_safe_button() {
        openAt("awaiting_approval")
        mouseClick(inSheet("installCancel"))
        var question = sheet().question
        tryCompare(question, "opened", true)
        compare(question.title, "Stop this install?")
        compare(question.message, "Anything already turned on stays.")
        var keep = named(question.contentItem, "confirmCancel")
        var stop = named(question.contentItem, "confirmAccept")
        compare(keep.text, "Keep installing")
        compare(stop.text, "Stop install")
        verify(keep.activeFocus)
        verify(sheet().opened, "the install sheet stays open under the question")
        // Keep installing: nothing sent.
        mouseClick(keep)
        tryVerify(function() { return !question.visible }, 2000)
        compare(count("storeAction"), 0)
        verify(sheet().opened)
        // Stop install: one cancel.
        mouseClick(inSheet("installCancel"))
        tryCompare(question, "opened", true)
        mouseClick(named(question.contentItem, "confirmAccept"))
        tryVerify(function() { return !question.visible }, 2000)
        compare(count("storeAction"), 1)
        compare(apiClient.lastRequest("storeAction").action, "cancel")
        verify(inSheet("installCancel").busy)
        // The cancel is taken and the server is stopping: still busy, and nothing more is live.
        apiClient.storeActionAnswers("cancel")
        answerWith(view("cancelling"))
        compare(store.state, "stopping")
        verify(!store.pressing)
        verify(inSheet("installCancel").busy)
        compare(inSheet("installStepWords:" + store.step).text, "Stopping the install.")
    }

    // A stop that failed: the step keeps its own button, and the stop is tried again only through
    // "Cancel install" and its question.
    function test_failed_cancel_tries_again_only_through_the_question() {
        openAt("awaiting_approval")
        mouseClick(inSheet("installCancel"))
        var question = sheet().question
        tryCompare(question, "opened", true)
        mouseClick(named(question.contentItem, "confirmAccept"))
        tryVerify(function() { return !question.visible }, 2000)
        compare(count("storeAction"), 1)
        verify(apiClient.storeRequestFails(["storeAction"], "Service Unavailable", undefined, { status: 503 }) !== 0)
        pass()
        answerWith(view("awaiting_approval"))
        compare(inSheet("installStepProblem:2").text, "Could not stop the install.")
        compare(inSheet("installPrimary").text, "Allow and continue")
        compare(inSheet("installCancel").text, "Cancel install")
        mouseClick(inSheet("installCancel"))
        tryCompare(question, "opened", true)
        compare(count("storeAction"), 1, "nothing is sent before the question is answered")
        mouseClick(named(question.contentItem, "confirmAccept"))
        tryVerify(function() { return !question.visible }, 2000)
        compare(count("storeAction"), 2)
        compare(apiClient.lastRequest("storeAction").action, "cancel")
    }

    function test_a_stopped_install_says_so_and_what_became_of_it() {
        openAt("cancelled")
        compare(store.state, "stopped")
        verify(shown(inSheet("installEnded")))
        compare(inSheet("installBlockTitle").text, "This install was stopped.")
        compare(inSheet("installBlockLine").text, "Nothing new was turned on.")
        compare(inSheet("installSecondary").text, "Close")
    }

    // ---- 9. Open it ----

    function test_open_it_goes_through_the_frame() {
        openAt("activated")
        var openIt = inSheet("installSecondary")
        compare(openIt.text, "Open it")
        mouseClick(openIt)
        compare(rig.opened, [ids().subtitleFinder])
        tryVerify(function() { return !sheet().visible }, 2000)
        compare(store.state, "idle")
        verify(!store.sheetOpen)
    }

    function test_done_closes_and_the_store_goes_idle() {
        openAt("activated")
        mouseClick(inSheet("installPrimary"))
        tryVerify(function() { return !sheet().visible }, 2000)
        compare(store.state, "idle")
        compare(rig.opened.length, 0)
    }

    // ---- 10. the steps are patched, never rebuilt ----

    function test_steps_are_not_rebuilt() {
        openAt("awaiting_setup")
        var first = inSheet("installStep:1")
        var third = inSheet("installStep:3")
        verify(rig.seeInstall())
        answerWith(view("awaiting_commit"))
        verify(inSheet("installStep:1") === first, "the first step's item stays")
        verify(inSheet("installStep:3") === third, "the third step's item stays")
        compare(third.mark, "done")
        compare(inSheet("installStep:4").mark, "wait")
        compare(first.Accessible.name, "Get and check it, done")
        compare(inSheet("installStep:4").Accessible.name, "Turn it on, waits for you")
    }

    // ---- 11. the bar that moves ----

    function test_running_bar_moves() {
        var bar = createTemporaryObject(barMaker, host)
        verify(bar !== null)
        verify(bar.indeterminate)
        var before = bar.sweep
        wait(250)
        verify(bar.sweep !== before, "the runner moves while the bar is shown")
        bar.visible = false
        wait(50)
        var hidden = bar.sweep
        wait(250)
        compare(bar.sweep, hidden, "and stops when it is hidden")
    }

    // ---- 12. narrow ----

    function test_narrow_keeps_560() {
        testWindow.width = 1000
        testWindow.height = 720
        openAt("awaiting_approval")
        compare(sheet().width, 560)
        verify(sheet().x >= 0)
        verify(sheet().height <= 720)
    }

    // ---- the parts of the sheet beside the steps ----

    function test_notice_says_could_not_check_with_check_again() {
        openAt("preparing")
        verify(absent("installNotice"))
        fire("installCheckTimer")
        apiClient.storeRequestFails(["storeStatus"], "Internal Server Error", undefined, { status: 500 })
        pass()
        compare(inSheet("installNoticeWords").text, "Could not check. Trying again.")
        verify(absent("installNoticeCheck"))
        for (var i = 1; i < 12; ++i) {
            fire("installCheckTimer")
            verify(apiClient.storeRequestFails(["storeStatus"], "Internal Server Error", undefined, { status: 500 }) !== 0)
            pass()
        }
        compare(inSheet("installNoticeWords").text, "Could not check.")
        var check = inSheet("installNoticeCheck")
        verify(shown(check))
        compare(check.text, "Check again")
        var before = count("storeStatus")
        mouseClick(check)
        compare(count("storeStatus"), before + 1)
        verify(check.busy || absent("installNoticeCheck"))
    }

    function test_choosing_a_copy_or_a_new_one() {
        pressInstall(copyTargets())
        compare(store.state, "choosing")
        verify(shown(inSheet("installChoice")))
        verify(absent("installStep:1"))
        var asNew = inSheet("installChoose:new")
        var over = inSheet("installChoose:" + copyId)
        compare(asNew.text, "As a new add-on")
        compare(over.text, "In place of Subtitles at home")
        verify(asNew.checked)
        compare(inSheet("installName").text, "Subtitle Finder")
        compare(inSheet("installPrimary").text, "Install")
        compare(inSheet("installSecondary").text, "Cancel")
        mouseClick(over)
        tryCompare(over, "checked", true)
        verify(absent("installName"))
        mouseClick(inSheet("installPrimary"))
        compare(count("storeStart"), 1)
        compare(apiClient.lastRequest("storeStart").body.target.instance_id, copyId)
    }

    function test_choosing_says_a_bad_name_and_install_waits() {
        pressInstall(copyTargets())
        var name = inSheet("installName")
        mouseClick(name)
        keySequence(StandardKey.SelectAll)
        keyClick(Qt.Key_Delete)
        compare(store.nameError, "Give it a name.")
        compare(name.error, "Give it a name.")
        verify(!inSheet("installPrimary").enabled)
        type("Subs")
        compare(name.error, "")
        verify(inSheet("installPrimary").enabled)
        keyClick(Qt.Key_Return)
        compare(count("storeStart"), 1)
        compare(apiClient.lastRequest("storeStart").body.target.name, "Subs")
    }

    function test_refused_in_the_middle_shows_the_panels_words() {
        openAt("preparing")
        fire("installCheckTimer")
        apiClient.refuseNotOwner("storeStatus")
        pass()
        compare(store.state, "refused")
        waitForRendering(sheet().contentItem)
        verify(absent("installStep:1"))
        verify(shown(inSheet("installEnded")))
        compare(inSheet("installBlockTitle").text, "Add-ons are looked after by the person who runs this server.")
        compare(inSheet("installPrimary").text, "Close")
        waitForRendering(sheet().contentItem)
        mouseClick(inSheet("installPrimary"))
        tryVerify(function() { return !sheet().visible }, 2000)
    }

    // "Check again" on a refused install starts anew, and the sheet closes by its own close: it
    // fades out (still shown right after) and stays the same sheet for the next install.
    function test_check_again_on_a_refused_install_still_fades() {
        openAt("preparing")
        fire("installCheckTimer")
        apiClient.refuseNotOwner("storeStatus")
        pass()
        compare(store.state, "refused")
        var s = sheet()
        verify(s.opened)
        store.act("checkAgain")
        verify(rig.slot.active)
        verify(rig.slot.item === s, "the same sheet")
        verify(s.visible, "still shown right after the close: it fades")
        tryVerify(function() { return !s.visible }, 2000)
        verify(rig.slot.active)
        verify(rig.slot.item === s, "the same sheet after the fade")
    }

    function test_a_set_from_a_list_shows_its_plan_and_confirms_once() {
        verify(rig.openInstall({ kind: "listSet", extensionId: apiClient.samplePlan().blueprint_id, releaseId: "",
                                 name: "Arr Stack", publisher: "", version: "",
                                 downloadUrl: "https://lists.example.test/arr-stack.zip", packagePath: "", previewId: "" }))
        tryCompare(sheet(), "opened", true)
        apiClient.installAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        apiClient.storePlanArrives(apiClient.samplePlan())
        apiClient.desiredArrive([])
        pass()
        waitForRendering(sheet().contentItem)
        compare(inSheet("installStep:2").mark, "wait")
        verify(shown(inSheet("installPlanApps")))
        compare(inSheet("installPrimary").text, "Allow and continue")
        verify(absent("installCancel"))
        mouseClick(inSheet("installPrimary"))
        compare(count("planConfirm"), 1)
    }

    // A plan of the tests' own, from the sample's with `fields` laid over it: the sample's own
    // plan has no apps.
    function listPlan(fields) {
        var plan = apiClient.samplePlan()
        for (var key in fields) {
            plan[key] = fields[key]
        }
        return plan
    }
    function ensureApp(extensionId) {
        return { type: "ensure_instance_installed", instance: { extension_id: extensionId, name: "default" } }
    }
    function otherNeed(code) {
        return { code: code, extension_id: ids().prowlarr, instance_id: "", instance_name: "default", missing: [] }
    }
    // A set from a list opened at its review, with `plan` as the server's plan.
    function openListSet(plan) {
        verify(rig.openInstall({ kind: "listSet", extensionId: plan.blueprint_id, releaseId: "",
                                 name: "Arr Stack", publisher: "", version: "",
                                 downloadUrl: "https://lists.example.test/arr-stack.zip", packagePath: "", previewId: "" }))
        tryCompare(sheet(), "opened", true)
        apiClient.installAnswers()
        apiClient.catalogArrives(apiClient.sampleCatalog())
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.statusArrives(apiClient.sampleStatus())
        pass()
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        waitForRendering(sheet().contentItem)
        compare(inSheet("installStep:2").mark, "wait")
    }
    // Where an item's right edge falls, in the review's own frame.
    function rightEdgeIn(item, within) {
        return item.mapToItem(within, item.width, 0).x
    }

    function test_a_set_from_a_list_shows_its_stages_in_details() {
        openListSet(listPlan({ actions: [ensureApp(ids().prowlarr), ensureApp(ids().qbittorrent), ensureApp(ids().debrid)] }))
        var details = inSheet("installDetails")
        verify(shown(details), "a set from a list has Details too")
        compare(inSheet("installDetailsLine").text, "3 steps in 8 stages")
        verify(absent("installPlanCount"), "the count is Details' closed line, not a line of its own")
        verify(absent("installDetailsBody"))
        mouseClick(details)
        tryVerify(function() { return !absent("installDetailsStages") })
        var stages = apiClient.setStages
        for (var i = 0; i < stages.length; ++i) {
            var row = inSheet("installDetailsStage:" + i)
            verify(shown(row))
            compare(row.text, store.words.stageWords(stages[i][0]))
        }
        compare(inSheet("installDetailsStage:0").text, "getting its parts")
        compare(inSheet("installDetailsStage:7").text, "joining its apps to each other")
        verify(absent("installDetailsBody"), "a set's Details holds no add-on's limits")
        verify(absent("installAutoUpdates"))
    }

    function test_a_plan_with_repeated_needs_keeps_one_row_each() {
        openListSet(listPlan({ conflicts: [otherNeed("unknown_one"), otherNeed("unknown_two"),
                                           otherNeed("missing_required_secrets"), otherNeed("missing_required_secrets")] }))
        var review = inSheet("installReview")
        var needs = named(review, "installNeedRows")
        compare(needs.count, 4)
        verify(needs.keyed, "every need has a key of its own")
        var said = wordsShown(inSheet("installPlanApps"))
        compare(said.filter(function(one) { return one === "Something it needs" }).length, 2)
        compare(said.filter(function(one) { return one.indexOf("A key for ") === 0 }).length, 2)
        // The same plan again: the rows stay.
        var first = inSheet("installNeed:Something it needs|0")
        store.planChanged()
        verify(inSheet("installNeed:Something it needs|0") === first, "the row is patched, not rebuilt")
    }

    function test_a_plan_with_two_of_one_app_keeps_one_row_each() {
        openListSet(listPlan({ actions: [ensureApp(ids().prowlarr), ensureApp(ids().prowlarr), ensureApp(ids().debrid)] }))
        var apps = named(inSheet("installReview"), "installAppRows")
        compare(apps.count, 3)
        verify(apps.keyed, "every app has a key of its own")
    }

    // Long words of the server wrap inside the review, or are cut with a way to read them whole.
    readonly property string longWord: "averyveryverylongnamethatanaddonmightchooseforitselfwithoutspaces"
    function test_long_key_and_version_stay_inside_the_review() {
        var longKey = "an_add_on_key_whose_name_is_far_longer_than_any_line_of_the_sheet_can_hold_at_all"
        compare(longKey.length >= 80, true)
        var review = apiClient.subtitleReview()
        review.scope.secret_keys = [longKey]
        searched()
        verify(rig.openInstall(request({ version: "2.3.1-" + longWord })))
        tryCompare(sheet(), "opened", true)
        verify(apiClient.storeTargetsArrive(apiClient.sampleStoreTargets()) !== 0)
        pass()
        apiClient.storeStartAnswers(ids().operationId)
        var given = view("awaiting_approval")
        given.review = review
        given.preparation.review = review
        answerWith(given)
        var within = inSheet("installReview")
        var key = inSheet("installAskWords:" + longKey)
        verify(rightEdgeIn(key, within) <= within.width - 16, "the key's words end at " + rightEdgeIn(key, within))
        verify(key.lineCount > 1, "the key's words wrap")
        verify(!key.truncated)
        var line = inSheet("installDetailsLine")
        verify(rightEdgeIn(line, within) <= within.width - 8, "the closed line ends at " + rightEdgeIn(line, within))
        verify(line.truncated, "the version is cut on the closed line")
        // Opened, Details shows the version whole (its row has its own way to read it).
        mouseClick(inSheet("installDetails"))
        tryVerify(function() { return !absent("installDetailsBody") })
        compare(inSheet("installDetailsRow:version").value, "2.3.1-" + longWord)
    }

    function test_long_app_name_and_need_stay_inside_the_review_data() {
        return [{ tag: "an app" }, { tag: "a need" }]
    }
    function test_long_app_name_and_need_stay_inside_the_review(data) {
        var longId = "elixir.modules." + "an_app_whose_name_runs_on_and_on_past_the_edge_of_the_sheet_and_further_still_for_good"
        if (data.tag === "an app") {
            openListSet(listPlan({ actions: [ensureApp(longId)] }))
        } else {
            var need = otherNeed("missing_required_secrets")
            need.extension_id = longId
            openListSet(listPlan({ conflicts: [need] }))
        }
        var within = inSheet("installReview")
        var words = data.tag === "an app" ? inSheet("installPlanAppWords:" + longId + "|0")
                                          : inSheet("installNeedWords:" + store.words.planNeedKey(store.words.addons.readName(longId)) + "|0")
        verify(words.implicitWidth > within.width, "the words are longer than the review")
        verify(rightEdgeIn(words, within) <= within.width - 16, "the words end at " + rightEdgeIn(words, within))
        verify(words.lineCount > 1)
        verify(!words.truncated)
    }

    // A set from a list at its plan has "Close" as its second button: it closes the sheet and lets
    // the plan go, as the sheet's X does. Nothing is confirmed.
    function test_a_set_from_a_list_at_its_plan_can_be_closed() {
        openListSet(apiClient.samplePlan())
        var close = inSheet("installSecondary")
        verify(shown(close), "a second button")
        compare(close.text, "Close")
        verify(close.enabled)
        verify(absent("installCancel"))
        compare(inSheet("installPrimary").text, "Allow and continue")
        mouseClick(close)
        tryVerify(function() { return !sheet().visible }, 2000)
        compare(store.kind, "")
        compare(count("planConfirm"), 0)
        verify(!rig.line.visible, "no line stays")
    }

    // A lost install marks no step as waiting or busy, and offers only "Close".
    function test_a_lost_install_shows_no_step_waiting_or_busy() {
        openAt("awaiting_approval")
        compare(inSheet("installStep:2").mark, "wait")
        verify(rig.seeInstall())
        apiClient.storeRequestFails(["storeStatus"], "Installation is unavailable or belongs to a different owner.", undefined,
                                    { status: 409, code: "conflict" })
        pass()
        apiClient.storeNoInstallation()
        pass()
        waitForRendering(sheet().contentItem)
        compare(store.state, "lost")
        for (var n = 1; n <= 4; ++n) {
            var step = findChild(sheet().contentItem, "installStep:" + n)
            if (step === null) {
                continue
            }
            verify(step.mark !== "wait" && step.mark !== "busy", "step " + n + " is marked " + step.mark)
            verify(String(step.Accessible.name).indexOf("waits for you") < 0, step.Accessible.name)
            verify(absent("installStepBar:" + n))
        }
        compare(inSheet("installPrimary").text, "Close")
        verify(absent("installCancel"))
        verify(absent("installSecondary"))
        tryVerify(keyboardOnALivePart, 2000, "the keyboard is on " + holderName())
    }

    // An add-on from a list that turns out, once got, to be a set carries on in the same sheet:
    // the sheet stays open, its steps become the set's, the plan is shown with its Details, and the
    // keyboard stays on a live part throughout.
    function test_an_addon_from_a_list_that_is_a_set_carries_on_in_the_sheet() {
        var id = "standin.registry.media-starter"
        verify(rig.openInstall({ kind: "list", extensionId: id, releaseId: "", name: "Media starter", publisher: "",
                                 version: "", downloadUrl: "https://lists.example.test/media-starter.zip", packagePath: "",
                                 previewId: "" }))
        var s = sheet()
        tryCompare(s, "opened", true)
        pass()
        compare(store.kind, "list")
        compare(s.title, "Install Media starter")
        verify(!absent("installStep:1"))
        verify(!absent("installStep:4"))
        verify(absent("installStep:2"), "a list's add-on shows two steps")
        tryVerify(keyboardOnALivePart, 2000, "the keyboard is on " + holderName())
        verify(apiClient.listInstallWorks(id, "Media Starter", true) !== 0)
        pass()
        compare(store.kind, "listSet")
        verify(s.opened, "the sheet stays open")
        compare(s.title, "Install Media Starter")
        verify(absent("installInstalled"), "never told as installed")
        var plan = apiClient.samplePlan()
        plan.blueprint_id = id
        plan.actions = [ensureApp(ids().prowlarr), ensureApp(ids().qbittorrent)]
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        waitForRendering(s.contentItem)
        verify(s.opened)
        for (var n = 1; n <= 4; ++n) {
            verify(!absent("installStep:" + n), "step " + n + " is shown")
            compare(inSheet("installStep:" + n).place, n)
        }
        compare(inSheet("installStep:1").mark, "done")
        compare(inSheet("installStep:2").mark, "wait")
        verify(shown(inSheet("installPlanApps")))
        verify(shown(inSheet("installDetails")), "a set from a list has Details")
        compare(inSheet("installDetailsLine").text, store.words.planCount(store.plan.stepCount, store.plan.stageCount))
        verify(absent("installAutoUpdates"), "no add-on's tick for a set")
        compare(inSheet("installPrimary").text, "Allow and continue")
        compare(inSheet("installSecondary").text, "Close")
        tryVerify(keyboardOnALivePart, 2000, "the keyboard is on " + holderName())
        mouseClick(inSheet("installPrimary"))
        compare(count("planConfirm"), 1)
    }

    // ---- the question goes with the sheet ----

    function test_question_goes_with_the_sheet_at_a_forgetting() {
        openAt("awaiting_approval")
        mouseClick(inSheet("installCancel"))
        var question = sheet().question
        tryCompare(question, "opened", true)
        store.startAnew()
        pass()
        tryVerify(function() { return !sheet().visible }, 2000)
        tryVerify(function() { return !question.visible }, 2000, "the question closed with the sheet")
        compare(count("storeAction"), 0)
    }

    // ---- the line on Add-ons ----

    function test_install_line_shows_and_opens_the_sheet() {
        var line = rig.line
        compare(line.objectName, "installLine")
        verify(!line.visible)
        openAt("preparing")
        verify(line.visible)
        compare(named(line, "installLineWords").text, "Installing Subtitle Finder")
        compare(line.Accessible.name, "Installing Subtitle Finder")
        verify(shown(named(line, "installLineSpinner")))
        mouseClick(inSheet("sheetClose"))
        tryVerify(function() { return !sheet().visible }, 2000)
        verify(line.visible)
        var open = named(line, "installLineOpen")
        compare(open.text, "See steps")
        waitForRendering(line)
        mouseClick(open)
        compare(rig.seeCalls, 1)
        tryCompare(sheet(), "opened", true)
    }

    // A step that failed: the line on Add-ons says the add-on could not be installed, in words a
    // screen reader hears too, with the warning mark and no spinner.
    function test_install_line_on_addons_says_could_not_install() {
        var line = rig.line
        openAt("recovery_required")
        compare(store.state, "failed")
        verify(line.visible)
        compare(named(line, "installLineWords").text, "Could not install Subtitle Finder")
        compare(line.Accessible.name, "Could not install Subtitle Finder")
        compare(store.lineTone, "bad")
        verify(!shown(named(line, "installLineSpinner")))
        mouseClick(inSheet("sheetClose"))
        tryVerify(function() { return !sheet().visible }, 2000)
        verify(line.visible)
        compare(named(line, "installLineWords").text, "Could not install Subtitle Finder")
    }

    // ---- what was given for a review that changed ----

    readonly property string otherReview: "sha256:dad5000000000000000000000000000000000000000000000000000000000002"
    // The tick "Update it by itself" goes off when the review shown changes; the same review
    // again keeps it.
    function test_a_changed_review_unticks_update_it_by_itself() {
        openAt("awaiting_approval")
        var tick = inSheet("installAutoUpdates")
        mouseClick(tick)
        tryCompare(tick, "checked", true)
        verify(rig.seeInstall())
        answerWith(view("awaiting_approval"))
        verify(inSheet("installAutoUpdates").checked, "the same review keeps the tick")
        verify(rig.seeInstall())
        answerWith(view("awaiting_approval", { review_id: otherReview }))
        tryCompare(inSheet("installAutoUpdates"), "checked", false)
        verify(!store.autoUpdates)
    }

    // Typed keys go when the review or the install shown changes; the same view again keeps them.
    function test_a_changed_review_empties_the_typed_keys() {
        openAt("awaiting_setup")
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("kept-key")
        verify(rig.seeInstall())
        answerWith(view("awaiting_setup"))
        compare(inSheet("keySheetField:subtitle_service_key").text, "kept-key", "the same view keeps the key")
        verify(rig.seeInstall())
        answerWith(view("awaiting_setup", { review_id: otherReview }))
        compare(inSheet("keySheetField:subtitle_service_key").text, "")
        verify(!inputOf(inSheet("keySheetField:subtitle_service_key")).canUndo)
        compare(apiClient.timesSent("kept-key"), 0)
    }

    // A Continue owed during a check whose answer changes the review sends nothing: the field is
    // emptied, and the step says it moved on.
    function test_an_owed_continue_sends_nothing_when_the_review_changes() {
        openAt("awaiting_setup")
        var field = inSheet("keySheetField:subtitle_service_key")
        tryVerify(function() { return inputOf(field).activeFocus }, 2000)
        type("owed-key")
        verify(rig.seeInstall())
        mouseClick(inSheet("installPrimary"))
        verify(store.owed)
        answerWith(view("awaiting_setup", { review_id: otherReview }))
        compare(count("storeAction"), 0)
        compare(apiClient.timesSent("owed-key"), 0)
        compare(inSheet("keySheetField:subtitle_service_key").text, "")
        compare(store.problem, "That step has moved on.")
    }

    // ---- copies of one name ----

    function test_copies_of_one_name_say_part_of_their_id() {
        var answer = copyTargets()
        var twin = "0f9e8d7c-6b5a-5493-8271-605f4e3d2c1b"
        var other = "9a8b7c6d-5e4f-5a3b-9c2d-1e0f9a8b7c6d"
        answer.instances = answer.instances.concat([
            { instance_id: twin, name: "Subtitles at home ", enabled: true, expected_revision: 1,
              controls: { kind: "existing", extension_revision: 1, instance_revision: 1 }, pending: false },
            { instance_id: other, name: "Kitchen", enabled: true, expected_revision: 1,
              controls: { kind: "existing", extension_revision: 1, instance_revision: 1 }, pending: false }])
        pressInstall(answer)
        compare(store.state, "choosing")
        compare(inSheet("installChoose:" + copyId).text, "In place of Subtitles at home · a1b2c3d4")
        compare(inSheet("installChoose:" + twin).text, "In place of Subtitles at home · 0f9e8d7c")
        compare(inSheet("installChoose:" + other).text, "In place of Kitchen")
    }

    // One copy alone says its name only.
    function test_one_copy_says_its_name_only() {
        pressInstall(copyTargets())
        compare(inSheet("installChoose:" + copyId).text, "In place of Subtitles at home")
    }

    // ---- a set from a list that is already on the server ----

    function test_a_set_already_got_opens_at_its_plan() {
        var plan = listPlan({ actions: [ensureApp(ids().prowlarr), ensureApp(ids().qbittorrent)] })
        verify(rig.openInstall({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        var s = sheet()
        tryCompare(s, "opened", true)
        pass()
        compare(count("install"), 0)
        compare(count("plan"), 1)
        compare(inSheet("installStep:1").mark, "done")
        compare(inSheet("installStep:2").mark, "busy")
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        waitForRendering(s.contentItem)
        compare(inSheet("installStep:1").mark, "done")
        compare(inSheet("installStep:2").mark, "wait")
        verify(shown(inSheet("installPlanApps")))
        compare(inSheet("installPrimary").text, "Allow and continue")
        compare(inSheet("installSecondary").text, "Close")
        mouseClick(inSheet("installPrimary"))
        compare(count("planConfirm"), 1)
        compare(count("install"), 0)
    }

    // Opened by "Set it up": the set is already got and only set up here, so the title, the line
    // and the end say "set up"; the steps and the buttons are as on every set from a list. The
    // title stays while the sheet fades after the end.
    function test_a_set_already_got_is_titled_set_up_and_ends_set_up() {
        var plan = listPlan({ actions: [ensureApp(ids().prowlarr), ensureApp(ids().qbittorrent)] })
        verify(rig.openInstall({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        var s = sheet()
        tryCompare(s, "opened", true)
        pass()
        compare(s.title, "Set up Arr Stack")
        verify(store.setUpOnly)
        verify(rig.line.visible)
        compare(named(rig.line, "installLineWords").text, "Setting up Arr Stack")
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        waitForRendering(s.contentItem)
        compare(s.title, "Set up Arr Stack")
        compare(inSheet("installStep:1").mark, "done")
        compare(inSheet("installPrimary").text, "Allow and continue")
        compare(inSheet("installSecondary").text, "Close")
        mouseClick(inSheet("installPrimary"))
        compare(count("planConfirm"), 1)
        apiClient.storePlanConfirmed(setRunId, "running")
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(3))
        apiClient.runsArrive([])
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "working")
        compare(s.title, "Set up Arr Stack")
        fire("installSetTimer")
        // A run that ended: the four reads the client makes after it, answered.
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(9))
        apiClient.instancesArrive(apiClient.sampleInstances())
        apiClient.secretsArrive([])
        apiClient.desiredArrive([])
        apiClient.preferencesArrive({})
        pass()
        waitForRendering(s.contentItem)
        compare(store.state, "installed")
        compare(inSheet("installBlockTitle").text, "Arr Stack is set up.")
        compare(inSheet("installBlockLine").text, "It shows with your other add-ons.")
        compare(s.title, "Set up Arr Stack")
        mouseClick(inSheet("installPrimary"))
        compare(store.kind, "")
        verify(!store.setUpOnly)
        verify(s.visible, "it fades")
        compare(s.title, "Set up Arr Stack")
        tryVerify(function() { return !s.visible }, 2000)
        compare(s.title, "Set up Arr Stack")
    }
    // The next install in the same sheet is titled "Install" again.
    function test_the_next_install_after_a_set_up_is_titled_install() {
        var plan = listPlan({ actions: [ensureApp(ids().prowlarr)] })
        verify(rig.openInstall({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        var s = sheet()
        tryCompare(s, "opened", true)
        pass()
        compare(s.title, "Set up Arr Stack")
        apiClient.storePlanArrives(plan)
        apiClient.desiredArrive([])
        pass()
        waitForRendering(s.contentItem)
        compare(inSheet("installSecondary").text, "Close")
        mouseClick(inSheet("installSecondary"))
        tryVerify(function() { return !s.visible }, 2000)
        compare(store.kind, "")
        searched()
        verify(rig.openInstall(request()))
        verify(rig.slot.item === s)
        tryCompare(s, "opened", true)
        compare(s.title, "Install Subtitle Finder")
    }
    // A set from a list installed, closed while its run goes so it sets itself up, then "Set it up"
    // pressed on it: the name stays the same, and the title still turns to "Set up".
    function test_set_it_up_on_a_set_left_to_itself_is_titled_set_up() {
        var plan = listPlan({ actions: [ensureApp(ids().prowlarr)] })
        openListSet(plan)
        var s = sheet()
        compare(s.title, "Install Arr Stack")
        compare(inSheet("installPrimary").text, "Allow and continue")
        mouseClick(inSheet("installPrimary"))
        compare(count("planConfirm"), 1)
        apiClient.storePlanConfirmed(setRunId, "running")
        apiClient.storeRunDetailArrives(apiClient.sampleSetRun(3))
        apiClient.runsArrive([])
        apiClient.desiredArrive([])
        pass()
        compare(store.state, "working")
        s.close()
        tryVerify(function() { return !s.visible }, 2000)
        compare(store.kind, "listSet")
        compare(store.name, "Arr Stack")
        verify(!store.setUpOnly)
        verify(!store.unfinished, "it is left to set itself up")
        verify(rig.openInstall({ kind: "listSet", extensionId: plan.blueprint_id, name: "Arr Stack", alreadyGot: true }))
        verify(rig.slot.item === s)
        compare(store.name, "Arr Stack")
        verify(store.setUpOnly)
        tryCompare(s, "opened", true)
        compare(s.title, "Set up Arr Stack")
    }
}
