import QtQuick
import QtQuick.Controls
import ".."

// "Audio and subtitles": the glass panel the page opens above the bar. Two columns, "Audio" and
// "Subtitles", with a tick on the chosen row of each; one column (Audio over Subtitles) when the
// window is narrow. "Automatic" and "Off" are the first rows, as the core gives them. The Audio
// list is left out when there is no choice of audio (showAudio false).
// A press on a row chooses it and the panel stays open. Escape asks to close it; a press outside
// is the page's to see.
// The menu holds the keyboard itself and marks one row at a time: it opens on the chosen row of
// the subtitles (of the audio when only that list has rows, or when the subtitles hold only
// "Off", since the menu can then only have been opened for the audio). Up and Down move the
// mark within a list; Tab, Shift+Tab, Left and Right move it to the other list's chosen row;
// Return, Enter and Space choose the marked row. The pointer on a row moves the same mark.
// Every other key is taken and does nothing, so no key reaches the page while the menu is open.
// With a ceiling (maxHeight) each list scrolls under its heading: by the wheel, a drag, or the
// keyboard's mark, which is kept in view.
//
// In:  audioModel, subtitleModel (ListModels whose rows have "words"), audioIndex,
//      subtitleIndex (the chosen rows), showAudio, narrow, maxHeight (the most height the menu
//      may take; 0 or less for no limit).
// Out: markedList ("audio" or "subtitle"; "" with no rows), markedRow (-1 with no rows).
// Signals: audioChosen(index), subtitleChosen(index), closeRequested().
FocusScope {
    id: root
    objectName: "playerTrackMenu"
    property var audioModel: null
    property var subtitleModel: null
    property int audioIndex: -1
    property int subtitleIndex: -1
    property bool showAudio: true
    property bool showFind: false
    property bool showSync: false
    property bool narrow: false
    property real maxHeight: 0
    signal audioChosen(int index)
    signal subtitleChosen(int index)
    signal closeRequested()
    signal subtitleToolRequested(string tool)

    readonly property int rowH: 32
    readonly property int headH: 30
    readonly property int pad: 8
    readonly property int gap: 9                 // between the lists when one stands over the other
    readonly property int colW: narrow ? 260 : 240
    readonly property bool two: !narrow && showAudio
    readonly property int audioCount: showAudio && audioModel ? audioModel.count : 0
    readonly property int subtitleCount: subtitleModel ? subtitleModel.count : 0
    readonly property var tools: {
        var available = []
        if (showFind) available.push({ key: "find", text: "Find subtitles", icon: "search" })
        if (showSync) available.push({ key: "sync", text: "Sync subtitles", icon: "clock" })
        return available
    }
    readonly property int toolsHeight: tools.length > 0 ? tools.length * rowH + gap : 0

    // The page rereads the tracks by emptying the lists and filling them again in one go. The
    // sizes follow the counts a moment later, so that the empty moment never shrinks the menu
    // or throws a list back to its top.
    property int settledAudio: 0
    property int settledSubtitles: 0
    function settleRows() {
        settledAudio = audioCount
        settledSubtitles = subtitleCount
    }
    onAudioCountChanged: Qt.callLater(settleRows)
    onSubtitleCountChanged: Qt.callLater(settleRows)

    // The height each list's rows take, inside the ceiling when there is one.
    readonly property bool limited: maxHeight > 0
    readonly property real audioFull: settledAudio * rowH
    readonly property real subtitleFull: settledSubtitles * rowH
    readonly property real rowsRoom: maxHeight - pad * 2 - headH - toolsHeight
                                    - (!two && showAudio ? headH + gap : 0)
    readonly property real audioShown: {
        if (!showAudio) return 0
        if (!limited) return audioFull
        // One over the other, the audio list (usually short) takes what the subtitles leave,
        // and at least half the room when both are long.
        var room = two ? rowsRoom : Math.max(rowsRoom - subtitleFull, rowsRoom / 2)
        return Math.min(audioFull, Math.max(rowH, room))
    }
    readonly property real subtitleShown: {
        if (!limited) return subtitleFull
        var room = two ? rowsRoom : rowsRoom - audioShown
        return Math.min(subtitleFull, Math.max(rowH, room))
    }

    width: two ? colW * 2 + pad * 3 : colW + pad * 2
    height: pad * 2 + headH + toolsHeight + (two ? Math.max(audioShown, subtitleShown)
            : (showAudio ? headH + audioShown + gap : 0) + subtitleShown)

    // ---- the keyboard's mark: one row of one list ----
    property string markList: "subtitle"
    property int markIndex: 0
    readonly property string markedList: markList === "audio" && audioCount > 0 ? "audio"
                                       : markList === "tools" && tools.length > 0 ? "tools"
                                       : subtitleCount > 0 ? "subtitle"
                                       : audioCount > 0 ? "audio" : tools.length > 0 ? "tools" : ""
    readonly property int markedRow: {
        var count = countFor(markedList)
        return count > 0 ? Math.max(0, Math.min(markIndex, count - 1)) : -1
    }
    function countFor(list) {
        if (list === "audio") return audioCount
        if (list === "subtitle") return subtitleCount
        return list === "tools" ? tools.length : 0
    }
    function chosenIn(list) {
        if (list === "tools") return 0
        return Math.max(0, list === "audio" ? audioIndex : subtitleIndex)
    }
    function markAt(list, index) {
        markList = list
        markIndex = index
    }
    // The keys move the mark and keep it in view.
    function moveTo(list, index) {
        markAt(list, index)
        reveal()
    }
    function moveWithin(by) {
        if (markedList === "") return
        var count = countFor(markedList)
        var next = markedRow + by
        if (tools.length > 0 && next >= count && (markedList === "subtitle" || subtitleCount === 0 && markedList === "audio")) {
            moveTo("tools", 0)
        } else if (markedList === "tools" && next < 0 && (subtitleCount > 0 || audioCount > 0)) {
            var list = subtitleCount > 0 ? "subtitle" : "audio"
            moveTo(list, countFor(list) - 1)
        } else {
            moveTo(markedList, Math.max(0, Math.min(count - 1, next)))
        }
    }
    function moveToList(list) {
        if (list === markedList || markedList === "") return
        if (countFor(list) <= 0) return
        moveTo(list, chosenIn(list))
    }
    function tabToNext(by) {
        var lists = ["audio", "subtitle", "tools"].filter(list => countFor(list) > 0)
        if (lists.length < 2) return
        moveToList(lists[(lists.indexOf(markedList) + lists.length + by) % lists.length])
    }
    function chooseMarked() {
        if (markedRow < 0) return
        if (markedList === "audio") audioChosen(markedRow)
        else if (markedList === "subtitle") subtitleChosen(markedRow)
        else subtitleToolRequested(tools[markedRow].key)
    }
    function reveal() {
        var list = markedList === "audio" ? audioList : markedList === "subtitle" ? subtitleList : null
        if (list === null || markedRow < 0) return
        var top = markedRow * rowH
        var most = Math.max(0, list.contentHeight - list.height)
        if (top < list.contentY) {
            list.contentY = Math.max(0, top)
        } else if (top + rowH > list.contentY + list.height) {
            list.contentY = Math.min(most, top + rowH - list.height)
        }
    }

    Accessible.role: Accessible.PopupMenu
    Accessible.name: "Audio and subtitles"
    Keys.onPressed: function(event) {
        switch (event.key) {
        case Qt.Key_Escape: root.closeRequested(); break
        case Qt.Key_Up: root.moveWithin(-1); break
        case Qt.Key_Down: root.moveWithin(1); break
        case Qt.Key_Left: root.moveToList("audio"); break
        case Qt.Key_Right: root.moveToList("subtitle"); break
        case Qt.Key_Tab: root.tabToNext(event.modifiers & Qt.ShiftModifier ? -1 : 1); break
        case Qt.Key_Backtab: root.tabToNext(-1); break
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space: root.chooseMarked(); break
        default: break
        }
        // Every key stops here: none reaches the page while the menu holds the keyboard.
        event.accepted = true
    }
    // The keyboard comes into the menu when it opens, so its keys reach it, and the mark starts
    // on the chosen row.
    Component.onCompleted: {
        settleRows()
        var first = subtitleCount > 1 || (subtitleCount > 0 && audioCount <= 0) ? "subtitle"
                   : audioCount > 0 ? "audio" : "tools"
        markAt(first, chosenIn(first))
        forceActiveFocus()
        reveal()
    }

    // Presses on the panel's edge or between its rows stop here, not on the picture under it.
    PressShield { anchors.fill: parent }
    PlayerGlass { anchors.fill: parent; radius: Tokens.rGroup }

    component Row_: Item {
        id: row
        property string list: ""
        property int at: -1
        property string words: ""
        property string icon: ""
        property bool chosen: false
        signal chosenNow()
        readonly property bool hot: root.markedList === list && root.markedRow === at
        height: root.rowH
        Accessible.role: Accessible.MenuItem
        Accessible.name: words
        Accessible.checkable: list !== "tools"
        Accessible.checked: chosen
        Accessible.onPressAction: chosenNow()
        Rectangle {
            anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: 1; radius: 6
            color: rowTap.pressed ? Tokens.accentPressed : Tokens.accent
            visible: row.hot
        }
        Icon {
            objectName: "trackTick"
            x: 10; anchors.verticalCenter: parent.verticalCenter
            visible: row.chosen || row.icon !== ""
            name: row.icon !== "" ? row.icon : "check"; size: 14; strokeWidth: 2.4
            color: row.hot ? "white" : Tokens.accentText
        }
        Txt {
            x: 32; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter
            text: row.words; font.pixelSize: Tokens.fsControl
            font.weight: row.chosen ? Font.DemiBold : Font.Normal
            color: row.hot ? "white" : Tokens.text
        }
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: if (hovered) root.markAt(row.list, row.at)
        }
        TapHandler {
            id: rowTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            grabPermissions: PointerHandler.TakeOverForbidden
            onTapped: row.chosenNow()
        }
    }
    component Heading: Item {
        property string text: ""
        width: root.colW; height: root.headH
        Txt {
            x: 12; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 1
            text: parent.text; font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text2
        }
    }
    // The rows of one list, scrolling under its heading when they do not fit.
    component Rows: Flickable {
        id: rows
        readonly property bool scrolls: contentHeight > height + 0.5
        width: root.colW
        contentWidth: width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: scrolls
        ScrollBar.vertical: ScrollBar {
            visible: rows.scrolls
            policy: rows.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            width: 10; padding: 3
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.5 : 0.3)
            }
            background: Item {}
        }
    }

    // Audio, then Subtitles: side by side when wide, one over the other when narrow.
    Heading {
        objectName: "playerAudioHeading"
        visible: root.showAudio
        x: root.pad; y: root.pad
        text: "Audio"
    }
    Rows {
        id: audioList
        objectName: "playerAudioRows"
        visible: root.showAudio
        x: root.pad; y: root.pad + root.headH
        height: root.audioShown
        contentHeight: root.audioFull
        Column {
            Repeater {
                model: root.showAudio ? root.audioModel : null
                Row_ {
                    required property int index
                    required property var model
                    objectName: "playerAudioRow" + index
                    width: audioList.scrolls ? root.colW - 10 : root.colW
                    list: "audio"; at: index
                    words: model.words !== undefined ? String(model.words) : ""
                    chosen: index === root.audioIndex
                    onChosenNow: root.audioChosen(index)
                }
            }
        }
    }
    Rectangle {   // the line between the lists when they stand one over the other
        visible: root.showAudio && !root.two
        x: root.pad + 8; y: audioList.y + audioList.height + 4
        width: root.colW - 16; height: 1; color: Tokens.hairlineStrong
    }
    Heading {
        id: subtitleHeading
        objectName: "playerSubtitleHeading"
        x: root.two ? root.pad * 2 + root.colW : root.pad
        y: root.two || !root.showAudio ? root.pad : audioList.y + audioList.height + root.gap
        text: "Subtitles"
    }
    Rows {
        id: subtitleList
        objectName: "playerSubtitleRows"
        x: subtitleHeading.x; y: subtitleHeading.y + root.headH
        height: root.subtitleShown
        contentHeight: root.subtitleFull
        Column {
            Repeater {
                model: root.subtitleModel
                Row_ {
                    required property int index
                    required property var model
                    objectName: "playerSubtitleRow" + index
                    width: subtitleList.scrolls ? root.colW - 10 : root.colW
                    list: "subtitle"; at: index
                    words: model.words !== undefined ? String(model.words) : ""
                    chosen: index === root.subtitleIndex
                    onChosenNow: root.subtitleChosen(index)
                }
            }
        }
    }
    Column {
        visible: root.tools.length > 0
        x: subtitleList.x
        y: root.height - root.pad - root.toolsHeight + root.gap
        width: root.colW

        Repeater {
            model: root.tools
            Row_ {
                required property int index
                required property var modelData
                objectName: modelData.key === "find" ? "playerFindSubtitles" : "playerSyncSubtitles"
                width: root.colW
                list: "tools"; at: index
                words: modelData.text; icon: modelData.icon
                onChosenNow: root.subtitleToolRequested(modelData.key)
            }
        }
    }
}
