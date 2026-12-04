import QtQuick
import ".."

// One group of Live TV set-up: its title with a status word at the right, a grey line under the
// title, the orange line, a card holding the group's rows, a closed fold of the numbers kept for
// fixing problems, and a grey note under the card. The group draws what it is handed; the page
// hands it the store's values and works nothing out.
//
//   key          the group's key (sources, who, watching, protect): its name is "liveSetupGroup_" + key
//   title        the group's heading
//   status       { text, tone }: a status word at the title's right ("" text: none)
//   help         a grey line under the title ("" = none)
//   warning      the orange line, over the card ("" = none)
//   state        the store's state of the group: hidden (not drawn at all), loading, shown,
//                listsOff, empty, failed, notAllowed
//   failure      { words, line, foldRows } of a failed or refused group, as the store keeps it
//   emptyWords   the one line of an empty group; emptyButton a button at its right ("" = none),
//                which sends emptyPressed()
//   foldRows     [{ label, value }]: the group's fold under the card, closed ([] = none)
//   note, noteIcon  a grey line under the card ("" = none), drawn only while the group is
//                shown, listsOff or empty
//   words        the set-up's words (LiveSetupText): the spoken name of the busy mark, "Try
//                again" and the fold's title come from it
//   rows         ONE item, built only while the card shows rows: the group's rows, a Column of
//                Repeaters over the store's lists. It is built for shown, listsOff and empty, and
//                stays built under a failed or refused group's line (the rows the group already
//                showed). Given its width; its height is its own.
//   lead         ONE item, built first in the card in every state but loading (a choice above
//                the rows, kept even when the list is empty); optional
//   below        ONE item, built under the card in every state but loading (rows of their own
//                under the group's card); optional
//
// A press of "Try again" sends retried().
Column {
    id: root
    property string key: ""
    property string title: ""
    property var status: ({ text: "", tone: "" })
    property string help: ""
    property string warning: ""
    property string state: "shown"
    property var failure: ({})
    property string emptyWords: ""
    property string emptyButton: ""
    property string emptyButtonName: "liveSetupOpenStore"
    property var foldRows: []
    property string note: ""
    property string noteIcon: "info"
    property var words: null
    default property Component rows: null
    property Component lead: null
    property Component below: null
    signal retried()
    signal emptyPressed()

    objectName: "liveSetupGroup_" + key
    visible: state !== "hidden"
    width: 744
    spacing: 0

    function lengthOf(list) {
        return list !== null && list !== undefined && typeof list.length === "number" ? list.length : 0
    }
    readonly property string statusText: status && status.text !== undefined && status.text !== null ? String(status.text) : ""

    Item {
        width: parent.width; height: 32
        SectionHeader {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (groupStatus.visible ? groupStatus.width + 12 : 0)
            small: true
            title: root.title
        }
        StatusWord {
            id: groupStatus
            objectName: "liveSetupGroupStatus"
            visible: root.statusText !== ""
            anchors.right: parent.right; anchors.rightMargin: 2; anchors.verticalCenter: parent.verticalCenter
            text: root.statusText
            tone: root.status && root.status.tone ? String(root.status.tone) : "quiet"
        }
    }
    Txt {
        objectName: "liveSetupGroupHelp"
        visible: root.help !== ""
        width: parent.width
        text: root.help
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3; bottomPadding: 6
    }
    // The orange line is a part of its own, used here and in a sheet; it is made only when there
    // is something to say.
    Loader {
        id: warningLine
        objectName: "liveSetupGroupWarning"
        active: root.warning !== ""
        visible: active
        width: parent.width
        source: active ? Qt.resolvedUrl("LiveSetupWarning.qml") : ""
        onLoaded: item.objectName = "liveSetupVpnWarning"
        Binding { target: warningLine.item; property: "text"; value: root.warning; when: warningLine.status === Loader.Ready }
    }
    Item { visible: warningLine.active; width: 1; height: 8 }
    Item { width: 1; height: 4 }
    Group {
        id: card
        width: parent.width
        CardBody {
            width: card.width
            title: root.title
            cardState: root.state
            failure: root.failure
            emptyWords: root.emptyWords
            emptyButton: root.emptyButton
            emptyButtonName: root.emptyButtonName
            words: root.words
            rows: root.rows
            lead: root.lead
            onRetried: root.retried()
            onEmptyPressed: root.emptyPressed()
        }
    }
    Loader {
        id: belowCard
        active: root.below !== null && root.state !== "hidden" && root.state !== "loading"
        visible: active
        width: parent.width
        sourceComponent: root.below
    }
    Item {
        visible: groupFold.visible
        width: 1; height: 6
    }
    LiveFold {
        id: groupFold
        x: 2
        width: parent.width - 2
        visible: (root.state === "shown" || root.state === "listsOff") && root.lengthOf(root.foldRows) > 0
        toggleName: "liveSetupGroupFold"
        rows: root.foldRows
        words: root.words ? root.words.text : null
    }
    // The grey note, only while the group shows its rows (never under a failed or refused
    // group, nor under its busy mark).
    readonly property bool noteShown: root.note !== "" && (root.state === "shown" || root.state === "listsOff" || root.state === "empty")
    Item { visible: root.noteShown; width: 1; height: 10 }
    Row {
        visible: root.noteShown
        x: 2; spacing: 7
        Icon {
            objectName: "liveSetupGroupNoteIcon"
            y: 1
            name: root.noteIcon; size: 14; color: Tokens.text3
        }
        Txt {
            objectName: "liveSetupGroupNote"
            width: root.width - 2 - 14 - 7
            text: root.note
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        }
    }

    // What a group's card holds, by the group's state: the busy mark while its first reads are
    // out, the rows, the line of an empty group, or the line of a failed or refused group with
    // "Try again" and the server's own code in a closed fold. Shared with the folded groups.
    component CardBody: Column {
        id: body
        property string title: ""
        property string cardState: "shown"
        property var failure: ({})
        property string emptyWords: ""
        property string emptyButton: ""
        property string emptyButtonName: "liveSetupOpenStore"
        property var words: null
        property Component rows: null
        property Component lead: null
        signal retried()
        signal emptyPressed()

        readonly property bool loading: cardState === "loading"
        readonly property bool failed: cardState === "failed" || cardState === "notAllowed"
        readonly property bool showsRows: cardState === "shown" || cardState === "listsOff" || cardState === "empty" || failed
        readonly property var failureFold: failure && failure.foldRows ? failure.foldRows : []
        function said(value) {
            return value === undefined || value === null ? "" : String(value)
        }
        function lengthOf(list) {
            return list !== null && list !== undefined && typeof list.length === "number" ? list.length : 0
        }

        width: 744
        spacing: 0

        Item {
            objectName: "liveSetupGroupLoading"
            visible: body.loading
            width: parent.width; height: 58
            Accessible.role: Accessible.StaticText
            Accessible.name: body.words ? body.words.loadingGroupName(body.title) : ""
            Spinner {
                x: 18; anchors.verticalCenter: parent.verticalCenter
                size: 16; color: Tokens.text2
                running: parent.visible
            }
        }
        Loader {
            id: leadPart
            active: body.lead !== null && !body.loading
            visible: active
            width: parent.width
            sourceComponent: body.lead
        }
        Item {
            id: emptyLine
            objectName: "liveSetupGroupEmpty"
            visible: body.cardState === "empty"
            width: parent.width
            height: Math.max(58, emptyText.implicitHeight + 26, emptyBtn.visible ? emptyBtn.height + 26 : 0)
            Rectangle {
                visible: leadPart.height > 0
                x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline
            }
            Txt {
                id: emptyText
                objectName: "liveSetupGroupEmptyText"
                x: 18; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 36 - (emptyBtn.visible ? emptyBtn.width + 12 : 0)
                text: body.emptyWords
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsBody; color: Tokens.text2
            }
            Btn {
                id: emptyBtn
                objectName: body.emptyButtonName
                visible: body.emptyButton !== ""
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                variant: "quiet"
                text: body.emptyButton
                onClicked: body.emptyPressed()
            }
        }
        Loader {
            id: rowsPart
            active: body.rows !== null && body.showsRows
            visible: active
            width: parent.width
            sourceComponent: body.rows
        }
        Item {
            objectName: "liveSetupGroupFailed"
            visible: body.failed
            width: parent.width
            height: failedTop.height + (failedFold.visible ? failedFold.height - 6 : 0)
            Rectangle {
                visible: rowsPart.height > 0 || leadPart.height > 0
                x: 18; width: parent.width - 36; height: 1; color: Tokens.hairline
            }
            Item {
                id: failedTop
                width: parent.width
                height: Math.max(58, failedWords.implicitHeight + 26, retry.height + 26)
                Icon {
                    x: 18; y: failedWords.y + 2
                    name: "warning"; size: 14; color: Tokens.text2
                }
                Column {
                    id: failedWords
                    x: 42; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 42 - 12 - retry.width - 16
                    spacing: 3
                    Txt {
                        objectName: "liveSetupGroupFailedText"
                        width: parent.width
                        text: body.said(body.failure ? body.failure.words : "")
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsBody; color: Tokens.text
                    }
                    Txt {
                        objectName: "liveSetupGroupFailedLine"
                        visible: text !== ""
                        width: parent.width
                        text: body.said(body.failure ? body.failure.line : "")
                        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    }
                }
                Btn {
                    id: retry
                    objectName: "liveSetupGroupRetry"
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    size: "small"; variant: "secondary"
                    text: body.words ? body.words.text.tryAgainWords : ""
                    onClicked: body.retried()
                }
            }
            LiveFold {
                id: failedFold
                x: 42; y: failedTop.height - 12
                width: parent.width - 42 - 18
                visible: body.failed && body.lengthOf(body.failureFold) > 0
                toggleName: "liveSetupGroupFailedFold"
                rows: body.failureFold
                words: body.words ? body.words.text : null
            }
        }
    }
}
