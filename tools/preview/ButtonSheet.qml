import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5
import Elixir 1.0
import "qrc:/qml/components"

// A sheet of the two shared buttons in every look, for review pictures. Development only: it is
// not part of the app's resources. A preview tour shows it with
//   stackView.push("file:///.../tools/preview/ButtonSheet.qml")
// "Under the pointer" and "keyboard focus" cannot be forced from outside a button, so the
// sheet leaves them out; the recorded clips show the pointer.
Item {
    id: sheet
    objectName: "buttonSheet"

    readonly property var looks: [
        { title: "At rest", down: false, busy: false, done: false, enabled: true },
        { title: "Pushed in", down: true, busy: false, done: false, enabled: true },
        { title: "Working", down: false, busy: true, done: false, enabled: true },
        { title: "Worked", down: false, busy: false, done: true, enabled: true },
        { title: "Not available", down: false, busy: false, done: false, enabled: false }
    ]
    readonly property var kinds: [
        { title: "Main action", variant: "primary", compact: false, icon: "", text: "Sign in" },
        { title: "Main action with a sign", variant: "primary", compact: false, icon: "qrc:/icons/play.svg", text: "Play" },
        { title: "Ordinary", variant: "secondary", compact: false, icon: "", text: "Create account" },
        { title: "Quiet", variant: "ghost", compact: false, icon: "", text: "Forgot password?" },
        { title: "Removes something", variant: "danger", compact: false, icon: "", text: "Delete" },
        { title: "Small", variant: "secondary", compact: true, icon: "qrc:/icons/activity.svg", text: "Refresh" }
    ]

    Rectangle {
        anchors.fill: parent
        color: Theme.appBg
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 36
        spacing: 18

        Label {
            text: "The shared buttons"
            color: Theme.textPrimary
            font.family: Theme.fontDisplay
            font.pixelSize: 26
            font.weight: Font.DemiBold
        }

        GridLayout {
            columns: sheet.looks.length + 1
            columnSpacing: 22
            rowSpacing: 16

            Item { Layout.preferredWidth: 190; Layout.preferredHeight: 1 }
            Repeater {
                model: sheet.looks
                Label {
                    required property var modelData
                    text: modelData.title
                    color: Theme.textSecondary
                    font.family: Theme.fontBody
                    font.pixelSize: 12
                    Layout.preferredWidth: 160
                }
            }

            Repeater {
                model: sheet.kinds.length * (sheet.looks.length + 1)
                Item {
                    id: cell
                    required property int index
                    readonly property var kind: sheet.kinds[Math.floor(index / (sheet.looks.length + 1))]
                    readonly property int column: index % (sheet.looks.length + 1)
                    readonly property var look: column === 0 ? null : sheet.looks[column - 1]
                    Layout.preferredWidth: column === 0 ? 190 : 160
                    Layout.preferredHeight: 44

                    Label {
                        visible: cell.column === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: cell.kind.title
                        color: Theme.textSecondary
                        font.family: Theme.fontBody
                        font.pixelSize: 13
                    }
                    Loader {
                        active: cell.column !== 0
                        anchors.verticalCenter: parent.verticalCenter
                        sourceComponent: ActionButton {
                            text: cell.kind.text
                            variant: cell.kind.variant
                            compact: cell.kind.compact
                            iconSource: cell.kind.icon
                            down: cell.look.down
                            busy: cell.look.busy
                            done: cell.look.done
                            enabled: cell.look.enabled
                        }
                    }
                }
            }

            Label {
                text: "Small word button"
                color: Theme.textSecondary
                font.family: Theme.fontBody
                font.pixelSize: 13
                Layout.preferredWidth: 190
            }
            Repeater {
                model: sheet.looks
                Item {
                    id: iconCell
                    required property var modelData
                    Layout.preferredWidth: 160
                    Layout.preferredHeight: 44
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        label: "Back"
                        down: iconCell.modelData.down
                        busy: iconCell.modelData.busy
                        done: iconCell.modelData.done
                        enabled: iconCell.modelData.enabled
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
