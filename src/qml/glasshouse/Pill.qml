import QtQuick

// A download's state in a short word on a tinted pill: "Downloading", "Needs you", "Done".
// kind: asked | searching | queued | downloading | finishing | done | needs | failed | other.
// Each kind has its own tint and mark; "finishing" has a spinner, as the work goes on without a
// number, and "other" (a state the page does not know) is plain grey with no mark. The words are
// given (`text`), so the pill says what the store says. It only shows; it is not a button.
// Give it a width, as the download list does, and every pill in a column is the same size.
Item {
    id: root
    property string kind: "other"
    property string text: ""

    readonly property string mode: ["asked", "searching", "queued", "downloading", "finishing", "done", "needs", "failed"]
                                   .indexOf(kind) >= 0 ? kind : "other"
    readonly property string icon: ({ asked: "plus", searching: "search", queued: "clock", downloading: "download",
                                      done: "check", needs: "warning", failed: "close" })[mode] || ""
    readonly property color tone: ({ searching: Tokens.purple, downloading: Tokens.accent, finishing: Tokens.teal,
                                     done: Tokens.green, needs: Tokens.orange, failed: Tokens.red })[mode] || Tokens.grey
    // A lighter shade of the tint for the words and the mark, so small words stay readable on it.
    readonly property color ink: ({ asked: "#B9B9C0", searching: "#D3A2F7", queued: "#B9B9C0", downloading: Tokens.accentInk,
                                    finishing: Tokens.tealInk, done: "#4FDD72", needs: "#FFB340", failed: "#FF8A80" })[mode] || "#B9B9C0"
    readonly property bool spins: mode === "finishing"

    implicitHeight: 24
    implicitWidth: Math.round(row.implicitWidth + 20)
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    Rectangle {
        objectName: "pillFill"
        anchors.fill: parent; radius: height / 2
        color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.20)
        border.width: 1; border.color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.30)
    }
    Row {
        id: row
        anchors.centerIn: parent; spacing: 5
        Loader {   // built only for the kind that spins
            active: root.spins
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Spinner { objectName: "pillSpinner"; size: 12; color: root.ink }
        }
        Icon {
            objectName: "pillIcon"
            visible: root.icon !== ""
            name: root.icon !== "" ? root.icon : "dot"
            size: 12; color: root.ink; strokeWidth: 2.4
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            objectName: "pillText"
            text: root.text; color: root.ink; elide: Text.ElideNone
            font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
