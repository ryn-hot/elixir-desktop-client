import QtQuick
import QtQuick.Controls
import ".."
import "../addons"
import "../live"

// The Settings screen of the Glasshouse look: a short list of groups on the left, and the one
// that is open on the right.
//
// How it differs from the classic screen, which showed everything on one long page:
//
//   One group is open at a time. A group is built the first time it is opened and kept, and it
//   asks the server only for what it shows. When the page opens it asks only for what the list
//   itself says (how downloads are protected, how many sources work, whether the server
//   answers), and for those only when the person may see them.
//
//   Every row is shown only to the people it is for (`can`). The classic screen showed nearly
//   everything to everyone. The server does not enforce most of this; the hiding is the app's.
//
//   A change says "Saved", or what went wrong, beside the row that was changed. Anything hard
//   to take back asks first (`confirm`).
//
//   The toolbar's search finds rows by their title, their help line and the classic screen's
//   words for the same thing, in every group the person may see.
//
// The words of every row are in SettingsIndex.qml. The groups are one file each, with
// SettingsPane as their root; `groupSources` says which, and a test may put its own there.
Item {
    id: root
    objectName: "settingsPage"
    property var stackView: null
    readonly property Item frame: stackView && stackView.frame ? stackView.frame : null

    // ---- what the frame asks a page ----
    readonly property string pageTitle: "Settings"
    readonly property bool seeThrough: true            // drawn on the window's own wash
    readonly property string searchPlaceholder: "Search settings"
    property string searchQuery: ""
    function setSearchQuery(text) {
        searchQuery = String(text || "")
        if (searchQuery !== "") {
            var open = paneOf(opened)
            if (open) {
                open.wantedRow = ""             // a new search: the last one's row is no longer wanted
            }
        }
    }

    readonly property bool showing: visible
    readonly property alias index: index
    SettingsIndex { id: index }

    // ---- who may see what ----
    readonly property bool signedIn: String(apiClient.authToken || "") !== ""
    readonly property var capabilities: apiClient.capabilities || []
    readonly property bool isOwner: String(apiClient.homeRole || "") === "owner"
    function has(capability) { return capabilities.indexOf(capability) >= 0 }
    readonly property var allowed: ({
        "you": signedIn,
        "admin": signedIn && has("settings_manage"),
        "owner": signedIn && isOwner,
        "live": signedIn && has("live_manage"),
        "live-owner": signedIn && isOwner && has("live_manage") && has("settings_manage"),
        // Live TV set-up has a part for whoever may manage Live TV, and one (its security keys)
        // for whoever may manage the server's secrets.
        "live-setup": signedIn && (has("live_manage") || has("secrets_manage")),
        "scan": signedIn && has("library_scan")
    })
    function can(who) { return allowed[who] === true }

    // ---- the stores: what the groups show and change ----
    // Each talks to the server for one part of Settings and turns what it says into plain words.
    // A store asks for nothing until a part that shows it comes into sight. The few that check
    // again by themselves do so only while `active`, which is while their group is open.
    readonly property alias playback: playbackStore
    readonly property alias protection: protectionStore
    readonly property alias vpnImport: vpnImportStore
    readonly property alias routes: routesStore
    readonly property alias find: findStore
    readonly property alias sources: sourcesStore
    readonly property alias server: serverStore
    readonly property alias abilities: abilitiesStore
    readonly property alias playing: playingStore
    PlaybackStore { id: playbackStore }
    ProtectionStore { id: protectionStore; partner: vpnImportStore }
    VpnImportStore { id: vpnImportStore; partner: protectionStore }
    RoutesStore { id: routesStore }
    FindStore { id: findStore }
    SourcesStore { id: sourcesStore; find: findStore; active: root.showing && !root.searching && root.opened === "sources" }
    ServerStore { id: serverStore; active: root.showing && !root.searching && root.opened === "server" }
    AbilitiesStore { id: abilitiesStore; active: root.showing && !root.searching && root.opened === "server" }
    PlayingStore { id: playingStore; active: root.showing && !root.searching && root.opened === "advanced" }
    // The add-on store's own settings, and Elixir's download apps: the owner's only, each read
    // while its group is open and in sight.
    readonly property alias storeSettings: storeSettingsStore
    readonly property alias downloadApps: downloadAppsStore
    StoreSettingsStore {
        id: storeSettingsStore
        repeats: true
        active: root.showing && !root.searching && root.opened === "sources" && root.can("owner")
    }
    // The download apps' part says when it is in sight: its group can be open without it.
    property bool downloadAppsInSight: false
    DownloadAppsStore {
        id: downloadAppsStore
        active: root.showing && !root.searching && root.opened === "privacy" && root.can("owner") && root.downloadAppsInSight
    }

    // What the list of groups itself says: how downloads are protected and how many sources
    // work, for the people who may see those groups. Asked for when the page opens, before any
    // group is. The protection check is slow and makes the server do real work, so it is asked
    // for once; the sources are one light request, asked again whenever the page comes back.
    property bool factsAsked: false
    function askFacts() {
        if (!showing || !signedIn || !can("admin")) {
            return
        }
        if (!factsAsked) {
            factsAsked = true
            protectionStore.loadStatus()
        }
        sourcesStore.load()
    }
    onShowingChanged: askFacts()
    onAllowedChanged: askFacts()

    // ---- Live TV set-up ----
    // What the Settings place keeps of Live TV set-up while it lives: the word of the row "Protect
    // Live TV", whether Live TV was found switched off, and the notes of who can watch. The set-up
    // page is handed it.
    readonly property alias liveSetupKeeper: liveSetupKeeper
    LiveSetupKeeper { id: liveSetupKeeper }
    // The set-up page's file; a test hands a stand-in.
    property var liveSetupSource: Qt.resolvedUrl("../live/LiveSetupPage.qml")
    // Opens Live TV set-up over this page, at one of its groups ("" for the top). The frame has
    // the one road to it, which also brings the Settings place into sight; without a frame the
    // page is pushed here, the same way.
    function openLiveSetup(group) {
        var wanted = String(group || "")
        if (frame !== null && typeof frame.openLiveSetup === "function") {
            return frame.openLiveSetup(wanted)
        }
        if (stackView === null || stackView === undefined) {
            return false
        }
        var made = stackView.push(liveSetupSource, { stackView: stackView, group: wanted, keeper: liveSetupKeeper })
        if (made && typeof made.showGroup === "function") {
            made.showGroup(wanted)
        }
        return true
    }
    // Back from a page that was over this one: the keyboard comes to the page itself, with no
    // control ringed, but only when nobody holds it. Whatever else has it keeps it.
    property bool covered: false
    StackView.onDeactivated: covered = true
    StackView.onActivated: if (covered) Qt.callLater(root.takeKeyboardBack)
    function takeKeyboardBack() {
        covered = false
        if (root.StackView.view !== null && root.StackView.status !== StackView.Active) {
            return                              // covered again before this turn came
        }
        var window = root.Window.window
        if (!window || !window.visible) {
            return
        }
        for (var at = root; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible) {
                return                          // out of sight
            }
        }
        var holder = window.activeFocusItem
        if (holder === null || holder === window.contentItem || holder === root.frame
                || (root.stackView !== null && holder === root.stackView)) {
            root.forceActiveFocus()
        }
    }

    // ---- the groups ----
    property var groupSources: ({
        "library": "LibraryGroup.qml",
        "playback": "PlaybackGroup.qml",
        "privacy": "PrivacyGroup.qml",
        "sources": "SourcesGroup.qml",
        "people": "PeopleGroup.qml",
        "server": "ServerGroup.qml",
        "advanced": "AdvancedGroup.qml"
    })
    function groupSource(id) {
        var source = groupSources[id]
        return typeof source === "string" ? Qt.resolvedUrl(source) : source
    }
    // The groups the person may see: those with at least one row for them.
    readonly property var shownGroups: {
        var out = []
        var groups = index.groups
        for (var g = 0; g < groups.length; ++g) {
            if (groupShows(groups[g])) {
                out.push(groups[g])
            }
        }
        return out
    }
    function groupShows(group) {
        for (var s = 0; s < group.sections.length; ++s) {
            var names = group.sections[s].rows
            for (var r = 0; r < names.length; ++r) {
                if (can(index.row(names[r]).who)) {
                    return true
                }
            }
        }
        return false
    }
    function isShown(id) {
        for (var i = 0; i < shownGroups.length; ++i) {
            if (shownGroups[i].id === id) {
                return true
            }
        }
        return false
    }
    // The group that is open. One the person may no longer see gives way to the first they may.
    property string open: ""
    readonly property string opened: isShown(open) ? open : (shownGroups.length > 0 ? shownGroups[0].id : "")
    property var built: ({})                           // group -> true once it has been opened

    // What each group's line in the list says. A group with facts of its own says them; the
    // others say what they are for.
    readonly property var summaries: ({
        "privacy": can("admin") ? protectionStore.summary : "",
        "sources": !can("admin") ? "" : sourcesStore.failed && !sourcesStore.loaded ? "Could not check your sources" : sourcesStore.summaryWords,
        "people": String(apiClient.activeProfileName || "") !== "" ? "Signed in as " + apiClient.activeProfileName : "Signed in",
        "server": serverStore.summary
    })
    readonly property var statuses: ({                 // group -> { word, tone }
        "privacy": can("admin") ? { word: protectionStore.statusWord, tone: protectionStore.statusTone } : { word: "", tone: "good" },
        "sources": can("admin") ? sourcesStore.status : { word: "", tone: "good" }
    })
    function summaryOf(group) {
        var said = summaries[group.id]
        return said !== undefined && said !== "" ? said : group.summary
    }
    function statusOf(group) {
        return statuses[group.id] || ({ word: "", tone: "good" })
    }

    function loaderOf(id) {
        for (var i = 0; i < panes.count; ++i) {
            var loader = panes.itemAt(i)
            if (loader && loader.groupId === id) {
                return loader
            }
        }
        return null
    }
    function paneOf(id) {
        var loader = loaderOf(id)
        return loader ? loader.item : null
    }
    // Opens a group; with a row's name, brings that row into sight and lights it.
    function openGroup(id, rowName) {
        if (!isShown(id)) {
            return false
        }
        // a row an earlier search was still waiting for is no longer wanted
        for (var i = 0; i < panes.count; ++i) {
            var other = panes.itemAt(i)
            if (other && other.item && other.item.wantedRow !== undefined) {
                other.item.wantedRow = ""
            }
        }
        // The group is changed before the search is put away: the other way round, the group
        // being left would be in sight again for a moment and ask the server for all it shows.
        open = id
        build(id)
        if (searchQuery !== "") {
            searchQuery = ""
        }
        if (rowName !== undefined && rowName !== "") {
            // The row may not be there yet (its group has just asked the server for it), or
            // may only show after a choice made in another row: the pane keeps looking for it.
            var pane = paneOf(id)
            if (pane) {
                pane.want(rowName, leadsTo[rowName] || "")
            }
        }
        return true
    }
    // Rows that show only once something else is so, and the row that brings them out. A search
    // that finds such a row while it is out of sight takes the person there instead.
    readonly property var leadsTo: ({
        "privacy.vpns": "privacy.way", "privacy.add-vpn": "privacy.way",
        "people.online-sign-out": "people.online",
        "server.anime-anyway": "server.anime",
        "advanced.repair": "advanced.checks", "advanced.port-match": "advanced.port"
    })
    function openRow(rowName) {
        return openGroup(index.row(rowName).group, rowName)
    }
    function build(id) {
        if (built[id] === true || id === "") {
            return
        }
        var loader = loaderOf(id)
        var source = groupSource(id)
        if (!loader || source === undefined || source === null) {
            return                                      // too early, or no such group: nothing is marked as built
        }
        var all = Object.assign({}, built)
        all[id] = true
        built = all
        if (typeof source === "object" && typeof source.createObject === "function") {
            loader.sourceComponent = source             // a test's stand-in
            if (loader.item) {
                if (loader.item.groupId === "") {
                    loader.item.groupId = id
                }
                loader.item.page = root
            }
        } else {
            loader.setSource(source, { page: root })
        }
    }
    onOpenedChanged: build(opened)
    Component.onCompleted: {
        build(opened)
        askFacts()
    }

    // ---- for the groups ----
    function confirm(question) { sheet.ask(question) }
    function toast(text, detail, options) {
        if (frame !== null && typeof frame.toast === "function") {
            frame.toast(text, detail || "", options || ({}))
        }
    }

    // ---- search ----
    readonly property bool searching: searchQuery.trim() !== ""
    readonly property var matches: {
        var words = searchQuery.toLowerCase().split(/\s+/).filter(function(word) { return word !== "" })
        var out = []
        if (words.length === 0) {
            return out
        }
        for (var g = 0; g < shownGroups.length; ++g) {
            var group = shownGroups[g]
            for (var s = 0; s < group.sections.length; ++s) {
                var section = group.sections[s]
                for (var r = 0; r < section.rows.length; ++r) {
                    var name = section.rows[r]
                    var row = index.row(name)
                    if (!can(row.who)) {
                        continue
                    }
                    var text = (row.title + " " + row.help + " " + row.was + " " + group.title + " " + section.title).toLowerCase()
                    var all = true
                    for (var w = 0; w < words.length; ++w) {
                        if (text.indexOf(words[w]) < 0) {
                            all = false
                            break
                        }
                    }
                    if (all) {
                        out.push({ name: name, title: row.title, help: row.help, where: group.title + " › " + section.title, group: group.id })
                    }
                }
            }
        }
        return out
    }

    // ---- layout: the list, then the open group ----
    readonly property int listX: 20
    readonly property int listW: width < 980 ? 264 : 328
    readonly property int paneX: listX + listW + 32
    readonly property int topY: 20

    // The list of groups. It is as tall as its groups; in a window too short for it, it scrolls.
    Flickable {
        id: listScroll
        objectName: "settingsGroupsScroll"
        x: root.listX; y: root.topY
        width: root.listW; height: Math.min(listCard.height, root.height - root.topY - 12)
        contentWidth: width; contentHeight: listCard.height
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
    Group {
        id: listCard
        objectName: "settingsGroups"
        width: root.listW
        Item {
            width: parent.width; height: list.implicitHeight + 12
            Column {
                id: list
                x: 6; y: 6; width: parent.width - 12; spacing: 2
                Repeater {
                    model: root.shownGroups
                    Item {
                        id: entry
                        required property var modelData
                        required property int index
                        // the one group people rarely need sits apart, under a small label
                        readonly property bool apart: modelData.rare === true && index > 0
                        width: list.width
                        height: (apart ? 35 : 0) + line.height
                        Rectangle { visible: entry.apart; x: 10; y: 8; width: parent.width - 20; height: 1; color: Tokens.hairline }
                        Txt {
                            visible: entry.apart
                            x: 10; y: 15; height: 20; verticalAlignment: Text.AlignVCenter
                            text: "Rarely needed"; font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text3
                        }
                        ListRow {
                            id: line
                            objectName: "settingsGroup:" + entry.modelData.id
                            y: entry.apart ? 35 : 0
                            width: parent.width
                            icon: entry.modelData.icon; tone: entry.modelData.tone
                            title: entry.modelData.title
                            summary: root.summaryOf(entry.modelData)
                            status: root.statusOf(entry.modelData).word
                            statusTone: root.statusOf(entry.modelData).tone
                            selected: !root.searching && entry.modelData.id === root.opened
                            chevron: entry.modelData.rare === true
                            onClicked: root.openGroup(entry.modelData.id)
                        }
                    }
                }
            }
        }
    }

    }

    Item {
        id: paneArea
        x: root.paneX; y: root.topY
        width: Math.max(0, root.width - root.paneX - Tokens.margin)
        height: root.height - root.topY

        Repeater {
            id: panes
            model: root.index.groups
            Loader {
                required property var modelData
                readonly property string groupId: modelData.id
                objectName: "settingsLoader:" + groupId
                anchors.fill: parent
                visible: !root.searching && root.opened === groupId
            }
        }

        // What the search found, in place of the open group.
        Flickable {
            id: found
            objectName: "settingsMatches"
            anchors.fill: parent
            visible: root.searching
            contentWidth: width
            contentHeight: foundColumn.height + 40
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: foundColumn
                width: Math.min(found.width - 14, 860)
                Item {
                    width: parent.width; height: 62
                    Txt {
                        objectName: "settingsMatchesTitle"
                        y: -2; width: parent.width
                        text: root.matches.length === 0 ? "No settings found" : "Settings found"
                        font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: -0.4
                    }
                    Txt {
                        objectName: "settingsMatchesCount"
                        y: 32; width: parent.width
                        text: root.matches.length === 0 ? "Nothing in Settings matches “" + root.searchQuery.trim() + "”. Try another word."
                              : root.matches.length === 1 ? "1 setting matches “" + root.searchQuery.trim() + "”"
                              : root.matches.length + " settings match “" + root.searchQuery.trim() + "”"
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                }
                Group {
                    width: parent.width
                    visible: root.matches.length > 0
                    Repeater {
                        model: root.matches
                        Item {
                            id: match
                            required property var modelData
                            required property int index
                            objectName: "settingsMatch:" + modelData.name
                            width: parent ? parent.width : 0
                            height: Math.max(66, matchWords.implicitHeight + 26)
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.title + ", in " + modelData.where
                            Accessible.description: modelData.help
                            Accessible.onPressAction: root.openGroup(modelData.group, modelData.name)
                            Keys.onReturnPressed: root.openGroup(modelData.group, modelData.name)
                            Keys.onEnterPressed: root.openGroup(modelData.group, modelData.name)
                            Keys.onSpacePressed: root.openGroup(modelData.group, modelData.name)
                            Rectangle {
                                anchors.fill: parent; anchors.margins: 4; radius: Tokens.rControl
                                color: matchTap.pressed ? Qt.rgba(0, 0, 0, 0.22) : matchHover.hovered || match.activeFocus ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.0)
                                border.width: match.activeFocus ? 2 : 0; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
                            }
                            Column {
                                id: matchWords
                                x: 18; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 36 - 24
                                spacing: 3
                                Txt { width: parent.width; text: match.modelData.title; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium }
                                Txt {
                                    width: parent.width; text: match.modelData.help; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                                    wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                                }
                                Txt { width: parent.width; text: match.modelData.where; font.pixelSize: Tokens.fsSmall; color: Tokens.text3 }
                            }
                            Icon { anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter; name: "chevron-right"; size: 12; strokeWidth: 2.4; color: Tokens.text3 }
                            Rectangle { visible: match.index < root.matches.length - 1; x: 18; width: parent.width - 36; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline }
                            HoverHandler { id: matchHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { id: matchTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.openGroup(match.modelData.group, match.modelData.name) }
                        }
                    }
                }
            }
        }
    }

    readonly property alias sheet: sheet
    ConfirmSheet { id: sheet }
}
