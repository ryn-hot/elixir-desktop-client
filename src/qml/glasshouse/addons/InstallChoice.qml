import QtQuick
import Elixir 1.0
import ".."

// Where to install it, in place of the steps, when there is a choice: a new add-on (with its name,
// checked before anything is sent) or in place of a copy already installed; "More copies" and
// "First copies" when the server lists more than one page of them; and for a developer's file the
// tick that says the person understands the version is not reviewed. Each choice is the store's:
// a press asks, and what is shown follows the store. Return in the name field asks for Install
// (`installAsked`).
Column {
    id: root
    objectName: "installChoice"
    property var store: null                 // the install's store
    readonly property var words: store !== null ? store.words : null
    readonly property bool asNew: store !== null && store.choice.instanceId === ""
    // Nothing more may be asked while a press is out or waits.
    readonly property bool held: store !== null && (store.pressing || store.owed)
    signal installAsked()

    width: 512
    spacing: 0

    // Each copy with its name, and whether another copy listed has the same name: two copies of
    // one name are told apart by the start of their id.
    KeyedListModel { id: copyRows; keyFields: ["instanceId"]; fields: ["instanceId", "name", "tellApart"] }
    function feed() {
        var given = store !== null && store.targets ? store.targets.copies : []
        var named = {}
        for (var n = 0; n < given.length; ++n) {
            var key = String(given[n].name).trim()
            named[key] = (named[key] || 0) + 1
        }
        var rows = []
        for (var i = 0; i < given.length; ++i) {
            rows.push({ instanceId: String(given[i].instanceId), name: String(given[i].name),
                        tellApart: named[String(given[i].name).trim()] > 1 })
        }
        copyRows.setItems(rows)
    }
    Component.onCompleted: feed()
    Connections {
        target: root.store
        function onTargetsChanged() { root.feed() }
    }

    function firstControl() {
        return newChoice
    }

    Txt {
        text: root.words.whereLabel
        font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: Tokens.text2
    }
    Item { width: 1; height: 8 }
    Group {
        width: root.width
        Item {
            width: parent.width; height: 44
            Check {
                id: newChoice
                objectName: "installChoose:new"
                x: 16; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 32
                radio: true
                text: root.words.asNew
                checked: root.asNew
                enabled: !root.held
                onAsked: root.store.choose("")
            }
            Rectangle {
                visible: copyRows.count > 0 || root.asNew
                x: 16; width: parent.width - 32; height: 1
                anchors.bottom: parent.bottom
                color: Tokens.hairline
            }
        }
        Item {
            visible: root.asNew
            width: parent.width; height: visible ? nameField.implicitHeight + 20 : 0
            Field {
                id: nameField
                objectName: "installName"
                x: 16; y: 8
                width: parent.width - 32
                label: root.words.nameLabel
                fieldH: 32
                error: root.store.nameError
                enabled: !root.held
                Component.onCompleted: text = root.store.choice.name
                onEdited: function(text) { root.store.setName(text) }
                onAccepted: root.installAsked()
            }
            Rectangle {
                visible: copyRows.count > 0
                x: 16; width: parent.width - 32; height: 1
                anchors.bottom: parent.bottom
                color: Tokens.hairline
            }
        }
        Repeater {
            model: copyRows
            Item {
                required property var model
                required property int index
                width: root.width; height: 44
                Check {
                    objectName: "installChoose:" + model.instanceId
                    x: 16; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 32
                    radio: true
                    text: root.words.inPlaceOf(root.words.copyWords(model.name, model.instanceId, model.tellApart === true))
                    checked: root.store.choice.instanceId === model.instanceId
                    enabled: !root.held
                    onAsked: root.store.choose(model.instanceId)
                }
                Rectangle {
                    visible: index < copyRows.count - 1
                    x: 16; width: parent.width - 32; height: 1
                    anchors.bottom: parent.bottom
                    color: Tokens.hairline
                }
            }
        }
    }
    Row {
        visible: moreCopies.visible || firstCopies.visible
        height: visible ? 36 : 0
        spacing: 4
        Btn {
            id: firstCopies
            objectName: "installFirstCopies"
            anchors.verticalCenter: parent.verticalCenter
            visible: root.store.targets.onFirstPage !== true
            variant: "quiet"; size: "small"
            text: root.words.firstCopies
            enabled: !root.held
            onClicked: root.store.firstCopies()
        }
        Btn {
            id: moreCopies
            objectName: "installMoreCopies"
            anchors.verticalCenter: parent.verticalCenter
            visible: root.store.targets.nextCursor !== null && root.store.targets.nextCursor !== undefined
            variant: "quiet"; size: "small"
            text: root.words.moreCopies
            enabled: !root.held
            onClicked: root.store.moreCopies()
        }
    }
    // A developer's file: the person says they understand it is not reviewed.
    Item { visible: root.store.kind === "direct"; width: 1; height: 12 }
    Check {
        objectName: "installConsent"
        visible: root.store.kind === "direct"
        x: 2
        width: root.width - 2
        text: root.words.consentWords
        checked: root.store.choice.consent === true
        enabled: !root.held
        onAsked: function(wanted) { root.store.setConsent(wanted) }
    }
    Txt {
        visible: root.store.kind === "direct"
        x: 28; width: root.width - 28
        topPadding: 4
        text: root.words.consentLine
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
}
