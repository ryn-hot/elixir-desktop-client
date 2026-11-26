import QtQuick
import ".."

// The files of a title, at the foot of its page: one line per file with its name, what it is
// and where it lies, "Play this file", and "Fix match…" where a review of that file waits.
//
// Open for a film, folded for a series, where the files are many and the episodes say more.
// A press on the heading folds and unfolds it; nothing is remembered between visits.
Item {
    id: root
    property Item title: null              // the TitleStore
    property Item season: null
    property Item page: null
    // How long a start of playback is waited for. A test shortens it.
    property int playLimit: 60000
    signal fixMatchWanted(string fileId)

    readonly property int count: title !== null ? title.fileCount : 0
    readonly property bool shown: count > 0
    property bool chosen: false            // the person has folded or unfolded it
    property bool wanted: false
    readonly property bool open: chosen ? wanted : !(title !== null && title.isSeries)
    function toggle() {
        wanted = !open
        chosen = true
    }

    visible: shown
    implicitWidth: 800
    implicitHeight: shown ? column.implicitHeight : 0

    Column {
        id: column
        width: parent.width
        spacing: 10

        Item {
            id: header
            objectName: "filesHeader"
            width: headerRow.implicitWidth + 8; height: 30
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Files, " + root.count
            Accessible.checkable: true
            Accessible.checked: root.open
            Accessible.onPressAction: root.toggle()
            Keys.onReturnPressed: root.toggle()
            Keys.onEnterPressed: root.toggle()
            Keys.onSpacePressed: root.toggle()
            Rectangle {
                visible: header.activeFocus
                anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
                color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
            }
            Row {
                id: headerRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Txt {
                    objectName: "filesTitle"
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Files"; font.pixelSize: Tokens.fsTitle3; font.weight: Font.Bold
                    elide: Text.ElideNone
                }
                Txt {
                    objectName: "filesCount"
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(root.count); font.pixelSize: Tokens.fsControl; color: Tokens.text3
                    elide: Text.ElideNone
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.open ? "chevron-down" : "chevron-right"
                    size: 12; strokeWidth: 2.4; color: Tokens.text3
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.toggle() }
        }

        Group {
            id: group
            objectName: "filesGroup"
            visible: root.open
            width: parent.width
            color: Qt.rgba(0.09, 0.095, 0.12, 0.80)
            Repeater {
                // Only while the group is open: a series has a file per episode, and building
                // their lines behind a folded header held the window when the page opened.
                model: root.open && root.title !== null ? root.title.files : null
                Item {
                    id: line
                    required property int index
                    required property var model
                    readonly property string fileId: String(model.id)
                    objectName: "fileRow"
                    width: group.width
                    height: Math.max(64, words.implicitHeight + 22)

                    Ask {
                        id: playing
                        failWords: "Could not start playing."
                        limit: root.playLimit
                    }

                    Rectangle {
                        visible: line.index > 0
                        x: 56; width: parent.width - 56 - 16; height: 1; color: Tokens.hairline
                    }
                    IconTile {
                        x: 14; anchors.verticalCenter: parent.verticalCenter
                        size: 30; icon: "film"; tone: Tokens.accent
                    }
                    Column {
                        id: words
                        x: 56; anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, trail.x - 56 - 16)
                        spacing: 2
                        Txt {
                            objectName: "fileName"
                            width: parent.width
                            text: line.model.name; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                        }
                        Txt {
                            objectName: "fileWords"
                            visible: text !== ""
                            width: parent.width
                            text: line.model.words; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                        }
                        // The full path, cut in the middle so both its start and the file's name show.
                        Txt {
                            objectName: "filePath"
                            visible: text !== "" && text !== line.model.name
                            width: parent.width
                            text: line.model.path; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                            elide: Text.ElideMiddle
                        }
                        Item {
                            visible: playing.error !== ""
                            width: parent.width; height: 26
                            Txt {
                                id: problemText
                                objectName: "fileProblem"
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, parent.width - (retry.visible ? retry.width + 10 : 0))
                                text: playing.error; font.pixelSize: Tokens.fsSmall; color: Tokens.redText
                            }
                            Btn {
                                id: retry
                                objectName: "fileTryAgain"
                                visible: playing.offersRetry
                                x: Math.ceil(problemText.width) + 10; anchors.verticalCenter: parent.verticalCenter
                                size: "small"; variant: "quiet"; text: "Try again"
                                onClicked: playing.retry()
                            }
                        }
                    }
                    Row {
                        id: trail
                        anchors.right: parent.right; anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Btn {
                            objectName: "fileFixMatch"
                            visible: line.model.reviewId !== ""
                            size: "small"; variant: "quiet"; text: "Fix match…"
                            Accessible.description: line.model.name
                            onClicked: root.fixMatchWanted(line.fileId)
                        }
                        Btn {
                            objectName: "filePlay"
                            size: "small"; icon: "play"; text: "Play this file"
                            // not for a file the server no longer finds on its disk
                            enabled: line.model.gone !== true
                            busy: playing.busy
                            Accessible.description: line.model.name
                            onClicked: {
                                var id = line.fileId
                                var store = root.title
                                playing.run(function() { store.playFile(id) })
                            }
                        }
                    }
                }
            }
        }
    }
}
