import QtQuick

// One line of a list inside a setting: a server, a source, a VPN, a video that is playing.
// A title, one quiet line under it, and on the right a status word, a switch or a button.
//
// A line that can be changed has a request of its own: give it as `ask` and the line says what
// a settings row says, for itself alone: a spinner when the answer is slow, "Saved" for a
// moment, or what went wrong with "Try again". `ownProgress` is for a button that shows busy
// and done itself. `fine` is a small grey line for a detail few people need.
// When the line is too narrow for its words and its controls side by side, the controls go
// under the words.
Item {
    id: root
    property string title: ""
    property string detail: ""
    property string problem: ""            // what is wrong with this one, in red under the detail
    property string fine: ""
    property bool first: false             // no hairline above the first line
    property Item ask: null
    property bool ownProgress: false
    property string savedWords: "Saved"
    default property alias control: slot.data
    readonly property bool asking: !ownProgress && ask !== null && ask.slow === true
    readonly property bool saved: !ownProgress && ask !== null && ask.done === true
    readonly property string failure: ask !== null ? String(ask.error || "") : ""
    readonly property string stillGoing: ask !== null && ask.waiting === true ? String(ask.stillGoing || "") : ""
    // The change was made, but the list the app fetches afterwards did not arrive.
    readonly property string staleWords: ask !== null && ask.stale === true ? "What is shown here may be out of date." : ""
    // Room is kept for the spinner and "Saved" from the start, so the line does not change shape
    // (or flip between side by side and stacked) when one of them appears.
    readonly property real feedbackRoom: ask !== null && !ownProgress ? Math.ceil(roomMetrics.advanceWidth(savedWords)) + 30 : 0
    readonly property real sideWidth: slot.width + feedbackRoom
    readonly property bool narrow: slot.width > 0 && width - sideWidth - 14 < 240
    implicitWidth: 600
    implicitHeight: narrow ? words.implicitHeight + slot.height + 26 : Math.max(48, words.implicitHeight + 18, slot.height + 14)
    height: implicitHeight
    Accessible.role: Accessible.ListItem
    Accessible.name: title
    Accessible.description: [detail, problem, failure].filter(function(one) { return one !== "" }).join(" ")
    FontMetrics { id: roomMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
    Rectangle { visible: !root.first; width: parent.width; height: 1; color: Tokens.hairline }
    Column {
        id: words
        y: root.narrow ? 9 : Math.round((parent.height - implicitHeight) / 2)
        width: root.narrow ? parent.width : parent.width - root.sideWidth - (root.sideWidth > 0 ? 14 : 0)
        spacing: 2
        Txt { objectName: "subRowTitle"; width: parent.width; text: root.title; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium }
        Txt {
            objectName: "subRowDetail"
            visible: root.detail !== ""
            width: parent.width; text: root.detail; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "subRowProblem"
            visible: root.problem !== ""
            width: parent.width; text: root.problem; font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "subRowWaiting"
            visible: root.stillGoing !== ""
            width: parent.width; text: root.stillGoing; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "subRowStale"
            visible: root.staleWords !== ""
            width: parent.width; text: root.staleWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        // what went wrong with this line's own change
        Item {
            objectName: "subRowFailure"
            visible: root.failure !== ""
            width: parent.width; height: visible ? Math.max(failureText.implicitHeight, again.visible ? again.height : 0) + 2 : 0
            Txt {
                id: failureText
                objectName: "subRowFailureText"
                y: 2; width: parent.width - (again.visible ? again.width + 10 : 0)
                text: root.failure; font.pixelSize: Tokens.fsSmall; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            }
            Btn {
                id: again
                objectName: "subRowTryAgain"
                visible: root.ask !== null && root.ask.offersRetry === true
                anchors.right: parent.right
                size: "small"; variant: "quiet"; text: "Try again"
                onClicked: if (root.ask) root.ask.retry()
            }
        }
        Txt {
            objectName: "subRowFine"
            visible: root.fine !== ""
            width: parent.width; text: root.fine; font.pixelSize: Tokens.fsCaption; color: Tokens.text3
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
    }
    // spinner, then "Saved": beside the line's own control
    Row {
        id: feedback
        objectName: "subRowState"
        visible: root.asking || root.saved
        spacing: 5
        height: 16
        x: root.narrow ? slot.width + 12 : parent.width - slot.width - width - 10
        y: root.narrow ? words.y + words.implicitHeight + 8 + Math.round((slot.height - height) / 2) : Math.round((parent.height - height) / 2)
        Spinner { visible: root.asking; size: 13; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter }
        Icon { visible: root.saved && !root.asking; name: "check"; size: 13; strokeWidth: 2.4; color: Tokens.green; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "subRowSaved"
            visible: root.saved && !root.asking
            text: root.savedWords; font.pixelSize: Tokens.fsSmall; color: Tokens.green; elide: Text.ElideNone
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Row {
        id: slot
        spacing: 10
        x: root.narrow ? 0 : parent.width - width
        y: root.narrow ? words.y + words.implicitHeight + 8 : Math.round((parent.height - height) / 2)
    }
}
