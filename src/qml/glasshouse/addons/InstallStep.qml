import QtQuick
import ".."

// One of the named steps of an install, in the install sheet. A row 44 tall: a mark on the left,
// the step's name, and for a done step one grey line of what happened on the right. Only the step
// in progress, waiting or failed is open: what it holds sits under its name, indented to the
// name, and is built only while the step is open. A thin line joins the marks from one step to
// the next.
//
//   stepId     which step it is (1 to 4): its test names follow it
//   place      its place in the list, drawn in the mark of a step to come
//   title      the step's name
//   mark       todo | done | busy (at work) | wait (it waits for the person) | fail
//   doneLine   the grey line of a done step
//   last       no line under its mark
//   body       what the open step holds, a Component; built only while `open`
//   spoken     the step as a screen reader says it ("Set it up, waits for you")
//   detail     what a screen reader says after it (the whole of a failed step's words)
Item {
    id: root
    property int stepId: 1
    property int place: 1
    property string title: ""
    property string mark: "todo"
    property string doneLine: ""
    property bool last: false
    property bool open: false
    property Component body: null
    property string spoken: title
    property string detail: ""
    readonly property int indent: 34
    readonly property alias bodyItem: bodyLoader.item

    objectName: "installStep:" + stepId
    width: 512
    implicitHeight: 44 + (bodyLoader.item !== null ? bodyLoader.height + 14 : 0)
    height: implicitHeight
    Accessible.role: Accessible.ListItem
    Accessible.name: spoken
    Accessible.description: detail

    // The line that joins this mark to the next.
    Rectangle {
        visible: !root.last
        x: 11; y: 22 + 13; width: 1.5; height: root.height - 22 - 13 + 9
        color: root.mark === "done" ? Qt.rgba(0.19, 0.82, 0.35, 0.35) : Tokens.hairlineStrong
    }

    // The mark.
    Item {
        objectName: "installStepMark:" + root.stepId
        x: 0; y: 11; width: 22; height: 22
        Rectangle {   // a step to come
            visible: root.mark === "todo"
            anchors.fill: parent; radius: 11; color: "transparent"
            border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.22)
            Txt {
                anchors.centerIn: parent
                text: String(root.place); elide: Text.ElideNone
                font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text3
            }
        }
        Rectangle {   // done
            visible: root.mark === "done"
            anchors.fill: parent; radius: 11; color: Qt.rgba(0.19, 0.82, 0.35, 0.20)
            border.width: 1; border.color: Qt.rgba(0.19, 0.82, 0.35, 0.45)
            Icon { anchors.centerIn: parent; name: "check"; size: 12; strokeWidth: 2.8; color: Tokens.green }
        }
        Rectangle {   // at work
            visible: root.mark === "busy"
            anchors.fill: parent; radius: 11; color: Qt.rgba(0.04, 0.52, 1.0, 0.16)
            Spinner { anchors.centerIn: parent; size: 14; color: Tokens.accentText; running: root.mark === "busy" }
        }
        Rectangle {   // waits for the person
            visible: root.mark === "wait"
            anchors.fill: parent; radius: 11; color: Qt.rgba(1.0, 0.62, 0.04, 0.16)
            border.width: 1.5; border.color: Qt.rgba(1.0, 0.62, 0.04, 0.70)
            Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Tokens.orange }
        }
        Rectangle {   // did not work
            visible: root.mark === "fail"
            anchors.fill: parent; radius: 11; color: Qt.rgba(1.0, 0.27, 0.23, 0.20)
            border.width: 1; border.color: Qt.rgba(1.0, 0.27, 0.23, 0.55)
            Icon { anchors.centerIn: parent; name: "close"; size: 11; strokeWidth: 2.8; color: Tokens.redText }
        }
    }

    // The name, and what happened.
    Txt {
        objectName: "installStepName:" + root.stepId
        x: root.indent; y: 0; height: 44; verticalAlignment: Text.AlignVCenter
        width: root.width - root.indent - (doneText.visible ? doneText.implicitWidth + 16 : 0)
        text: root.title
        font.pixelSize: Tokens.fsBody
        font.weight: root.mark === "todo" || root.mark === "done" ? Font.Normal : Font.DemiBold
        color: root.mark === "todo" ? Tokens.text3 : root.mark === "done" ? Tokens.text2 : Tokens.text
    }
    Txt {
        id: doneText
        objectName: "installStepDone:" + root.stepId
        visible: root.mark === "done" && root.doneLine !== ""
        anchors.right: parent.right; y: 0; height: 44; verticalAlignment: Text.AlignVCenter
        text: root.doneLine; elide: Text.ElideNone
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
    }

    // The open step.
    Loader {
        id: bodyLoader
        x: root.indent; y: 40
        width: root.width - root.indent
        active: root.open && root.body !== null
        sourceComponent: root.body
    }
}
