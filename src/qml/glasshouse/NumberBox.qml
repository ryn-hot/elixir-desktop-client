import QtQuick

// A number with a minus and a plus, for the few settings that are an amount.
// It shows what is true (`value`) until the person changes it. While they do, it shows their
// number, and once they stop (a short pause after stepping, Return, or leaving the box) it asks
// for it once (`committed`). It goes back to showing `value` when the answer is in: bind
// `busy` to the request, and the box follows it.
//
//   words   a function that says a value in words when the box is not being edited, for
//           example function(v) { return v === 0 ? "0: never" : "" }. An empty answer shows
//           the number and its unit.
Item {
    id: root
    property int value: 0
    property int from: 0
    property int to: 100
    property int step: 1
    property string unit: ""              // "seconds"; shown after the number
    property int unitWidth: 0             // room kept for the unit, so that boxes in a card line up
    property var words: null
    property bool busy: false
    property string label: ""             // what the number is, for a screen reader
    property int pause: 700               // how long after the last step before asking
    readonly property bool live: enabled && !busy
    readonly property bool editing: draft !== undefined
    property var draft: undefined         // the person's number, while it differs from what is true
    readonly property int shownValue: draft !== undefined ? draft : value
    readonly property string said: {
        var text = typeof words === "function" && !input.activeFocus && draft === undefined ? String(words(value) || "") : ""
        return text
    }
    signal committed(int value)

    function clamp(number) { return Math.max(from, Math.min(to, number)) }
    function stepBy(amount) {
        if (!live) {
            return
        }
        var next = clamp(shownValue + amount)
        draft = next
        input.text = String(next)
        settle.restart()
    }
    // Asks for the person's number, if it is one and it is not what is true already.
    function commit() {
        settle.stop()
        if (draft === undefined) {
            return
        }
        var wanted = clamp(draft)
        if (wanted === value) {
            draft = undefined
            input.text = String(value)
            return
        }
        draft = wanted
        input.text = String(wanted)
        committed(wanted)
        Qt.callLater(function() { if (!root.busy) root.forget() })   // nobody took it up: show what is true
    }
    function forget() {
        settle.stop()
        draft = undefined
        input.text = String(value)          // what is true, also while the box has the keyboard
        if (input.activeFocus) {
            input.selectAll()
        }
    }
    onBusyChanged: if (!busy) forget()
    onValueChanged: if (draft === undefined && !input.activeFocus) input.text = String(value)

    implicitHeight: 32
    implicitWidth: minus.width + well.width + plus.width + 8
                   + (unitWidth > 0 ? unitWidth + 8 : unitText.visible ? Math.ceil(unitText.implicitWidth) + 8 : 0)
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.SpinBox
    Accessible.name: label

    Timer { id: settle; interval: root.pause; onTriggered: root.commit() }

    IconBtn {
        id: minus
        objectName: "numberMinus"
        anchors.verticalCenter: parent.verticalCenter
        icon: "minus"; size: 28; iconSize: 12; iconStroke: 2.4; variant: "filled"
        enabled: root.live && root.shownValue > root.from
        label: "Less"
        onClicked: root.stepBy(-root.step)
    }
    Rectangle {
        id: well
        x: minus.width + 4; width: root.unitWidth > 0 ? 88 : Math.max(54, wordsText.visible ? Math.ceil(wordsText.implicitWidth) + 20 : 54); height: 32
        radius: Tokens.rControl
        color: input.activeFocus ? Qt.rgba(0, 0, 0, 0.34) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1; border.color: input.activeFocus ? Tokens.accent : Qt.rgba(1, 1, 1, 0.10)
        Rectangle {
            visible: input.activeFocus
            anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
            color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.45)
        }
        TextInput {
            id: input
            objectName: "numberInput"
            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
            horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
            opacity: wordsText.visible ? 0 : 1
            // Read-only, not disabled, while a save is out: a disabled box would drop the
            // keyboard, and the person would have to click back in after every change.
            readOnly: !root.live
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.name: root.unit !== "" ? root.label + ", " + root.unit : root.label
            selectByMouse: true
            color: Tokens.text; renderType: Tokens.textRender
            font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
            selectionColor: Tokens.accent; selectedTextColor: "white"
            inputMethodHints: Qt.ImhDigitsOnly
            // A number too large cannot be typed. One below the range can (the first digit of
            // a larger one); it is put inside the range when it is taken, and the box then shows
            // the number that was sent.
            validator: IntValidator { bottom: Math.min(root.from, 0); top: Math.max(root.to, 0) }
            text: String(root.value)
            onTextEdited: {
                var typed = parseInt(text)
                if (!isNaN(typed) && typed > root.to) {
                    // More than the most there can be: the box shows the most at once, so the
                    // person sees what will be sent, not a larger number that is cut later.
                    typed = root.to
                    text = String(typed)
                }
                root.draft = isNaN(typed) ? undefined : typed
                settle.stop()
            }
            onAccepted: root.commit()
            onActiveFocusChanged: {
                if (activeFocus) {
                    selectAll()
                } else if (root.draft !== undefined) {
                    root.commit()
                } else {
                    text = String(root.value)
                }
            }
            Keys.onUpPressed: root.stepBy(root.step)
            Keys.onDownPressed: root.stepBy(-root.step)
            Keys.onEscapePressed: { root.forget(); text = String(root.value); selectAll() }
        }
        Txt {
            id: wordsText
            objectName: "numberWords"
            visible: root.said !== ""
            anchors.centerIn: parent
            text: root.said; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
        }
    }
    IconBtn {
        id: plus
        objectName: "numberPlus"
        x: well.x + well.width + 4; anchors.verticalCenter: parent.verticalCenter
        icon: "plus"; size: 28; iconSize: 12; iconStroke: 2.4; variant: "filled"
        enabled: root.live && root.shownValue < root.to
        label: "More"
        onClicked: root.stepBy(root.step)
    }
    Txt {
        id: unitText
        objectName: "numberUnit"
        visible: root.unit !== "" && root.said === ""
        x: plus.x + plus.width + 8; anchors.verticalCenter: parent.verticalCenter
        width: root.unitWidth > 0 ? root.unitWidth : implicitWidth
        text: root.unit; elide: Text.ElideNone
        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
    }
}
