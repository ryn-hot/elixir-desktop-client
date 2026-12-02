import QtQuick
import QtQuick.Controls
import Elixir 1.0
import ".."

// The install sheet: the steps of the one install at a time, over every page. The frame owns the
// install's store and builds this sheet the first time it is needed:
//
//     InstallSheet { parent: <the frame's layer>; store: <the frame's install store>; frame: <the frame> }
//
// and opens it with open(). Everything shown is the store's: the state, the step and its marks,
// the words of a step at work, what a failed step says, the buttons. A press goes to the store,
// which sends it, or holds it while the app's own check is out; the pressed button shows busy and
// every other button waits. The sheet decides nothing about the install.
//
// The steps are rows of a keyed list, patched in place at each answer and never rebuilt; only the
// open step's inside is built, and Details' rows only when it is opened.
//
// A typed key lives in its field and nowhere else. "Continue" hands the store a function that,
// at the moment the set-up really goes out, reads the fields, empties them at once and gives the
// values straight to the client. Every close empties the fields, and so does the store when it
// forgets (a sign-out, another person).
//
// The keyboard: when the sheet opens it is on the sheet itself, so no button is ringed (Up and
// Down scroll it, Tab reaches the first control); when the key step waits, on its first field.
// When the control that holds it goes, or the step that held it closes or changes what it holds,
// it goes to the open step's first control, else the main button, else the sheet; never to
// nobody, and never to a part that is no longer shown. When the sheet closes it goes back where it was, else
// to the page on top of the frame.
Sheet {
    id: root
    objectName: "installSheet"
    property var store: null                 // the frame's install store
    property var frame: null                 // the frame: its page on top takes the keyboard after a close
    readonly property var words: store !== null ? store.words : null
    readonly property alias question: question
    // The key step's fields while that step is open; null otherwise.
    property var keysPart: null
    // Which control asked for "Check again", while its check is out.
    property string checkFrom: ""
    property bool closing: false
    // The title keeps the last name, and whether it was only set up, while the sheet fades out
    // after the store has let it go.
    property string shownName: ""
    property string shownPublisher: ""
    property bool shownSetUp: false

    width: 560
    title: words !== null && shownName !== ""
           ? (shownSetUp ? words.setUpFor(shownName) : words.installFor(shownName)) : ""
    subtitle: words !== null ? words.byWords(shownPublisher) : ""
    busy: store !== null && store.pressing === true

    readonly property string shownState: store !== null ? store.state : "idle"
    readonly property bool held: store !== null && (store.pressing === true || store.owed === true)
    // The step whose inside is shown: the one at work, waiting or failed.
    readonly property int openStep: {
        if (store === null || store.step < 1 || store.step > 4) {
            return 0
        }
        if (["opening", "readying", "starting", "working", "waiting", "failed", "stopping"].indexOf(shownState) < 0) {
            return 0
        }
        return store.shownSteps.indexOf(store.step) >= 0 ? store.step : 0
    }
    readonly property bool showsSteps: ["idle", "choosing", "refused"].indexOf(shownState) < 0
    readonly property string bodyKind: {
        if (openStep === 0) {
            return ""
        }
        if (shownState === "failed") {
            return "fail"
        }
        if (shownState === "waiting") {
            return openStep === 2 ? "review" : openStep === 3 ? "keys" : openStep === 4 ? "ready" : "fail"
        }
        return "busy"
    }

    // ---- the steps, as a keyed list ----
    KeyedListModel { id: stepRows; keyFields: ["n"]; fields: ["n", "place", "title", "mark", "doneLine", "last"] }
    function feedSteps() {
        if (store === null || words === null) {
            stepRows.setItems([])
            return
        }
        var shown = store.shownSteps
        var rows = []
        for (var i = 0; i < shown.length; ++i) {
            var n = shown[i]
            rows.push({ n: n, place: i + 1, title: words.stepNames[n - 1], mark: String(store.marks[n - 1]),
                        doneLine: String(store.doneLines[n - 1]), last: i === shown.length - 1 })
        }
        stepRows.setItems(rows)
    }
    function bodyFor(kind) {
        switch (kind) {
        case "busy": return busyBody
        case "fail": return failBody
        case "review": return reviewBody
        case "keys": return keysBody
        case "ready": return readyBody
        }
        return null
    }
    function stepItem(n) {
        for (var i = 0; i < steps.count; ++i) {
            var step = steps.itemAt(i)
            if (step !== null && step.stepId === n) {
                return step
            }
        }
        return null
    }
    function failDetail() {
        if (store === null) {
            return ""
        }
        return [store.problem, store.problemLine].filter(function(part) { return part !== "" }).join(" ")
    }

    // ---- the buttons ----
    // The presses of the store each button can be waiting on.
    readonly property var pressesOf: ({
        install: ["start", "install"], allow: ["approve"], "continue": ["setup"], turnOn: ["activate"],
        activate: ["activate"], cancel: ["cancel"], tryAgain: ["tryAgain", "start", "install", "applyPlan"],
        retryAction: ["retryAction"], retryStart: ["retryStart"], retryStage: ["retryStage"], applyPlan: ["applyPlan"],
        confirmPlan: ["confirmPlan"], retrySetup: ["retrySetup"], checkAgain: ["start"]
    })
    function wordsFor(kind) {
        if (words === null) {
            return ""
        }
        switch (kind) {
        case "close":
            return ["opening", "readying", "starting", "choosing"].indexOf(shownState) >= 0 ? words.addons.cancelWords
                                                                                             : words.closeWords
        case "install": return words.installWords
        case "cancel": return words.cancelInstall
        case "allow": case "confirmPlan": return words.allowButton
        case "continue": return words.continueWords
        case "turnOn": case "activate": return words.turnOnWords
        case "tryAgain": case "retryAction": case "retryStart": case "applyPlan": case "retrySetup":
            return words.addons.tryAgainWords
        case "retryStage": return words.tryThisStep
        case "checkAgain": return words.addons.checkAgain
        case "openIt": return words.openIt
        case "openItsPage": return words.openItsPage
        case "done": return words.doneWords
        }
        return ""
    }
    function busyFor(kind, from) {
        if (store === null || kind === "") {
            return false
        }
        if (kind === "checkAgain" && checkFrom === from && store.checkTicket !== 0) {
            return true
        }
        // The install is being stopped: "Cancel install" stays busy until it has.
        if (kind === "cancel" && shownState === "stopping") {
            return true
        }
        var presses = pressesOf[kind] || []
        return held && presses.indexOf(store.pressKind) >= 0
    }
    // Live unless a press is out or waits; Install also needs a good name and, for a developer's
    // file, the tick.
    function liveFor(kind) {
        if (store === null || kind === "" || held) {
            return false
        }
        if (kind === "install") {
            var choice = store.choice
            return (choice.instanceId !== "" || store.nameError === "") && (store.kind !== "direct" || choice.consent === true)
        }
        return true
    }
    function act(kind, from) {
        if (store === null || kind === "" || held) {
            return false
        }
        if (kind === "continue") {
            return pressContinue()
        }
        if (kind === "cancel") {
            askStop()
            return true
        }
        if (kind === "checkAgain") {
            checkFrom = from || "primary"
        }
        return store.act(kind) === true
    }
    // "Continue": the fields are read and emptied only when the set-up really goes out.
    function pressContinue() {
        if (store === null || held) {
            return false
        }
        return store.submitKeys(function() { return root.keysPart !== null ? root.keysPart.takeKeys() : ({}) }) === true
    }
    function askStop() {
        var asked = words.stopQuestion
        question.ask({ title: asked.title, message: asked.message, cancelText: asked.cancelText,
                       confirmText: asked.confirmText, destructive: asked.destructive === true,
                       accepted: function() { if (root.store !== null) root.store.act("cancel") } })
    }
    function emptyKeys() {
        if (keysPart !== null) {
            keysPart.emptyAll()
        }
    }

    // ---- the keyboard ----
    function keyboardHolder() {
        var window = root.contentItem ? root.contentItem.Window.window : null
        return window ? window.activeFocusItem : null
    }
    // Nobody holds the keyboard: nothing, the window, or a scope that holds this sheet.
    function keyboardWithNobody() {
        var window = root.contentItem ? root.contentItem.Window.window : null
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || (window && at === window.contentItem)) {
            return true
        }
        for (var up = root.contentItem; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        return false
    }
    function keyboardInHere() {
        var at = keyboardHolder()
        for (var up = at; up !== null && up !== undefined; up = up.parent) {
            if (up === root.contentItem) {
                return true
            }
        }
        return false
    }
    // The keyboard sits in this sheet on a part that is no longer shown: something hidden, or a
    // step's own frame. When the control that held it inside a step goes (the step closes, or its
    // inside changes), Qt leaves the keyboard on the step's loader, which nobody can use or see.
    // Inside a step only what its open inside holds counts as a place for the keyboard.
    function keyboardOnAGonePart() {
        var at = keyboardHolder()
        if (at === null || at === undefined || at === installBody || !keyboardInHere()) {
            return false
        }
        if (!at.visible) {
            return true
        }
        for (var up = at; up !== null && up !== undefined && up !== root.contentItem; up = up.parent) {
            if (up.bodyItem !== undefined && String(up.objectName).indexOf("installStep:") === 0) {
                var body = up.bodyItem
                for (var inside = at; inside !== null && inside !== undefined && inside !== up; inside = inside.parent) {
                    if (body !== null && inside === body) {
                        return !up.open
                    }
                }
                return true
            }
        }
        return false
    }
    function openStepControl() {
        var step = stepItem(openStep)
        var inside = step !== null ? step.bodyItem : null
        if (inside !== null && inside !== undefined && typeof inside.firstControl === "function") {
            return inside.firstControl()
        }
        return null
    }
    function give(target) {
        if (target === null || target === undefined) {
            return false
        }
        if (typeof target.takeFocus === "function") {
            target.takeFocus()
        } else {
            target.forceActiveFocus()
        }
        return true
    }
    function rescueKeyboard() {
        if (!root.opened || root.closing || question.visible || !(keyboardWithNobody() || keyboardOnAGonePart())) {
            return
        }
        if (give(openStepControl())) {
            return
        }
        if (primaryButton.visible && primaryButton.enabled) {
            primaryButton.forceActiveFocus()
            return
        }
        installBody.forceActiveFocus()
    }
    // The key step began to wait while the keyboard was in this sheet: typing is what it is for.
    function keysArrived() {
        if (!root.opened || root.closing || question.visible) {
            return
        }
        if (keyboardInHere() || keyboardWithNobody()) {
            Qt.callLater(function() {
                if (root.keysPart !== null && root.opened && !question.visible) {
                    root.keysPart.takeKeyboard()
                }
            })
        }
    }
    function firstKeyboard() {
        if (bodyKind === "keys" && keysPart !== null && keysPart.takeKeyboard()) {
            return
        }
        installBody.forceActiveFocus()
    }
    // After a close the keyboard went back where it was; when that is gone, the page on top
    // takes it, as a page does when its own control goes.
    function keyboardAfterClose() {
        if (root.visible || frame === null || frame === undefined) {
            return
        }
        var window = root.parent ? root.parent.Window.window : null
        var at = window ? window.activeFocusItem : null
        if (at !== null && at !== undefined && at !== window.contentItem) {
            return
        }
        var stack = frame.navigationStack
        var page = stack && stack.currentItem ? stack.currentItem : null
        if (page !== null && page.visible) {
            page.forceActiveFocus()
        }
    }
    function scrollBy(dy) {
        for (var up = installBody.parent; up !== null && up !== undefined; up = up.parent) {
            if (up.objectName === "sheetBody") {
                up.contentY = Math.max(0, Math.min(Math.max(0, up.contentHeight - up.height), up.contentY + dy))
                return
            }
        }
    }

    onAboutToShow: {
        closing = false
        if (store !== null) {
            store.sheetOpen = true
        }
    }
    onOpened: firstKeyboard()
    // Every change of the open step, or of what it holds, is looked at once the turn is over: a
    // part that went may have left the keyboard where nobody can see it.
    onOpenStepChanged: Qt.callLater(root.rescueKeyboard)
    onBodyKindChanged: Qt.callLater(root.rescueKeyboard)
    onShownStateChanged: Qt.callLater(root.rescueKeyboard)
    onAboutToHide: {
        closing = true
        emptyKeys()
        // The question goes with the sheet: it is its own window over the frame and would
        // otherwise stay up, asking about an install that is no longer shown.
        if (question.visible) {
            question.reject()
        }
        if (store !== null && store.sheetOpen) {
            if (!store.close()) {
                store.sheetOpen = false
            }
        }
    }
    onClosed: Qt.callLater(root.keyboardAfterClose)
    Component.onCompleted: {
        if (store !== null) {
            shownName = store.name
            shownPublisher = store.publisher
            shownSetUp = store.setUpOnly === true
        }
        feedSteps()
    }

    Connections {
        target: root.store
        function onMarksChanged() { root.feedSteps() }
        function onDoneLinesChanged() { root.feedSteps() }
        function onShownStepsChanged() {
            root.feedSteps()
            Qt.callLater(root.rescueKeyboard)
        }
        function onNameChanged() {
            if (root.store.name !== "") {
                root.shownName = root.store.name
                root.shownPublisher = root.store.publisher
                root.shownSetUp = root.store.setUpOnly === true
            }
        }
        // A start on the other road that keeps the same name. The store forgets the road only
        // after the name, so a fading title is kept.
        function onSetUpOnlyChanged() {
            if (root.store.name !== "") {
                root.shownSetUp = root.store.setUpOnly === true
            }
        }
        function onPublisherChanged() {
            if (root.store.name !== "") {
                root.shownPublisher = root.store.publisher
            }
        }
        // The store forgets: what was typed goes, the question goes, and the sheet closes.
        function onForgetTyped() {
            root.emptyKeys()
            if (question.visible) {
                question.reject()
            }
            if (root.visible && !root.closing) {
                root.close()
            }
        }
        // The install or its review shown changed: keys typed for the one before go.
        function onReviewReplaced() { root.emptyKeys() }
        function onCheckTicketChanged() {
            if (root.store.checkTicket === 0) {
                root.checkFrom = ""
            }
        }
    }
    Connections {
        target: root.opened ? root.contentItem.Window.window : null
        function onActiveFocusItemChanged() { Qt.callLater(root.rescueKeyboard) }
    }

    // ---- what a step holds ----

    // The red words of a step, and their line.
    component ProblemLines: Column {
        property int stepId: 0
        property bool strong: true
        width: parent ? parent.width : 478
        spacing: 4
        Txt {
            objectName: "installStepProblem:" + parent.stepId
            visible: text !== ""
            width: parent.width
            text: root.store !== null ? root.store.problem : ""
            font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Txt {
            objectName: "installStepLine:" + parent.stepId
            visible: text !== ""
            width: parent.width
            text: root.store !== null ? root.store.problemLine : ""
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
    }
    Component {
        id: busyBody
        Column {
            readonly property int stepId: root.openStep
            width: parent ? parent.width : 478
            spacing: 0
            function firstControl() { return null }
            ProblemLines { stepId: parent.stepId; visible: root.store.problem !== "" || root.store.problemLine !== "" }
            Item { visible: root.store.problem !== "" || root.store.problemLine !== ""; width: 1; height: 6 }
            Item { width: 1; height: 6 }
            RunningBar {
                objectName: "installStepBar:" + parent.stepId
                width: parent.width
            }
            Item { width: 1; height: 10 }
            Txt {
                objectName: "installStepWords:" + parent.stepId
                visible: text !== ""
                width: parent.width
                text: root.store.slow ? root.words.stillWorking : root.store.sentence
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            }
            Item { visible: root.store.slow; width: 1; height: 4 }
            Txt {
                objectName: "installStepCanClose:" + parent.stepId
                visible: root.store.slow
                width: parent.width
                text: root.words.canClose
                font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
    }
    Component {
        id: failBody
        Column {
            readonly property int stepId: root.openStep
            width: parent ? parent.width : 478
            function firstControl() { return null }
            ProblemLines { stepId: parent.stepId }
        }
    }
    Component {
        id: readyBody
        Column {
            readonly property int stepId: root.openStep
            width: parent ? parent.width : 478
            spacing: 0
            function firstControl() { return null }
            ProblemLines { stepId: parent.stepId; visible: root.store.problem !== "" }
            Item { visible: root.store.problem !== ""; width: 1; height: 8 }
            Txt {
                objectName: "installReady"
                width: parent.width
                text: root.words.readyWords
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Item { width: 1; height: 4 }
            Txt {
                width: parent.width
                text: root.words.readyLine
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
    }
    Component {
        id: reviewBody
        Column {
            readonly property int stepId: root.openStep
            width: parent ? parent.width : 478
            spacing: 0
            function firstControl() { return review.firstControl() }
            ProblemLines { stepId: parent.stepId; visible: root.store.problem !== "" }
            Item { visible: root.store.problem !== ""; width: 1; height: 8 }
            InstallReview { id: review; width: parent.width; store: root.store }
        }
    }
    Component {
        id: keysBody
        Column {
            readonly property int stepId: root.openStep
            width: parent ? parent.width : 478
            spacing: 0
            function firstControl() { return keys.firstControl() }
            ProblemLines { stepId: parent.stepId; visible: root.store.problem !== "" }
            Item { visible: root.store.problem !== ""; width: 1; height: 8 }
            InstallKeys {
                id: keys
                width: parent.width
                store: root.store
                onContinueAsked: root.act("continue", "field")
                Component.onCompleted: {
                    root.keysPart = keys
                    root.keysArrived()
                }
                Component.onDestruction: {
                    if (root.keysPart === keys) {
                        root.keysPart = null
                    }
                }
            }
        }
    }

    // ---- the content ----
    Column {
        id: installBody
        objectName: "installBody"
        width: root.innerWidth
        spacing: 0
        Keys.onUpPressed: root.scrollBy(-40)
        Keys.onDownPressed: root.scrollBy(40)

        // The one quiet line above the steps.
        Item {
            objectName: "installNotice"
            visible: root.store !== null && root.store.notice !== ""
            width: parent.width
            height: visible ? Math.max(noticeWords.height, noticeCheck.visible ? noticeCheck.height : 0) + 14 : 0
            Accessible.role: Accessible.StaticText
            Accessible.name: noticeWords.text
            Icon {
                y: 2
                name: root.store !== null && root.store.checksStopped ? "warning" : "info"
                size: 14; strokeWidth: 2.0
                color: root.store !== null && root.store.checksStopped ? Tokens.orange : Tokens.text3
            }
            Txt {
                id: noticeWords
                objectName: "installNoticeWords"
                x: 22
                width: parent.width - x - (noticeCheck.visible ? noticeCheck.width + 8 : 0)
                text: root.store !== null ? root.store.notice : ""
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Btn {
                id: noticeCheck
                objectName: "installNoticeCheck"
                visible: root.store !== null && root.store.checksStopped
                anchors.right: parent.right
                y: Math.round((noticeWords.height - height) / 2)
                variant: "quiet"; size: "small"
                text: root.words !== null ? root.words.addons.checkAgain : ""
                busy: root.busyFor("checkAgain", "notice")
                enabled: !root.held
                onClicked: root.act("checkAgain", "notice")
            }
        }

        // Where to install it, in place of the steps.
        Loader {
            width: parent.width
            active: root.shownState === "choosing"
            visible: active
            sourceComponent: InstallChoice {
                width: installBody.width
                store: root.store
                onInstallAsked: root.act("install", "field")
            }
        }

        // The steps.
        Column {
            visible: root.showsSteps
            width: parent.width
            spacing: 0
            Repeater {
                id: steps
                model: stepRows
                InstallStep {
                    required property var model
                    width: installBody.width
                    stepId: model.n
                    place: model.place
                    title: model.title
                    mark: model.mark
                    doneLine: model.doneLine
                    last: model.last
                    open: root.openStep === model.n && root.bodyKind !== ""
                    body: open ? root.bodyFor(root.bodyKind) : null
                    spoken: root.words !== null ? root.words.stepSpoken(model.n, model.mark) : model.title
                    detail: open && root.bodyKind === "fail" ? root.failDetail() : ""
                }
            }
        }

        // An end, a set setting up its apps, a refusal.
        InstallSetBlock {
            width: parent.width
            store: root.store
        }

        Item { width: 1; height: 4 }

        // The question before an install is stopped, over this sheet.
        ConfirmSheet {
            id: question
            parent: root.parent
        }
    }

    // What a press said when no step is open to say it.
    summary: [
        Txt {
            objectName: "installProblem"
            visible: root.store !== null && root.openStep === 0 && root.store.problem !== ""
                     && root.shownState !== "refused"
            width: root.innerWidth
            topPadding: 4; bottomPadding: 12
            text: root.store !== null ? [root.store.problem, root.store.problemLine].filter(function(part) { return part !== "" }).join(" ") : ""
            font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    ]
    footer: [
        Btn {
            objectName: "installCancel"
            readonly property string kind: root.store !== null && root.store.offers.secondary === "cancel" ? "cancel" : ""
            visible: kind !== ""
            text: root.wordsFor("cancel")
            variant: "secondary"
            busy: root.busyFor(kind, "cancel")
            enabled: busy || root.liveFor(kind)
            onClicked: root.act(kind, "cancel")
        },
        Btn {
            objectName: "installSecondary"
            readonly property string kind: root.store !== null && root.store.offers.secondary !== "cancel" ? root.store.offers.secondary : ""
            visible: kind !== ""
            text: root.wordsFor(kind)
            variant: "secondary"
            busy: root.busyFor(kind, "secondary")
            enabled: busy || root.liveFor(kind)
            onClicked: root.act(kind, "secondary")
        },
        Btn {
            id: primaryButton
            objectName: "installPrimary"
            readonly property string kind: root.store !== null ? root.store.offers.primary : ""
            visible: kind !== ""
            text: root.wordsFor(kind)
            variant: "primary"
            width: Math.max(implicitWidth, kind === "done" ? 96 : 0)
            busy: root.busyFor(kind, "primary")
            enabled: busy || root.liveFor(kind)
            onClicked: root.act(kind, "primary")
        }
    ]
}
