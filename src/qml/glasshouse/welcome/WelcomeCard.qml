import QtQuick
import QtQuick.Effects
import ".."

// The Welcome card: one glass card over the hills. At its head the drop, "Elixir" and the line
// of welcome, then the calm note or the line that belongs to no field; under them the face
// (sign in, choose a server, create an account, choose a new password) in a Loader. The head
// never moves; only the middle changes, cross-fading over Tokens.dState while the card's height
// follows. When the card would be taller than its room, the middle scrolls inside the card.
//
// The card draws what `store` (WelcomeStore) says and sends every action to it; every word comes
// from `text` (WelcomeText). It reads nothing else.
//
//   store, text     handed in by the page
//   ground          the item the glass blurs (the page's HillsGround)
//   roomWidth, roomHeight   the room the card is placed in (its parent's size by default). The
//                   card is 420 wide while the room is at least 468, else the room's width less 32
//                   (never under 288); it centres itself 6 above the middle, at least 24 from the
//                   room's top and bottom (12 in a short room); it is never taller than that
//                   leaves, and its middle scrolls instead.
//
// Measures from the approved card: radius 24, 40 inside at the sides, 38 above the drop, 22 under
// the last link, the drop at 84, 14 to the line of welcome, 28 to the first field (22 after a
// calm note, 16 after a problem line). In a short room (under 620 high) the drop is 64 and 28 from
// the top. A cut middle ends 22 above the card's border (the 22 does not scroll), and what is cut
// fades out over 16 at each edge where more lies beyond it.
Item {
    id: card
    objectName: "welcomeCard"

    property var store: null
    property var text: null
    property Item ground: null
    property real roomWidth: parent ? parent.width : 0
    property real roomHeight: parent ? parent.height : 0

    readonly property int pad: 40
    readonly property int cardW: roomWidth >= 468 ? 420 : Math.max(288, Math.floor(roomWidth - 32))
    // A room that has no height yet (a page is sized after it is made) is not a short room.
    readonly property bool shortRoom: roomHeight > 0 && roomHeight < 620
    // The least the card keeps from its room's top and bottom: 24, and 12 in a short room, where
    // every line counts (the page's room already ends under the window's own buttons).
    readonly property int edgeGap: shortRoom ? 12 : 24
    readonly property real maxHeight: Math.max(160, roomHeight - 2 * edgeGap)
    readonly property int lockupSize: shortRoom ? 64 : 84
    readonly property int headTop: shortRoom ? 28 : 38
    readonly property int fadeHeight: 16

    // What shows in the middle: the store's face, or the wait while a kept sign-in comes back.
    readonly property string shownKey: !store || !text ? "" : store.restoring ? "restoring" : String(store.face)

    // The one line under the line of welcome: a problem wins over a note, since it answers the
    // press just made.
    readonly property string noticeKind: store ? String(store.noticeShown) : ""
    readonly property bool hasProblem: !!store && store.problem !== ""
    readonly property bool hasNotice: !hasProblem && noticeKind !== ""
    readonly property bool hasLine: hasProblem || hasNotice
    readonly property string noticeWords: hasNotice ? String(store.noticeWords) : ""
    readonly property string noticeIcon: noticeKind === "passwordChanged" ? "check" : "info"

    readonly property Item liveFace: front === 0 ? faceA.item : faceB.item
    readonly property real topGap: !hasLine ? 28 : hasNotice && noticeKind !== "keptUnanswered" ? 22 : 16
    readonly property real faceHeight: liveFace ? liveFace.implicitHeight : 0
    // The gap under the head and the face; the middle is that and the 22 under the last link,
    // which stays put, outside what scrolls, under a cut middle.
    readonly property real scrollHeight: topGap + faceHeight
    readonly property real middleHeight: scrollHeight + 22
    readonly property real headHeight: headTop + header.height
    readonly property bool overflow: headHeight + middleHeight > maxHeight
    readonly property real targetHeight: overflow ? maxHeight : headHeight + middleHeight
    readonly property bool changing: fade.running
    property alias middle: viewport

    width: cardW
    height: targetHeight
    x: Math.round((roomWidth - width) / 2)
    y: Math.max(edgeGap, Math.round((roomHeight - height) / 2) - 6)
    Behavior on height {
        enabled: card.settled
        NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease }
    }

    // Escape goes Back from a face that has Back; on the sign-in face there is nowhere to go.
    Keys.onEscapePressed: function(event) {
        if (card.store && card.store.canGoBack && card.shownKey !== "restoring") {
            card.store.back()
            event.accepted = true
        } else {
            event.accepted = false
        }
    }

    // ---- the glass, as approved ----
    Rectangle {
        anchors.fill: parent; radius: 24; color: "black"; opacity: 0.9
        // the shadow needs the graphics card
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0
            blurMax: 64; shadowVerticalOffset: 24
        }
    }
    Glass {
        anchors.fill: parent; source: card.ground; radius: 24
        tint: Qt.rgba(0.085, 0.095, 0.125, 0.62); saturation: 0.6; downscale: 3
    }
    Rectangle {   // the sheen: the same light that falls across the sidebar
        anchors.fill: parent; radius: 24
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 0.42; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    // "Back", at the card's inner top left. First in the tree, so that Tab reaches it first.
    Btn {
        id: backButton
        objectName: "welcomeBack"
        z: 2
        visible: !!card.store && card.store.canGoBack && card.shownKey !== "restoring"
        x: 16; y: 16
        variant: "quiet"; icon: "chevron-left"
        text: card.text ? card.text.back : ""
        enabled: !!card.store && card.store.linksLive
        onClicked: card.store.back()
    }

    // ---- the head: the drop, the word, the line; it never moves ----
    Column {
        id: header
        x: card.pad; y: card.headTop
        width: card.width - card.pad * 2
        BrandLockup {
            objectName: "welcomeLockup"
            size: card.lockupSize; stacked: true; glow: true
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Item { width: 1; height: 14 }
        Txt {
            objectName: "welcomeLine"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: card.store ? card.store.line : ""
            font.pixelSize: Tokens.fsBody; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Item { width: 1; height: 14; visible: card.hasLine }
        ServerLine {
            visible: card.hasProblem
            width: parent.width
            text: card.hasProblem ? card.store.problem : ""
            action: card.store ? card.store.problemActionWords : ""
            // "Use a different server" is long: it goes on a line of its own
            actionBelow: !!card.store && card.store.problemAction === "differentServer"
            onActionPressed: card.store.act(card.store.problemAction)
        }
        // The calm note: a soft pill, or, for a kept sign-in waiting for its server, a quiet line
        // with a spinner (nothing is forgotten and nothing is asked of the person).
        Item {
            id: notice
            objectName: "welcomeNotice"
            visible: card.hasNotice
            width: parent.width
            height: card.noticeKind === "keptUnanswered" ? waitLine.implicitHeight : notePill.implicitHeight
            // the pill or the wait inside is the one alert; this holder says nothing itself
            NoticePill {
                id: notePill
                objectName: "welcomeNoticePillBox"
                visible: card.hasNotice && card.noticeKind !== "keptUnanswered"
                width: parent.width
                text: visible ? card.noticeWords : ""
                icon: card.noticeIcon
            }
            ServerLine {
                id: waitLine
                objectName: "welcomeNoticeWait"
                visible: card.noticeKind === "keptUnanswered" && card.hasNotice
                width: parent.width
                tone: "calm"; busy: visible
                text: visible ? card.noticeWords : ""
            }
        }
    }

    // ---- the middle: the face ----
    Flickable {
        id: viewport
        objectName: "welcomeMiddle"
        x: 0
        y: card.headHeight + (card.overflow ? 12 : 0)     // a cut middle keeps clear of the head
        width: card.width
        // a cut middle ends 22 above the border, and the 22 does not scroll; a whole one runs to
        // the border, the 22 its own last space, so that nothing is clipped while the card grows
        height: Math.max(0, card.height - y - (card.overflow ? 22 : 0))
        contentWidth: width
        contentHeight: card.overflow ? card.scrollHeight : card.middleHeight
        clip: true
        interactive: card.overflow
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        // A cut edge fades what is cut, not the glass: the middle is drawn through a mask that
        // runs from clear to solid over the fade's height, at each edge beyond which more lies.
        // Nothing is painted over the card. (The mask needs the graphics card: without it the cut is plain.)
        layer.enabled: card.overflow && GraphicsInfo.api !== GraphicsInfo.Software
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            maskThresholdMin: 0.382; maskSpreadAtMin: 0.618      // Glass's own values: a soft curve over about half the band
        }

        // Two places for a face, so that the old one fades out while the new one fades in. Only
        // the front one is live; the other takes no press and is emptied when its fade ends.
        Item {
            id: slotA
            x: card.pad; y: card.topGap
            width: card.width - card.pad * 2
            height: faceA.item ? faceA.item.implicitHeight : 0
            opacity: 0
            Loader { id: faceA; width: parent.width; height: parent.height }
            PressShield { anchors.fill: parent; z: 1; visible: card.front !== 0 }
        }
        Item {
            id: slotB
            x: card.pad; y: card.topGap
            width: card.width - card.pad * 2
            height: faceB.item ? faceB.item.implicitHeight : 0
            opacity: 0
            Loader { id: faceB; width: parent.width; height: parent.height }
            PressShield { anchors.fill: parent; z: 1; visible: card.front !== 1 }
        }
    }

    // Where the middle fades at a cut edge: a band at the top once the middle is scrolled, one at
    // the bottom while more lies below. The two items only say where and when (tests and the
    // card's own reveal() read them); the fading itself is the mask under them, through which the
    // middle is drawn. They draw nothing and take no press.
    Item {
        id: fadeTop
        objectName: "welcomeFadeTop"
        visible: card.overflow && viewport.contentY > 0.5
        x: 0; y: viewport.y
        width: card.width; height: card.fadeHeight
    }
    Item {
        id: fadeBottom
        objectName: "welcomeFadeBottom"
        visible: card.overflow && viewport.contentY < viewport.contentHeight - viewport.height - 0.5
        x: 0; y: viewport.y + viewport.height - height
        width: card.width; height: card.fadeHeight
    }
    Item {
        id: fadeMask
        objectName: "welcomeFadeMask"
        visible: false
        layer.enabled: viewport.layer.enabled
        layer.smooth: true
        width: viewport.width; height: viewport.height
        Rectangle {
            width: parent.width; height: card.fadeHeight
            gradient: Gradient {
                GradientStop { position: 0.0; color: fadeTop.visible ? "transparent" : "black" }
                GradientStop { position: 1.0; color: "black" }
            }
        }
        Rectangle { y: card.fadeHeight; width: parent.width; height: Math.max(0, parent.height - 2 * card.fadeHeight); color: "black" }
        Rectangle {
            y: parent.height - height
            width: parent.width; height: card.fadeHeight
            gradient: Gradient {
                GradientStop { position: 0.0; color: "black" }
                GradientStop { position: 1.0; color: fadeBottom.visible ? "transparent" : "black" }
            }
        }
    }

    // a quiet scroll bar while the middle is cut
    Rectangle {
        objectName: "welcomeScrollBar"
        visible: card.overflow
        x: card.width - 12; y: viewport.y + 4
        width: 4; height: Math.max(0, viewport.height - 8); radius: 2
        color: Qt.rgba(1, 1, 1, 0.06)
        Rectangle {
            width: parent.width; radius: 2; color: Qt.rgba(1, 1, 1, 0.32)
            height: Math.min(parent.height, Math.max(24, parent.height * viewport.height / Math.max(1, viewport.contentHeight)))
            y: (parent.height - height) * Math.min(1, viewport.contentY / Math.max(1, viewport.contentHeight - viewport.height))
        }
    }

    // While a kept sign-in is being brought back: a spinner and the words, no fields.
    Component {
        id: restoringFace
        Item {
            id: wait
            objectName: "welcomeRestoring"
            // False while it fades out: it no longer takes the keyboard.
            property bool live: true
            implicitHeight: Math.max(64, waitRow.height + 24)
            // It holds the keyboard while the fields are gone, and says what is happening.
            Accessible.role: Accessible.AlertMessage
            Accessible.name: card.store ? card.store.restoringWords : ""
            Accessible.focusable: true
            Timer { interval: 0; running: true; onTriggered: if (wait.live) wait.forceActiveFocus() }
            Row {
                id: waitRow
                anchors.centerIn: parent
                spacing: 10
                Spinner {
                    id: waitSpinner
                    objectName: "welcomeRestoringSpinner"
                    size: 18; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter
                }
                Txt {
                    objectName: "welcomeRestoringWords"
                    anchors.verticalCenter: parent.verticalCenter
                    // the words wrap inside the card's inner width, less the spinner
                    width: Math.min(Math.ceil(implicitWidth), wait.width - waitSpinner.width - waitRow.spacing)
                    text: card.store ? card.store.restoringWords : ""
                    color: Tokens.text2; font.pixelSize: Tokens.fsBody
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }

    // ---- changing the face ----
    property int front: 0
    property string loadedKey: ""
    property bool ready: false
    property bool settled: false

    function fileOf(key) {
        return key === "signin" ? "SignInFace.qml" : key === "server" ? "ServerFace.qml"
             : key === "create" ? "CreateFace.qml" : key === "password" ? "PasswordFace.qml" : ""
    }
    function loaderAt(index) { return index === 0 ? faceA : faceB }
    function slotAt(index) { return index === 0 ? slotA : slotB }
    function unload(loader) {
        loader.sourceComponent = undefined
        loader.source = ""
    }
    function load(loader, key) {
        if (key === "restoring") {
            loader.source = ""
            loader.sourceComponent = restoringFace
        } else if (fileOf(key) !== "") {
            loader.sourceComponent = undefined
            loader.setSource(Qt.resolvedUrl(fileOf(key)), { store: card.store, text: card.text })
        }
    }
    function swap() {
        var key = shownKey
        if (!ready || key === loadedKey) {
            return
        }
        var first = loadedKey === ""
        loadedKey = key
        fade.stop()
        var old = front
        var next = 1 - front
        var oldFace = loaderAt(old).item
        if (oldFace && oldFace.live !== undefined) {
            oldFace.live = false                // it no longer takes the keyboard from the store
        }
        unload(loaderAt(next))                  // a face still fading out from an earlier change
        front = next
        wish = null
        scroll.stop()
        viewport.contentY = 0
        load(loaderAt(next), key)
        if (first || !settled) {
            slotAt(next).opacity = 1
            slotAt(old).opacity = 0
            unload(loaderAt(old))
            return
        }
        slotAt(next).opacity = 0
        fadeIn.target = slotAt(next)
        fadeOut.target = slotAt(old)
        fadeOut.from = slotAt(old).opacity
        fade.start()
    }
    function dropOld() {
        var old = 1 - front
        slotAt(old).opacity = 0
        unload(loaderAt(old))
    }
    ParallelAnimation {
        id: fade
        NumberAnimation { id: fadeIn; property: "opacity"; from: 0; to: 1; duration: Tokens.dState; easing.type: Tokens.ease }
        NumberAnimation { id: fadeOut; property: "opacity"; to: 0; duration: Tokens.dState; easing.type: Tokens.ease }
        onFinished: card.dropOld()
    }
    onShownKeyChanged: swap()
    onOverflowChanged: if (!overflow) viewport.contentY = 0

    // Brings a control in the middle into sight, when the middle is cut (Tab, a refusal).
    function reveal(item) {
        if (!item || !overflow) {
            return
        }
        var at = item
        while (at && at !== viewport.contentItem) {
            at = at.parent
        }
        if (!at) {
            return
        }
        // clear of the fades at the cut edges
        var top = item.mapToItem(viewport.contentItem, 0, 0).y - card.fadeHeight
        var bottom = top + item.height + 2 * card.fadeHeight
        var most = Math.max(0, viewport.contentHeight - viewport.height)
        if (top < viewport.contentY) {
            viewport.contentY = Math.max(0, Math.min(most, top))
        } else if (bottom > viewport.contentY + viewport.height) {
            viewport.contentY = Math.max(0, Math.min(most, bottom - viewport.height))
        }
    }
    // A face asks for a part of itself to be brought into sight (showWanted). The part may still be
    // taking its place and size, and the card its height, so the wish is kept for a moment and
    // answered again as the middle grows, each time a turn later, when every measure has settled;
    // it is measured against the height the card is growing to. As much of the part as fits is
    // shown, from its top. The person's own scrolling ends the wish.
    property Item wish: null
    function showSoon(part) {
        wish = part
        wishDrop.restart()
        Qt.callLater(card.answerWish)
    }
    function answerWish() {
        if (!wish || !overflow) {
            return
        }
        var room = Math.max(0, targetHeight - viewport.y - 22)
        var most = Math.max(0, viewport.contentHeight - room)
        // clear of the fades at the cut edges
        var top = wish.mapToItem(viewport.contentItem, 0, 0).y - card.fadeHeight
        var bottom = top + wish.height + 2 * card.fadeHeight
        var now = scroll.running ? scroll.to : viewport.contentY
        var to = now
        if (bottom > to + room) {
            to = bottom - room
        }
        if (top < to) {
            to = top
        }
        to = Math.max(0, Math.min(most, to))
        if (to !== now) {
            scroll.stop()
            scroll.from = viewport.contentY
            scroll.to = to
            scroll.start()
        }
    }
    onMiddleHeightChanged: if (wish) Qt.callLater(card.answerWish)
    Timer { id: wishDrop; objectName: "welcomeWishDrop"; interval: 600; onTriggered: card.wish = null }
    NumberAnimation { id: scroll; objectName: "welcomeScroll"; target: viewport; property: "contentY"; duration: Tokens.dState; easing.type: Tokens.ease }
    Connections {
        target: card.liveFace
        ignoreUnknownSignals: true
        function onShowWanted(part) { card.showSoon(part) }
    }
    Connections {
        target: viewport
        function onMovementStarted() { card.wish = null; scroll.stop() }
    }
    Connections {
        target: card.Window.window
        function onActiveFocusItemChanged() { if (card && card.Window.window) card.reveal(card.Window.window.activeFocusItem) }   // not while the page is taken down
    }

    Component.onCompleted: {
        ready = true
        swap()
        if (roomHeight > 0) {
            settleSoon.start()
        }
    }
    // The card takes its first height at once, and that is the height it has once its room has
    // a size (a page is sized after it is made); later changes of height are animated.
    onRoomHeightChanged: if (ready && !settled && roomHeight > 0) settleSoon.restart()
    Timer { id: settleSoon; interval: 0; onTriggered: card.settled = true }
}
