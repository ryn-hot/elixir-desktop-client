import QtQuick
import ".."

// The block under the steps of the install sheet, by the install's state:
//   setRun     a set from the add-on store, turned on, setting up its apps: a turning mark, "<name>
//              is setting up its apps.", the stage it is at ("3 of 8: starting its apps") and a
//              moving bar; under it, that this can take a few minutes. If its set-up stopped, a red
//              mark and where it stopped.
//   installed  green: "<name> is installed." and its line.
//   stopped, ended, lost, notReady, unavailable   grey: what happened and its line.
//   refused    the words of the Add-ons page's panel, with its tile (a grey lock, or an orange
//              warning with the command to run on the server's computer).
// Its words are the store's (blockTitle, blockLine); nothing is drawn in any other state.
Column {
    id: root
    property var store: null                 // the install's store
    readonly property var words: store !== null ? store.words : null
    readonly property string shownState: store !== null ? store.state : "idle"
    readonly property bool running: shownState === "setRun"
    readonly property bool good: shownState === "installed"
    readonly property bool refused: shownState === "refused"
    readonly property bool plain: ["stopped", "ended", "lost", "notReady", "unavailable"].indexOf(shownState) >= 0
    readonly property var panel: refused && words !== null ? words.refusedWords(store.refusedKind) : ({ text: "", line: "", code: "" })
    readonly property bool warm: refused && store.refusedKind !== "owner"
    readonly property string monospace: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"

    visible: running || good || refused || plain
    width: 512
    spacing: 0
    Accessible.role: Accessible.StaticText
    Accessible.name: store !== null ? store.blockTitle : ""
    Accessible.description: store !== null ? store.blockLine : ""

    Item { width: 1; height: 10 }

    // ---- a set setting up its apps ----
    Rectangle {
        objectName: "installSetBlock"
        visible: root.running
        width: root.width; height: visible ? setColumn.implicitHeight + 28 : 0
        radius: Tokens.rGroup
        color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder
        Spinner {
            visible: !root.store.setFailed
            x: 18; y: 17; size: 16; color: Tokens.accentText
            running: visible && root.running
        }
        Icon {
            visible: root.store.setFailed
            x: 18; y: 17; name: "warning"; size: 16; strokeWidth: 2.0; color: Tokens.redText
        }
        Column {
            id: setColumn
            x: 48; y: 14; width: parent.width - 64; spacing: 2
            Txt {
                objectName: root.running ? "installBlockTitle" : ""
                width: parent.width
                text: root.store.blockTitle
                font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: "installSetCount"
                width: parent.width
                text: root.store.blockLine
                font.pixelSize: Tokens.fsSmall; color: root.store.setFailed ? Tokens.redText : Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Item { visible: !root.store.setFailed; width: 1; height: 8 }
            RunningBar {
                visible: !root.store.setFailed
                width: parent.width
            }
        }
    }
    Item { visible: root.running && !root.store.setFailed; width: 1; height: 10 }
    Txt {
        visible: root.running && !root.store.setFailed
        width: root.width
        text: root.words !== null ? root.words.setNote : ""
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }

    // ---- installed ----
    Rectangle {
        objectName: "installInstalled"
        visible: root.good
        width: root.width; height: visible ? Math.max(58, goodColumn.implicitHeight + 24) : 0
        radius: Tokens.rGroup
        color: Qt.rgba(0.19, 0.82, 0.35, 0.10); border.width: 1; border.color: Qt.rgba(0.19, 0.82, 0.35, 0.28)
        Icon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: "check-circle"; size: 20; strokeWidth: 2.0; color: Tokens.green }
        Column {
            id: goodColumn
            x: 48; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 64; spacing: 2
            Txt {
                objectName: root.good ? "installBlockTitle" : ""
                width: parent.width
                text: root.store.blockTitle
                font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: root.good ? "installBlockLine" : ""
                width: parent.width
                text: root.store.blockLine
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
    }

    // ---- stopped, not installed, refused ----
    Rectangle {
        objectName: "installEnded"
        visible: root.plain || root.refused
        width: root.width; height: visible ? Math.max(58, endColumn.implicitHeight + 24) : 0
        radius: Tokens.rGroup
        color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.07) : Tokens.group
        border.width: 1; border.color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.28) : Tokens.groupBorder
        Icon {
            visible: root.plain
            x: 16; anchors.verticalCenter: parent.verticalCenter
            name: "info"; size: 20; strokeWidth: 2.0; color: Tokens.text3
        }
        IconTile {
            visible: root.refused
            x: 12; anchors.verticalCenter: parent.verticalCenter
            size: 28
            icon: root.warm ? "warning" : "lock"
            tone: root.warm ? Tokens.orange : Tokens.grey
        }
        Column {
            id: endColumn
            x: 48; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 64; spacing: 2
            Txt {
                objectName: root.plain || root.refused ? "installBlockTitle" : ""
                width: parent.width
                text: root.store.blockTitle
                font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                color: root.warm ? Tokens.orange : Tokens.text
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Txt {
                objectName: root.plain || root.refused ? "installBlockLine" : ""
                visible: text !== ""
                width: parent.width
                text: root.store.blockLine
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            }
            Txt {
                objectName: "installBlockCode"
                visible: root.refused && root.panel.code !== ""
                width: parent.width
                topPadding: 4
                text: root.panel.code
                font.pixelSize: Tokens.fsSmall; font.family: root.monospace; color: Tokens.text3
            }
        }
    }
}
