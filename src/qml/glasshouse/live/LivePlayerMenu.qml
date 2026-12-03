import QtQuick
import QtQuick.Controls
import ".."
import "../player" as Player

// "Audio, subtitles and picture": the glass panel the Live player opens above its bar. Up to three
// lists, "Audio", "Subtitles" and "Picture", each only when it offers a choice, side by side, or
// one over another with a hairline between when the window is narrow. The chosen row of each list
// is ticked: it shows what plays now, as the page's store reads it from mpv and the server. There
// is no "Automatic" row; "Off" is the first row of the subtitles. Under the "Picture" heading a
// line can say that a change of picture did not happen.
//
// The rows are the delegates of the store's keyed lists, so an answer of the server that changes
// nothing (a heartbeat every half minute, mpv read every half second) touches none of them: an
// open menu keeps its rows, its ticks and its scroll. The store keeps every row by its place, so a
// reload of the stream that reads the tracks anew changes only a row's words and tick.
//
// A press on a row chooses it and the menu stays open. Escape asks to close it; a press outside
// is the page's to see. The menu holds the keyboard itself and marks one row: it opens on the
// chosen row of the last list shown (Picture, else Subtitles, else Audio). Up and Down move the
// mark within a list; Left and Right, Tab and Shift+Tab move it to the list before or after,
// onto that list's chosen row; Return, Enter and Space choose. The pointer on a row moves the same
// mark. Every key stops here, so none reaches the page while the menu is open. Past maxHeight
// each list's rows scroll under its heading.
//
// In:  audioModel, subtitleModel, pictureModel (keyed lists with the roles words and chosen),
//      showAudio, showSubtitles, showPictures, narrow, maxHeight (0 or less for no limit), note,
//      menuName, audioHeading, subtitleHeading, pictureHeading.
// Out: markedList ("audio", "subtitle", "picture"; "" with no rows), markedRow (-1 with none),
//      rowsMade and rowsGone (how many rows were made and let go, for tests).
// Signals: audioChosen(index), subtitleChosen(index), pictureChosen(index), closeRequested().
FocusScope {
    id: root
    objectName: "liveTrackMenu"
    property var audioModel: null
    property var subtitleModel: null
    property var pictureModel: null
    property bool showAudio: true
    property bool showSubtitles: true
    property bool showPictures: true
    property bool narrow: false
    property real maxHeight: 0
    property string note: ""
    property string menuName: "Audio, subtitles and picture"
    property string audioHeading: "Audio"
    property string subtitleHeading: "Subtitles"
    property string pictureHeading: "Picture"
    signal audioChosen(int index)
    signal subtitleChosen(int index)
    signal pictureChosen(int index)
    signal closeRequested()

    property int rowsMade: 0
    property int rowsGone: 0

    readonly property int rowH: 32
    readonly property int headH: 30
    readonly property int pad: 8
    readonly property int gap: 9                 // between the lists when one stands over another

    // The lists shown, in order.
    readonly property var lists: {
        var out = []
        if (showAudio) out.push("audio")
        if (showSubtitles) out.push("subtitle")
        if (showPictures) out.push("picture")
        return out
    }
    function sectionOf(list) {
        return list === "audio" ? audioSection : list === "subtitle" ? subtitleSection : list === "picture" ? pictureSection : null
    }
    function widthOf(list) {
        return narrow ? 260 : list === "picture" ? 210 : 180
    }
    function countOf(list) {
        var section = sectionOf(list)
        return section !== null && lists.indexOf(list) >= 0 ? section.count : 0
    }

    // The height each list's rows take, inside the ceiling when there is one. Side by side each
    // list has the room under its heading; one over another they share it by their lengths.
    readonly property bool limited: maxHeight > 0
    function rowsHeightOf(list) {
        var section = sectionOf(list)
        if (section === null || lists.indexOf(list) < 0) {
            return 0
        }
        var full = section.count * rowH
        if (!limited) {
            return full
        }
        if (!narrow) {
            return Math.min(full, Math.max(rowH, maxHeight - pad * 2 - headH - section.noteHeight))
        }
        var room = maxHeight - pad * 2 - (lists.length - 1) * gap
        var sum = 0
        for (var i = 0; i < lists.length; ++i) {
            var other = sectionOf(lists[i])
            room -= headH + other.noteHeight
            sum += other.count * rowH
        }
        var share = sum > 0 ? room * full / sum : room
        return Math.min(full, Math.max(rowH, share))
    }

    width: {
        if (narrow) {
            return 260 + pad * 2
        }
        var w = pad
        for (var i = 0; i < lists.length; ++i) {
            w += widthOf(lists[i]) + pad
        }
        return Math.max(w, pad * 2)
    }
    height: {
        if (narrow) {
            var h = pad * 2
            for (var i = 0; i < lists.length; ++i) {
                h += sectionOf(lists[i]).height + (i > 0 ? gap : 0)
            }
            return h
        }
        var tallest = 0
        for (var j = 0; j < lists.length; ++j) {
            tallest = Math.max(tallest, sectionOf(lists[j]).height)
        }
        return pad * 2 + tallest
    }

    // ---- the keyboard's mark: one row of one list ----
    property string markList: ""
    property int markIndex: 0
    // The mark was moved by a key: its ring shows. Moved by the pointer, it is a soft fill.
    property bool keyed: false
    readonly property string markedList: lists.indexOf(markList) >= 0 && countOf(markList) > 0 ? markList : firstWithRows()
    readonly property int markedRow: {
        var count = countOf(markedList)
        return count > 0 ? Math.max(0, Math.min(markIndex, count - 1)) : -1
    }
    function firstWithRows() {
        for (var i = lists.length - 1; i >= 0; --i) {
            if (countOf(lists[i]) > 0) return lists[i]
        }
        return ""
    }
    function chosenIn(list) {
        var section = sectionOf(list)
        var model = section ? section.model : null
        var count = countOf(list)
        for (var i = 0; i < count; ++i) {
            var row = model.get(i)
            if (row && row.chosen === true) return i
        }
        return 0
    }
    function markAt(list, index, byKey) {
        markList = list
        markIndex = index
        keyed = byKey === true
    }
    function moveTo(list, index) {
        markAt(list, index, true)
        reveal()
    }
    function moveWithin(by) {
        if (markedList === "") return
        moveTo(markedList, Math.max(0, Math.min(countOf(markedList) - 1, markedRow + by)))
    }
    // To the list `by` places away among those with rows; `wrap` goes round the ends.
    function moveAcross(by, wrap) {
        var shown = lists.filter(function(list) { return root.countOf(list) > 0 })
        var at = shown.indexOf(markedList)
        if (at < 0 || shown.length < 2) return
        var next = at + by
        if (wrap) {
            next = (next + shown.length) % shown.length
        } else if (next < 0 || next >= shown.length) {
            return
        }
        moveTo(shown[next], chosenIn(shown[next]))
    }
    function chooseMarked() {
        if (markedRow < 0) return
        choose(markedList, markedRow)
    }
    function choose(list, index) {
        if (list === "audio") audioChosen(index)
        else if (list === "subtitle") subtitleChosen(index)
        else if (list === "picture") pictureChosen(index)
    }
    function reveal() {
        var section = sectionOf(markedList)
        if (section === null || markedRow < 0) return
        var flick = section.flick
        var top = markedRow * rowH
        var most = Math.max(0, flick.contentHeight - flick.height)
        if (top < flick.contentY) {
            flick.contentY = Math.max(0, top)
        } else if (top + rowH > flick.contentY + flick.height) {
            flick.contentY = Math.min(most, top + rowH - flick.height)
        }
    }

    Accessible.role: Accessible.PopupMenu
    Accessible.name: menuName
    Keys.onPressed: function(event) {
        switch (event.key) {
        case Qt.Key_Escape: root.closeRequested(); break
        case Qt.Key_Up: root.moveWithin(-1); break
        case Qt.Key_Down: root.moveWithin(1); break
        case Qt.Key_Left: root.moveAcross(-1, false); break
        case Qt.Key_Right: root.moveAcross(1, false); break
        case Qt.Key_Tab: root.moveAcross(1, true); break
        case Qt.Key_Backtab: root.moveAcross(-1, true); break
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space: root.keyed = true; root.chooseMarked(); break
        default: break
        }
        // Every key stops here: none reaches the page while the menu holds the keyboard.
        event.accepted = true
    }
    // The keyboard comes into the menu when it opens, and the mark starts on the chosen row of
    // the last list shown.
    Component.onCompleted: {
        var first = firstWithRows()
        markAt(first, first !== "" ? chosenIn(first) : 0, false)
        forceActiveFocus()
        reveal()
    }

    // Presses on the panel's edge or between its rows stop here, not on the picture under it.
    PressShield { anchors.fill: parent }
    Player.PlayerGlass { anchors.fill: parent; radius: Tokens.rGroup }

    component MenuRow: Item {
        id: row
        property string list: ""
        required property int index
        required property string words
        required property bool chosen
        readonly property bool hot: root.markedList === list && root.markedRow === index
        height: root.rowH
        Accessible.role: Accessible.MenuItem
        Accessible.name: words
        Accessible.checkable: true
        Accessible.checked: chosen
        Accessible.onPressAction: root.choose(list, index)
        Component.onCompleted: root.rowsMade += 1
        Component.onDestruction: root.rowsGone += 1
        Rectangle {   // the mark, moved by the pointer: a soft fill
            anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: 1; radius: 6
            visible: row.hot && !root.keyed
            color: rowTap.pressed ? Tokens.fillPressed : Tokens.fillSubtle
        }
        Rectangle {   // the mark, moved by a key: the keyboard's ring
            anchors.fill: parent; anchors.margins: -1; radius: 7
            visible: row.hot && root.keyed
            color: "transparent"; border.width: 3
            border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
        }
        Icon {
            x: 10; anchors.verticalCenter: parent.verticalCenter
            visible: row.chosen
            name: "check"; size: 14; strokeWidth: 2.4; color: Tokens.accentText
        }
        Txt {
            x: 32; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter
            text: row.words; font.pixelSize: Tokens.fsControl
            font.weight: row.chosen ? Font.DemiBold : Font.Normal
        }
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: if (hovered) root.markAt(row.list, row.index, false)
        }
        TapHandler {
            id: rowTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            grabPermissions: PointerHandler.TakeOverForbidden
            onTapped: root.choose(row.list, row.index)
        }
    }

    // One list: its heading, the note when there is one, and its rows, which scroll under the
    // heading when they do not fit.
    component Section: Item {
        id: section
        property string list: ""
        property string heading: ""
        property string headingName: ""
        property string rowName: ""
        property var model: null
        property string note: ""
        readonly property int count: model ? model.count : 0
        readonly property real noteHeight: note !== "" ? noteText.implicitHeight + 6 : 0
        readonly property real rowsHeight: root.rowsHeightOf(list)
        readonly property alias flick: rowsFlick
        visible: root.lists.indexOf(list) >= 0
        width: root.widthOf(list)
        height: visible ? root.headH + noteHeight + rowsHeight : 0
        Item {
            objectName: section.headingName
            width: parent.width; height: root.headH
            Accessible.role: Accessible.Heading
            Accessible.name: section.heading
            Txt {
                x: 12; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 1
                text: section.heading; font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text2
            }
        }
        Txt {
            id: noteText
            objectName: section.note !== "" ? "livePictureNote" : ""
            visible: section.note !== ""
            x: 12; y: root.headH; width: parent.width - 24
            text: section.note; font.pixelSize: Tokens.fsCaption; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
        Flickable {
            id: rowsFlick
            readonly property bool scrolls: contentHeight > height + 0.5
            y: root.headH + section.noteHeight
            width: parent.width; height: section.rowsHeight
            contentWidth: width; contentHeight: section.count * root.rowH
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: scrolls
            Column {
                Repeater {
                    model: section.model
                    MenuRow {
                        objectName: section.rowName + index
                        width: rowsFlick.scrolls ? section.width - 10 : section.width
                        list: section.list
                    }
                }
            }
            ScrollBar.vertical: ScrollBar {
                visible: rowsFlick.scrolls
                policy: rowsFlick.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                width: 10; padding: 3
                contentItem: Rectangle {
                    implicitWidth: 4; radius: 2
                    color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.5 : 0.3)
                }
                background: Item {}
            }
        }
    }

    // Side by side when wide; one over another, a hairline between, when narrow.
    Section {
        id: audioSection
        list: "audio"; heading: root.audioHeading; headingName: "liveAudioHeading"; rowName: "liveAudioRow"
        model: root.audioModel
        x: root.pad; y: root.pad
    }
    Section {
        id: subtitleSection
        list: "subtitle"; heading: root.subtitleHeading; headingName: "liveSubtitleHeading"; rowName: "liveSubtitleRow"
        model: root.subtitleModel
        x: root.narrow ? root.pad : (audioSection.visible ? audioSection.x + audioSection.width + root.pad : root.pad)
        y: root.narrow && audioSection.visible ? audioSection.y + audioSection.height + root.gap : root.pad
    }
    Section {
        id: pictureSection
        list: "picture"; heading: root.pictureHeading; headingName: "livePictureHeading"; rowName: "livePictureRow"
        model: root.pictureModel
        note: root.note
        readonly property Item before: subtitleSection.visible ? subtitleSection : audioSection.visible ? audioSection : null
        x: root.narrow || before === null ? root.pad : before.x + before.width + root.pad
        y: root.narrow && before !== null ? before.y + before.height + root.gap : root.pad
    }
    // The hairlines between the lists when they stand one over another.
    Rectangle {
        visible: root.narrow && audioSection.visible && (subtitleSection.visible || pictureSection.visible)
        x: root.pad + 8; y: audioSection.y + audioSection.height + 4
        width: 260 - 16; height: 1; color: Tokens.hairlineStrong
    }
    Rectangle {
        visible: root.narrow && subtitleSection.visible && pictureSection.visible
        x: root.pad + 8; y: subtitleSection.y + subtitleSection.height + 4
        width: 260 - 16; height: 1; color: Tokens.hairlineStrong
    }
}
