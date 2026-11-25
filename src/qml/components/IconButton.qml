import QtQuick 6.5
import QtQuick.Controls 6.5

import Elixir 1.0

// The shared small button, labelled by a short word or sign.
//
// Like ActionButton it lights up under the pointer, is pushed in while held, shows a ring when
// it has keyboard focus, and fades when disabled. An idle one is kept light in the same way. busy and done are looks only: a spinner or a
// tick takes the place of the label. They never change text, enabled, size or what a click does.
Button {
    id: control
    property string label: ""
    property bool busy: false
    property bool done: false

    readonly property bool keepsColour: enabled || busy || done
    readonly property bool answersPointer: enabled && !busy && !done
    // The rare looks, made on first need and then kept.
    property Item rareLooks: null
    readonly property bool wantsRareLooks: (down && answersPointer) || visualFocus || busy || done
    onWantsRareLooksChanged: if (wantsRareLooks && !rareLooks) rareLooks = rareLooksComponent.createObject(control)

    text: label
    background: Rectangle {
        id: body
        radius: Theme.radiusSmall
        color: control.answersPointer && control.down ? Theme.surfacePressed
               : (control.answersPointer && control.hovered ? Theme.surfaceHover : Theme.backgroundCard)
        border.color: Theme.border
        opacity: control.keepsColour ? 1.0 : 0.45
    }
    contentItem: Label {
        id: words
        text: control.label
        color: Theme.textPrimary
        opacity: control.keepsColour ? 1.0 : 0.45
        font.pixelSize: 13
        font.family: Theme.fontBody
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    Component {
        id: rareLooksComponent
        Item {
            id: looks
            anchors.fill: parent
            readonly property real size: Math.max(10, Math.min(14, control.height - 8))
            readonly property bool pushed: control.down && control.answersPointer
            readonly property alias ring: ring
            readonly property alias spinner: spinner
            readonly property alias tick: tick

            function applyPush() {
                push.to = pushed ? 0.93 : 1.0
                push.restart()
            }
            onPushedChanged: applyPush()
            Component.onCompleted: if (pushed) applyPush()
            NumberAnimation {
                id: push
                target: body
                property: "scale"
                duration: 80
                easing.type: Easing.OutCubic
            }
            Binding {
                target: words
                property: "opacity"
                value: control.busy || control.done ? 0.0 : (!control.keepsColour ? 0.45 : (looks.pushed ? 0.8 : 1.0))
            }

            Rectangle {
                id: ring
                anchors.fill: parent
                radius: Theme.radiusSmall
                color: "transparent"
                border.width: 2
                border.color: Theme.focusRing
                visible: control.visualFocus
            }

            Item {
                id: spinner
                anchors.centerIn: parent
                width: looks.size
                height: looks.size
                visible: control.busy
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.rgba(Theme.textPrimary.r, Theme.textPrimary.g, Theme.textPrimary.b, 0.28)
                }
                Item {
                    x: looks.size / 2
                    width: looks.size / 2
                    height: looks.size / 2
                    clip: true
                    Rectangle {
                        x: -looks.size / 2
                        width: looks.size
                        height: looks.size
                        radius: width / 2
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.textPrimary
                    }
                }
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 800
                    loops: Animation.Infinite
                    running: spinner.visible
                }
            }

            Item {
                id: tick
                anchors.centerIn: parent
                width: looks.size
                height: looks.size
                visible: control.done && !control.busy
                Rectangle {
                    x: looks.size * 0.16
                    y: looks.size * 0.54 - 1
                    width: looks.size * 0.36
                    height: 2
                    radius: 1
                    color: Theme.success
                    antialiasing: true
                    transformOrigin: Item.Left
                    rotation: 44
                }
                Rectangle {
                    x: looks.size * 0.40
                    y: looks.size * 0.80 - 1
                    width: looks.size * 0.68
                    height: 2
                    radius: 1
                    color: Theme.success
                    antialiasing: true
                    transformOrigin: Item.Left
                    rotation: -51
                }
            }
        }
    }
}
