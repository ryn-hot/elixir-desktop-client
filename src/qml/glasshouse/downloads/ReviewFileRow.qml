import QtQuick
import ".."

// One file of the chosen download: the tick ("Use this file"), the name cut in the middle so its
// start and end stay readable, its quality and size, "Elixir could not tell" when the server
// could not read what it is, and at the right the picker "This is…". A file given to more than
// one episode says how many more beside its picker (the picker shows the first), or under its
// facts when the pane is too narrow for that. A file that cannot be chosen has neither tick nor
// picker. Nothing is drawn over anything else at any width.
//
// The tick and the picker show what the store holds and never change themselves: a press asks
// the store, which keeps the person's choice until it is sent. When the store refuses a pairing,
// its words are said under the row.
Item {
    id: root
    objectName: "reviewFileRow"
    property Item store: null               // the ReviewStore
    property string fileId: ""
    property string name: ""
    property string metaWords: ""
    property bool selectable: true
    property bool use: false
    property bool unsure: false
    property string targetId: ""
    property string moreWords: ""           // "+1 more episode" when the file is given to several
    property bool suggested: false
    property string refusedWords: ""
    property bool last: false
    property bool locked: false             // a decision is out: nothing can be changed
    property int revision: 0                // bumped by the pane when any file or episode changed
    readonly property string unsureWords: store !== null ? store.unsureWords : ""
    // What the picker shows: the episode, "Not part of this" for an unticked file, and nothing
    // ("Choose…") for a ticked file that has no episode yet.
    readonly property var pickerValue: !use ? "" : targetId !== "" ? targetId : undefined
    readonly property bool needsChoice: selectable && use && targetId === ""
    // The menu's entries. Another file's episode, or the server's suggestion, says so beside it;
    // the entry shown on the button is the plain one.
    readonly property var options: {
        root.revision
        var picks = store !== null && selectable ? store.targetChoices(fileId) : []
        var shown = pickerValue
        return picks.map(function(one) {
            var plain = one.tag === "" || (shown !== undefined && String(one.id) === String(shown))
            return { value: one.id, label: plain ? one.text : one.text + "  ·  " + one.tag }
        })
    }
    readonly property bool refused: refusedWords !== ""

    // Shown beside the picker when there is room, else under the file's facts.
    readonly property bool suggestedShown: selectable && unsure && suggested && use && targetId !== ""
    readonly property bool moreShown: selectable && moreWords !== ""
    FontMetrics { id: smallMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
    readonly property real extrasW: (suggestedShown ? Math.ceil(smallMetrics.advanceWidth("Suggested")) + 2 : 0)
                                    + (moreShown ? Math.ceil(smallMetrics.advanceWidth(moreWords)) + 2 : 0)
                                    + (suggestedShown && moreShown ? 10 : 0)
    // The picker gives up some width in a narrow pane, so the name keeps room to be read.
    readonly property real pickerW: selectable ? Math.max(160, Math.min(220, width - 50 - 18 - 24 - 140)) : 0
    // The facts on one line: quality and size, and "Elixir could not tell".
    readonly property real factsW: metaText.implicitWidth + (unsure && unsureSlot.item !== null ? 6 + unsureSlot.item.need : 0)
    readonly property real besideRoom: width - 50 - 24 - 18 - pickerW - (extrasW > 0 ? extrasW + 10 : 0)
    readonly property bool extrasBeside: extrasW === 0 || besideRoom >= Math.max(160, factsW)
    // The name and the facts take what the picker (and what sits beside it) leave.
    readonly property real textW: Math.max(0, selectable ? width - 50 - 24 - 18 - pickerW - (extrasBeside && extrasW > 0 ? extrasW + 10 : 0)
                                                         : width - 50 - 18)
    // The row's top part; taller when the facts wrap to more lines.
    readonly property real topH: Math.max(64, textColumn.implicitHeight + 24)

    implicitWidth: 796
    implicitHeight: topH + (refused ? 22 : 0)
    height: implicitHeight
    Accessible.role: Accessible.Grouping
    Accessible.name: name

    Loader {
        active: root.selectable
        visible: active
        x: 18; y: root.topH / 2 - 11
        sourceComponent: Check {
            objectName: "reviewFileUse"
            checked: root.use
            enabled: !root.locked
            Accessible.name: "Use this file"
            onAsked: function(wanted) { if (root.store !== null) root.store.setUse(root.fileId, wanted) }
        }
    }
    Column {
        id: textColumn
        x: 50; y: (root.topH - height) / 2; spacing: 4
        width: root.textW
        Txt {
            objectName: "reviewFileName"
            width: parent.width; text: root.name; elide: Text.ElideMiddle
            font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
            color: root.use || !root.selectable ? Tokens.text : Tokens.text2
        }
        // The facts wrap to a further line rather than run into the picker; with no room beside
        // the picker, "Suggested" and "+1 more episode" come after them.
        Flow {
            width: parent.width
            spacing: 6
            Txt {
                id: metaText
                objectName: "reviewFileMeta"
                width: Math.min(implicitWidth, parent.width)
                text: root.metaWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
            Loader {
                id: unsureSlot
                active: root.unsure
                visible: active
                sourceComponent: Row {
                    // Its whole width on one line, read from the words alone (not from the width
                    // they are given, which depends on it).
                    readonly property real need: (dot.visible ? dot.implicitWidth + 6 : 0) + 12 + 6 + unsureText.implicitWidth
                    spacing: 6
                    Txt { id: dot; visible: root.metaWords !== ""; text: "·"; font.pixelSize: Tokens.fsSmall; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
                    Icon { name: "warning"; size: 12; strokeWidth: 2.2; color: "#FFB340"; anchors.verticalCenter: parent.verticalCenter }
                    Txt {
                        id: unsureText
                        objectName: "reviewFileUnsure"
                        width: Math.min(implicitWidth, Math.max(0, root.textW - 34))
                        text: root.unsureWords
                        font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold; color: "#FFB340"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            Loader {
                active: root.suggestedShown && !root.extrasBeside
                visible: active
                sourceComponent: suggestedWords
            }
            Loader {
                active: root.moreShown && !root.extrasBeside
                visible: active
                sourceComponent: moreEpisodes
            }
        }
    }
    Component {
        id: suggestedWords
        Txt {
            objectName: "reviewFileSuggested"
            text: "Suggested"; font.pixelSize: Tokens.fsSmall; color: Tokens.text3; elide: Text.ElideNone
        }
    }
    Component {
        id: moreEpisodes
        Txt {
            objectName: "reviewFileMore"
            text: root.moreWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2; elide: Text.ElideNone
        }
    }
    Row {
        id: trailing
        x: parent.width - width - 18; y: root.topH / 2 - 16; spacing: 10
        // Only beside a file Elixir could not read, while the episode is still the server's own.
        Loader {
            active: root.suggestedShown && root.extrasBeside
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: suggestedWords
        }
        Loader {
            active: root.moreShown && root.extrasBeside
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: moreEpisodes
        }
        Loader {
            active: root.selectable
            visible: active
            width: active ? root.pickerW : 0; height: 32
            sourceComponent: Item {
                Select {
                    id: picker
                    objectName: "reviewFilePicker"
                    anchors.fill: parent
                    options: root.options
                    value: root.pickerValue
                    placeholder: "Choose…"
                    label: "This is…"
                    enabled: !root.locked
                    onPicked: function(value) { if (root.store !== null) root.store.setTarget(root.fileId, value) }
                }
                // The one file still to settle stands out.
                Rectangle {
                    objectName: "reviewFileChoose"
                    visible: root.needsChoice
                    anchors.fill: parent; radius: Tokens.rControl
                    color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 0.62, 0.04, 0.55)
                }
            }
        }
    }
    Loader {
        active: root.refused
        visible: active
        x: 50; y: root.topH - 6; width: parent.width - 50 - 18
        sourceComponent: Row {
            spacing: 6
            Icon { name: "warning"; size: 12; strokeWidth: 2.2; color: Tokens.orange; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "reviewFileRefused"
                width: parent.width - 18
                text: root.refusedWords; font.pixelSize: Tokens.fsSmall; color: "#FFB340"
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    Rectangle {
        visible: !root.last
        x: 50; width: parent.width - 50 - 18; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
    }
}
