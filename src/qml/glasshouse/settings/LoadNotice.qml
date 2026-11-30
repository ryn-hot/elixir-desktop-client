import QtQuick
import ".."
import "../Plain.js" as Plain

// What a group shows in place of settings it could not show yet: a quiet "Loading" while the
// first answer is on its way (after a moment, so a quick answer shows nothing), or what went
// wrong with "Try again". Once a group has its settings it keeps showing them while it asks
// again, so this is only ever seen before the first answer.
Item {
    id: root
    property bool loading: false
    property bool failed: false
    property string loadingWords: "Loading…"
    property string failedWords: "Could not load these settings."
    property string detail: ""             // the message the client reported for the failure
    readonly property string why: Plain.reason(detail)
    // A refusal (the person is not the one who runs the server, or the server needs setting up)
    // is said by itself, in place of the "Could not" words: those would say less.
    readonly property bool refused: Plain.refusal(detail) !== ""
    property bool late: false              // loading for long enough to say so
    signal again()
    readonly property bool shown: failed || (loading && late)
    objectName: "loadNotice"
    width: parent ? parent.width : 0
    visible: shown
    height: shown ? 64 : 0
    onLoadingChanged: {
        late = false
        if (loading) {
            lateTimer.restart()
        } else {
            lateTimer.stop()
        }
    }
    Component.onCompleted: if (loading) lateTimer.restart()
    Timer { id: lateTimer; interval: 250; onTriggered: root.late = root.loading }

    // The spinner and the failure's line with its button are built only while they are shown:
    // a page holds several notices that a good day never shows. The loading words stay built,
    // since they are cheap and callers look for them before the delay has passed.
    Row {
        visible: root.loading && !root.failed && root.late
        x: 2; y: 8; spacing: 9
        Loader {
            active: parent.visible
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Spinner { objectName: "loadNoticeSpinner"; size: 15; color: Tokens.text2 }
        }
        Txt { objectName: "loadNoticeLoading"; text: root.loadingWords; font.pixelSize: Tokens.fsControl; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter }
    }
    Loader {
        active: root.failed
        visible: active
        width: parent.width; height: 48
        sourceComponent: Item {
            Icon { x: 2; y: 9; name: "warning"; size: 15; color: Tokens.redText; strokeWidth: 2.0 }
            Txt {
                objectName: "loadNoticeFailed"
                x: 26; y: 7; width: parent.width - 26 - retry.width - 14
                text: root.refused ? root.why : root.why !== "" ? root.failedWords + " " + root.why : root.failedWords
                font.pixelSize: Tokens.fsControl; color: Tokens.text
                wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2
            }
            Btn {
                id: retry
                objectName: "loadNoticeAgain"
                anchors.right: parent.right; y: 2
                text: "Try again"; busy: root.loading
                onClicked: root.again()
            }
        }
    }
}
