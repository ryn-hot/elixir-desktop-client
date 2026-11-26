import QtQuick

// Frosted sidebar: the Elixir lockup, the places you can go, then Settings, download protection
// and the signed-in person.
//
// It has the same request signals as the classic sidebar, and its rows carry the same object
// names (navigation_home and so on), so the frame, the tests and the tours can treat the two
// sidebars alike.
Item {
    id: root
    property Item source: null
    property string current: "home"         // the lit destination
    property int downloadsBadge: 0
    property string personName: ""
    property string serverLabel: ""
    // What the server last said about download protection: "protected", "direct",
    // "externally_managed", "blocked", or "" when nothing is known. The line is only shown for
    // a state the server has reported; the sidebar never asks for it itself.
    property string protectionState: ""
    property int topInset: 0                // room for the window's own buttons, when the frame runs under the title bar

    signal homeRequested()
    signal moviesRequested()
    signal seriesRequested()
    signal animeRequested()
    signal liveRequested()
    signal findMediaRequested()
    signal acquisitionRequested()
    signal extensionsRequested()
    signal settingsRequested()
    signal classicLookRequested()
    signal dragStarted()                    // the person started dragging the empty top of the pane

    width: Tokens.sidebarW
    height: parent ? parent.height : Tokens.windowH

    readonly property var watch: [
        { id: "home", label: "Home", icon: "home" },
        { id: "movies", label: "Movies", icon: "film" },
        { id: "series", label: "TV Shows", icon: "tv" },
        { id: "anime", label: "Anime", icon: "sparkle" },
        { id: "live", label: "Live TV", icon: "live" }
    ]
    readonly property var more: [
        { id: "find_media", label: "Find & Add", icon: "search" },
        { id: "acquisition", label: "Downloads", icon: "download" },
        { id: "extensions", label: "Add-ons", icon: "grid" }
    ]
    readonly property var protectionLooks: ({
        "protected": { icon: "shield-check", color: Tokens.green, text: "Downloads are protected" },
        "direct": { icon: "shield-off", color: Tokens.orange, text: "Downloads are not protected" },
        "externally_managed": { icon: "shield", color: Tokens.text2, text: "Protection is set up outside Elixir" },
        "blocked": { icon: "warning", color: Tokens.red, text: "Downloads are blocked" }
    })
    readonly property var protection: protectionLooks[protectionState] || null

    function request(id) {
        if (id === "home") homeRequested()
        else if (id === "movies") moviesRequested()
        else if (id === "series") seriesRequested()
        else if (id === "anime") animeRequested()
        else if (id === "live") liveRequested()
        else if (id === "find_media") findMediaRequested()
        else if (id === "acquisition") acquisitionRequested()
        else if (id === "extensions") extensionsRequested()
        else if (id === "settings") settingsRequested()
    }
    function initials(name) {
        var words = String(name || "").trim().split(/\s+/).filter(function(word) { return word !== "" })
        if (words.length === 0) return ""
        // The first letter, digit or picture of a word, as one capital. By whole character: a
        // name may begin with one that takes two code units. Brackets and the like are skipped.
        function first(word) {
            for (var i = 0; i < word.length;) {
                var point = word.codePointAt(i)
                var mark = String.fromCodePoint(point)
                if (mark.toLowerCase() !== mark.toUpperCase() || (mark >= "0" && mark <= "9") || point > 0x2E7F) {
                    return String.fromCodePoint(mark.toUpperCase().codePointAt(0))
                }
                i += mark.length
            }
            return ""
        }
        var marks = words.map(first).filter(function(mark) { return mark !== "" })
        if (marks.length === 0) return ""
        return marks[0] + (marks.length > 1 ? marks[marks.length - 1] : "")
    }

    Glass { anchors.fill: parent; source: root.source; tint: Tokens.glassChrome; saturation: 0.7 }
    // soft sheen so the pane reads as a sheet of glass, not a flat tint
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.045) }
            GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }
    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.rgba(0, 0, 0, 0.42) }
    Rectangle { anchors.right: parent.right; anchors.rightMargin: 1; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.05) }

    // The top of the pane moves the window, as a title bar does.
    Item {
        width: parent.width; height: brand.y
        DragHandler { target: null; onActiveChanged: if (active) root.dragStarted() }
    }

    // The brand, as the header of the pane. The drop stands in the icon column and the word
    // starts on the label edge, so it reads as the first line of the list below it.
    BrandLockup {
        id: brand
        objectName: "glasshouseBrand"
        x: 22; y: root.topInset > 0 ? root.topInset + 20 : 24
        size: 24; wordAt: 28
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.homeRequested() }
    }

    component SectionLabel: Txt {
        x: 10; height: 22
        font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold
        color: Qt.rgba(1, 1, 1, 0.58)
    }

    // The places you can go. On a window too short for them and the foot of the pane, this
    // list scrolls and the foot stays where it is.
    Flickable {
        id: list
        objectName: "glasshouseNavList"
        x: 12; y: brand.y + 44; width: parent.width - 24
        height: Math.max(0, foot.y - 8 - y)
        contentHeight: places.height
        interactive: contentHeight > height
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: places
            width: list.width; spacing: 2
            SectionLabel { text: "Watch" }
            Repeater {
                model: root.watch
                NavItem {
                    required property var modelData
                    objectName: "navigation_" + modelData.id
                    width: parent.width
                    label: modelData.label; icon: modelData.icon
                    selected: modelData.id === root.current
                    onClicked: root.request(modelData.id)
                }
            }
            Item { width: 1; height: 16 }
            SectionLabel { text: "Get more" }
            Repeater {
                model: root.more
                NavItem {
                    required property var modelData
                    objectName: "navigation_" + modelData.id
                    width: parent.width
                    label: modelData.label; icon: modelData.icon
                    badge: modelData.id === "acquisition" ? root.downloadsBadge : 0
                    selected: modelData.id === root.current
                    onClicked: root.request(modelData.id)
                }
            }
        }
    }

    // pinned to the bottom: Settings, the way back to the classic look, protection, person
    Column {
        id: foot
        x: 12; width: parent.width - 24
        anchors.bottom: parent.bottom; anchors.bottomMargin: 12
        spacing: 0
        NavItem {
            objectName: "navigation_settings"
            width: parent.width
            label: "Settings"; icon: "sliders"
            selected: root.current === "settings"
            onClicked: root.settingsRequested()
        }
        Item { width: 1; height: 2 }
        // Here while both looks exist. It goes when the classic look does.
        NavItem {
            objectName: "navigation_classic_look"
            width: parent.width
            label: "Classic look"; icon: "arrow-right"
            onClicked: root.classicLookRequested()
        }
        Item { width: 1; height: 10 }
        Rectangle { x: 10; width: parent.width - 20; height: 1; color: Tokens.hairline }
        Item { width: 1; height: 6 }
        Item {   // protection: small, calm, and only what the server has said
            objectName: "glasshouseProtection"
            visible: root.protection !== null
            // one line where the words fit, two where the font is wider
            width: parent.width; height: visible ? Math.max(32, protectionWords.contentHeight + 14) : 0
            Icon {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                name: root.protection ? root.protection.icon : "shield"; size: 17; strokeWidth: 1.9
                color: root.protection ? root.protection.color : Tokens.text2
            }
            Txt {
                id: protectionWords
                objectName: "glasshouseProtectionText"
                x: 38; width: parent.width - 46; anchors.verticalCenter: parent.verticalCenter
                text: root.protection ? root.protection.text : ""
                font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; maximumLineCount: 2
            }
        }
        Item {
            objectName: "glasshousePerson"
            width: parent.width; height: 46
            Avatar {
                id: avatar
                x: 6; anchors.verticalCenter: parent.verticalCenter; size: 28
                visible: root.initials(root.personName) !== ""
                initials: root.initials(root.personName)
            }
            Rectangle {   // nobody's name is known: a plain person mark, not a made-up letter
                x: 6; anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28; radius: 14; visible: !avatar.visible
                color: Tokens.fill; border.width: 1; border.color: Tokens.hairlineStrong
                Icon { anchors.centerIn: parent; name: "user"; size: 15; color: Tokens.text2 }
            }
            Txt {
                objectName: "glasshousePersonName"
                x: 44; y: root.serverLabel !== "" ? 7 : 14; width: parent.width - 52
                text: root.personName !== "" ? root.personName : "Signed in"
                font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
            }
            Txt {
                objectName: "glasshouseServer"
                visible: root.serverLabel !== ""
                x: 44; y: 24; width: parent.width - 52
                text: root.serverLabel; font.pixelSize: Tokens.fsCaption; color: Tokens.text3
            }
        }
    }
}
