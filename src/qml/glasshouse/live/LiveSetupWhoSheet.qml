import QtQuick
import ".."

// "Change who can watch", for one profile. Elixir cannot read what is set for a profile now, so
// the sheet says so and opens with nothing chosen: "Can watch", "Can only browse" or "Can't see
// Live TV". With two or more add-ons a choice of the add-on comes first (the first one chosen);
// with one, the sheet names no add-on in its choices. The two narrowing choices say, before the
// buttons, that what the person is watching of that add-on now stops: that sentence is the
// warning, and no question is asked after "Save".
//
// "Save" waits while nothing is chosen and while the add-on is read again after a refusal; it is
// busy while the change is out, and then neither Escape nor the x closes the sheet. A refusal is
// said in the sheet, which stays open with its choice. The sheet closes on its own when the
// change worked and when the page starts anew; however it closes, the store drops the sheet's
// note.
//
//   store             the set-up's store
//   openFor(person)   opens it for { profileId, name }, nothing chosen
//   person, addon, choice   what it is for, and its two draft values ("" | watch | browse | none)
Sheet {
    id: root
    property var store: null
    property var person: ({ profileId: "", name: "" })
    property string addon: ""
    property string choice: ""
    readonly property var setupWords: store ? store.words : null
    readonly property var choices: store ? store.addonChoices : []
    readonly property int choiceCount: choices && typeof choices.length === "number" ? choices.length : 0
    readonly property string personName: person && person.name !== undefined ? String(person.name) : ""
    // The add-on the change is for, as its row reads it ("Add-on 2" among nameless ones); "" for
    // one add-on with no name, which the sentence then calls Live TV.
    readonly property string addonName: {
        for (var i = 0; i < choiceCount; ++i) {
            if (String(choices[i].value) === addon) {
                var label = String(choices[i].label)
                return setupWords && label === setupWords.addonWord ? "" : label
            }
        }
        return ""
    }
    readonly property var note: store && store.sheetNote ? store.sheetNote : ({})
    readonly property string noteWords: note.words !== undefined && note.words !== null ? String(note.words) : ""
    readonly property string noteTone: note.tone !== undefined && note.tone !== null ? String(note.tone) : "bad"
    readonly property var noteFold: note.foldRows !== undefined && note.foldRows !== null ? note.foldRows : []
    readonly property color noteInk: noteTone === "good" ? Tokens.green : noteTone === "attention" ? Tokens.orange
                                   : noteTone === "calm" ? Tokens.text2 : Tokens.redText

    function openFor(who) {
        person = { profileId: who && who.profileId !== undefined ? String(who.profileId) : "",
                   name: who && who.name !== undefined ? String(who.name) : "" }
        choice = ""
        addon = choiceCount > 0 ? String(choices[0].value) : ""
        // A word left by a change that ended after its sheet closed is not this sheet's.
        if (store && !store.sheetBusy && !store.sheetReading) {
            store.dropSheet()
        }
        open()
    }
    function save() {
        if (store && choice !== "" && !store.sheetReading && !store.sheetBusy) {
            store.changeWho(person.profileId, addon, choice)
        }
    }

    objectName: "liveSetupWhoSheet"
    width: 520
    title: setupWords ? setupWords.whoTitle : ""
    subtitle: personName
    busy: store !== null && store.sheetBusy

    Connections {
        target: root.store
        function onSheetSucceeded(sheet) {
            if (sheet === "who" && root.opened) {
                root.close()
            }
        }
        function onStartedAnew() {
            if (root.opened || root.visible) {
                root.close()
            }
        }
    }
    Connections {
        target: root
        function onClosed() {
            if (root.store) {
                root.store.dropSheet()
            }
        }
    }

    // The add-on, with two or more.
    Column {
        visible: root.choiceCount >= 2
        width: root.innerWidth
        Txt {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: root.setupWords ? root.setupWords.addonLabel : ""
            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
        }
        Select {
            objectName: "liveSetupWhoAddon"
            width: 240
            options: root.choices
            value: root.addon
            label: root.setupWords ? root.setupWords.addonLabel : ""
            menuEdge: "left"
            keyboardBack: true
            onPicked: function(value) { root.addon = String(value) }
        }
        Item { width: 1; height: 16 }
    }
    Txt {
        objectName: "liveSetupWhoIntro"
        width: root.innerWidth
        text: root.setupWords ? root.setupWords.whoIntro(root.personName) : ""
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
    }
    Item { width: 1; height: 16 }
    Group {
        width: root.innerWidth
        Repeater {
            model: root.setupWords ? [
                { value: "watch", title: root.setupWords.whoWatch, line: root.setupWords.whoWatchLine },
                { value: "browse", title: root.setupWords.whoBrowse, line: root.setupWords.whoBrowseLine },
                { value: "none", title: root.setupWords.whoNone, line: root.setupWords.whoNoneLine(root.personName) }
            ] : []
            Item {
                id: choiceRow
                required property int index
                required property var modelData
                objectName: "liveSetupWho_" + modelData.value
                width: parent ? parent.width : 0
                height: Math.max(56, choiceWords.implicitHeight + 20)
                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    enabled: !root.busy
                    onTapped: root.choice = choiceRow.modelData.value
                }
                HoverHandler { enabled: !root.busy; cursorShape: Qt.PointingHandCursor }
                Check {
                    objectName: "liveSetupWhoCheck"
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    radio: true
                    checked: root.choice === choiceRow.modelData.value
                    busy: root.busy
                    text: ""
                    Accessible.name: choiceRow.modelData.title
                    onAsked: root.choice = choiceRow.modelData.value
                }
                Column {
                    id: choiceWords
                    x: 48; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 48 - 18
                    spacing: 2
                    Txt {
                        objectName: "liveSetupWhoChoiceTitle"
                        width: parent.width
                        text: choiceRow.modelData.title
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
                    }
                    Txt {
                        objectName: "liveSetupWhoChoiceLine"
                        width: parent.width
                        text: choiceRow.modelData.line
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    }
                }
                Rectangle {
                    visible: choiceRow.index < 2
                    x: 18; width: parent.width - 36; height: 1
                    anchors.bottom: parent.bottom
                    color: Tokens.hairline
                }
            }
        }
    }

    summary: [
        Item {
            width: root.innerWidth
            height: summaryColumn.height
            Column {
                id: summaryColumn
                width: parent.width
                topPadding: 12
                bottomPadding: (sentence.visible || problem.visible) ? 12 : 0
                spacing: 8
                Txt {
                    id: sentence
                    objectName: "liveSetupWhoSentence"
                    visible: root.choice === "browse" || root.choice === "none"
                    width: parent.width
                    text: root.setupWords ? root.setupWords.whoStops(root.personName, root.addonName) : ""
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.text
                }
                Item {
                    id: problem
                    objectName: "liveSetupWhoProblem"
                    visible: root.noteWords !== ""
                    width: parent.width
                    height: visible ? problemText.implicitHeight + 4 : 0
                    Icon {
                        y: 5
                        name: root.noteTone === "good" ? "check" : root.noteTone === "calm" ? "info" : "warning"
                        size: 13; strokeWidth: 2.0; color: root.noteInk
                    }
                    Txt {
                        id: problemText
                        objectName: "liveSetupWhoProblemText"
                        x: 19; y: 4
                        width: parent.width - 19
                        text: root.noteWords
                        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                        font.pixelSize: Tokens.fsSmall; color: root.noteInk
                    }
                }
                LiveFold {
                    x: 19
                    width: parent.width - 19
                    visible: root.noteWords !== "" && root.noteFold.length > 0
                    toggleName: "liveSetupSheetNoteFold"
                    rows: root.noteFold
                    // Named for what it holds, as every fold under a note: the fold reads its
                    // title as foldWords of what it is handed.
                    words: root.store ? ({ foldWords: root.store.text.noteFoldWords }) : null
                }
            }
        }
    ]
    footer: [
        Btn {
            objectName: "liveSetupWhoCancel"
            width: 100
            variant: "secondary"
            text: root.setupWords ? root.setupWords.cancel : ""
            enabled: !root.busy
            onClicked: root.close()
        },
        Btn {
            objectName: "liveSetupWhoSave"
            width: 100
            variant: "primary"
            text: root.setupWords ? root.setupWords.save : ""
            enabled: root.choice !== "" && !(root.store && root.store.sheetReading)
            busy: root.busy
            onClicked: root.save()
        }
    ]
}
