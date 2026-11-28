import QtQuick
import QtQuick.Controls
import ".."

// The quiet line under the headline of Find & Add: where new titles of the kind shown come from,
// with "Change…" at its end for someone who may change it. "Change…" opens the short list of
// choices in place, under the link: the same saved choice as Settings' "Where new titles come
// from".
//
// When an add cannot go anywhere the line turns orange and says what to do, with the choice in
// place ("Choose…"), or "Open Add-ons", or for someone who may not choose, the words alone.
//
// It shows what it is given and never changes itself. Picking another choice asks (`picked`);
// the page saves it through the Settings store, whose own Ask for the kind is handed in as
// `saving`: while it is out nothing can be picked and a spinner stands after the line, and a
// failed save is said under the line with "Try again". The store also turns a save away while
// another of its saves is out or before its record is in. While something it waits on is out,
// the page says so with `held`, and the line is busy then too, so that no pick is dropped
// without a word. When nothing is out (the record's load failed or gave up), the page says so
// with `unready`: the line is not busy, as it waits for nothing, and "Change…" and "Choose…"
// ask for the record (`recordWanted`) instead of offering a pick that would be turned away.
// "Open Add-ons" needs no record and is never held.
Item {
    id: root
    property string words: ""
    property string tone: ""               // "" or "attention" (orange)
    property string action: ""             // "", "change", "choose" or "addons"
    property string actionWords: ""
    property var options: []               // { value, label }
    property string value: ""              // the choice in use
    property var saving: null              // the Settings store's Ask for the kind, or null
    property bool held: false              // the store would turn a save away now, and waits on something out
    property bool unready: false           // the store would turn a save away now, and nothing is out
    readonly property bool busy: (held && action !== "addons") || (saving !== null && saving !== undefined && saving.busy === true)
    readonly property string error: saving !== null && saving !== undefined ? String(saving.error || "") : ""
    readonly property bool orange: tone === "attention"
    readonly property bool listOpen: list.opened
    readonly property bool listShowing: list.visible  // true a moment longer, while the list fades out
    signal picked(string value)
    signal addOnsWanted()
    signal recordWanted()

    // A control of the line that is hidden never holds the keyboard: when what stands after the
    // words changes while one that goes holds it, the keyboard goes to what stands there now (the
    // line itself when nothing does). So "Choose…" pressed from the keyboard while the record was
    // not in hands it to the choice once the load is out, and back if the load fails again.
    readonly property Item standing: action === "change" ? changeLink
                                   : action === "choose" ? (unready ? chooseAsk : chooseSelect)
                                   : action === "addons" ? addOns : null
    function keepKeyboard() {
        var going = [changeLink, chooseAsk, chooseSelect, addOns].filter(function(one) {
            return one.activeFocus && one !== standing
        })
        if (going.length === 0) {
            return
        }
        if (standing !== null) {
            standing.forceActiveFocus(Qt.TabFocusReason)
        } else {
            root.forceActiveFocus(Qt.TabFocusReason)
        }
    }
    onStandingChanged: keepKeyboard()

    readonly property color orangeInk: "#FFB340"
    readonly property int markRoom: orange ? 15 + 8 : 0
    // Where the words' last line ends, worked out as they are laid out.
    property real lastLineWidth: 0
    property real lastLineY: 0
    readonly property real gap: 10
    // What follows the words: the link, the choice in place or the button, on the words' last
    // line when there is room for it there, else on a line of its own.
    readonly property Item after: action === "change" ? changeLink
                                : action === "choose" ? chooseSlot
                                : action === "addons" ? addOnsSlot : null
    readonly property real afterWidth: (after !== null ? after.width : 0) + (busy ? 26 : 0)
    readonly property bool afterFits: markRoom + lastLineWidth + gap + afterWidth <= width
    readonly property real afterX: afterFits ? markRoom + lastLineWidth + gap : 0
    readonly property real afterY: afterFits ? lastLineY : wordsText.height + 4
    readonly property real afterHeight: after !== null ? after.height : (busy ? 16 : 0)
    readonly property real lineHeight: wordsText.height
    readonly property real topPart: afterWidth > 0 && !afterFits ? wordsText.height + 4 + Math.max(afterHeight, 16)
                                  : Math.max(wordsText.height, afterHeight)
    readonly property real wordsY: after !== null && afterFits && afterHeight > lineHeight ? Math.round((afterHeight - lineHeight) / 2) : 0

    implicitWidth: 1144
    implicitHeight: topPart + (error !== "" ? errorRow.height + 6 : 0)
    height: implicitHeight

    function openList() {
        if (busy || action !== "change") {
            return
        }
        if (unready) {
            recordWanted()
            return
        }
        if (options.length === 0) {
            return
        }
        panel.hoveredIndex = indexOf(value)
        list.hadKeyboard = changeLink.activeFocus
        list.open()
    }
    function indexOf(wanted) {
        for (var i = 0; i < options.length; ++i) {
            if (String(options[i].value) === String(wanted)) return i
        }
        return -1
    }
    function pick(i) {
        list.close()
        if (i >= 0 && i < options.length && String(options[i].value) !== value) {
            picked(String(options[i].value))
        }
    }

    Icon {
        objectName: "whereMark"
        visible: root.orange
        x: 0; y: root.wordsY + Math.round((root.lineHeight - height) / 2)
        name: "warning"; size: 15; strokeWidth: 2.2; color: root.orangeInk
    }
    Txt {
        id: wordsText
        objectName: "whereWords"
        x: root.markRoom; y: root.wordsY
        width: Math.max(0, root.width - root.markRoom)
        text: root.words
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        font.pixelSize: Tokens.fsControl
        font.weight: root.orange ? Font.DemiBold : Font.Normal
        color: root.orange ? root.orangeInk : Tokens.text2
        onLineLaidOut: function(line) {
            if (line.isLast) {
                root.lastLineWidth = Math.ceil(line.implicitWidth)
                root.lastLineY = line.y
            }
        }
    }

    // "Change…": a quiet link, a Tab stop; Return, Enter, Space and Down open the list.
    Item {
        id: changeLink
        objectName: "whereChange"
        readonly property string text: root.actionWords
        readonly property bool live: !root.busy
        visible: root.action === "change"
        x: root.afterX; y: root.afterY + root.wordsY
        width: linkWords.implicitWidth; height: linkWords.implicitHeight
        opacity: root.busy ? 0.5 : 1
        // Always true: a hidden item is passed by on Tab anyway, and Qt will not take the stop
        // from the item that holds the keyboard.
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.actionWords
        Accessible.description: root.words
        Accessible.onPressAction: root.openList()
        Keys.onReturnPressed: root.openList()
        Keys.onEnterPressed: root.openList()
        Keys.onSpacePressed: root.openList()
        Keys.onDownPressed: root.openList()
        Txt {
            id: linkWords
            text: root.actionWords; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
            color: hover.hovered && changeLink.live ? Tokens.accentHover : Tokens.accentText
        }
        Rectangle {
            visible: changeLink.activeFocus
            anchors.fill: parent; anchors.margins: -3; radius: 5
            color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
        }
        HoverHandler { id: hover; cursorShape: changeLink.live ? Qt.PointingHandCursor : Qt.ArrowCursor }
        // The press is taken on an item, not on the words: a text inside a page that scrolls loses
        // its press to the page.
        TapHandler { enabled: changeLink.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: list.opened ? list.close() : root.openList() }

        // The list, opened in place under the link, its right edge on the link's end.
        Popup {
            id: list
            objectName: "whereList"
            property bool hadKeyboard: false
            x: changeLink.width + 10 - width
            y: changeLink.height + 8
            width: Math.max(210, panel.implicitWidth)
            height: panel.implicitHeight
            padding: 0
            margins: 8
            modal: true
            focus: true
            closePolicy: Popup.CloseOnEscape
            onClosed: if (hadKeyboard) changeLink.forceActiveFocus()
            Overlay.modal: PressShield {}
            Overlay.onReleased: list.close()
            background: Item {}
            enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Tokens.dHover } }
            exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Tokens.dPress } }
            contentItem: MenuPanel {
                id: panel
                focus: true
                options: root.options.map(function(one) { return String(one.label) })
                index: root.indexOf(root.value)
                onPicked: function(i) { root.pick(i) }
            }
        }
    }

    // The choice in place, when an add cannot go anywhere until it is made. While the record is
    // not in and nothing is out, a press in its place asks for the record.
    Item {
        id: chooseSlot
        visible: root.action === "choose"
        x: root.afterX; y: root.afterY
        width: visible ? 160 : 0; height: visible ? 28 : 0
        Btn {
            id: chooseAsk
            objectName: "whereChooseAsk"
            visible: root.unready
            anchors.fill: parent
            size: "small"
            text: root.actionWords
            Accessible.description: root.words
            onClicked: root.recordWanted()
        }
        Select {
            id: chooseSelect
            objectName: "whereChoose"
            visible: !root.unready
            anchors.fill: parent
            // The choice in use is what could not add: it is not offered again.
            options: root.options.filter(function(one) { return String(one.value) !== root.value })
            placeholder: root.actionWords
            label: root.words
            busy: root.busy
            onPicked: function(wanted) { root.picked(String(wanted)) }
        }
    }
    Item {
        id: addOnsSlot
        visible: root.action === "addons"
        x: root.afterX; y: root.afterY
        width: visible ? addOns.implicitWidth : 0; height: visible ? addOns.implicitHeight : 0
        Btn {
            id: addOns
            objectName: "whereAddOns"
            anchors.fill: parent
            size: "small"
            text: root.actionWords
            Accessible.description: root.words
            onClicked: root.addOnsWanted()
        }
    }
    Spinner {
        objectName: "whereBusy"
        visible: root.busy
        x: root.after !== null ? root.after.x + root.after.width + 10 : root.afterX
        y: (root.after !== null ? root.after.y : root.afterY) + Math.round(((root.after !== null ? root.after.height : root.lineHeight) - height) / 2)
        size: 14; color: Tokens.text2
    }

    // A save that did not work, under the line.
    Row {
        id: errorRow
        visible: root.error !== ""
        y: root.topPart + 6
        width: root.width
        spacing: 8
        Icon { name: "warning"; size: 13; strokeWidth: 2.2; color: Tokens.redText; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "whereError"
            width: Math.min(implicitWidth, root.width - 21 - (retry.visible ? retry.width + 8 : 0))
            anchors.verticalCenter: parent.verticalCenter
            text: root.error; font.pixelSize: Tokens.fsControl; color: Tokens.redText
        }
        Btn {
            id: retry
            objectName: "whereRetry"
            visible: root.saving !== null && root.saving !== undefined && root.saving.offersRetry === true
            anchors.verticalCenter: parent.verticalCenter
            size: "small"; text: "Try again"; icon: "refresh"
            onClicked: if (root.saving) root.saving.retry()
        }
    }
}
