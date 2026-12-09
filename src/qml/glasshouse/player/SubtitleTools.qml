import QtQuick
import QtQuick.Controls
import ".."

FocusScope {
    id: root
    objectName: "playerSubtitleTools"
    property string mode: "find"
    property bool searchConfigured: true
    property real maxHeight: 400
    property var languages: []
    property string language: "en"
    property var languageWords: null
    property var results: []
    property string resultId: ""
    property string status: ""
    property bool problem: false
    property bool busy: false
    property string trackWords: ""
    property bool canAnalyze: false
    property bool canCancel: false
    property bool canApply: false
    property bool canRestore: false
    property var timingTransform: null
    property var samples: []

    signal backRequested()
    signal languageChangedByUser(string value)
    signal searchRequested()
    signal resultRequested(string resultId)
    signal downloadRequested()
    signal analyzeRequested()
    signal cancelRequested()
    signal applyRequested()
    signal restoreRequested()

    readonly property bool finding: mode === "find"
    readonly property string title: finding ? "Find subtitles" : "Sync subtitles"
    readonly property int margin: 16
    height: Math.min(maxHeight, Math.max(164, header.height + body.implicitHeight + footer.height + margin * 2 + 24))
    Accessible.role: Accessible.Pane
    Accessible.name: title

    function resultDescription(result) {
        var parts = [typeof languageWords === "function" ? languageWords(result.language) : String(result.language || "")]
        if (result.provider) parts.push(String(result.provider))
        if (result.forced) parts.push("Forced")
        if (result.hearing_impaired) parts.push("SDH")
        var evidence = result.evidence || {}
        if (evidence.moviehash_match || evidence === "exact") parts.push("Exact file match")
        else if (evidence.episode_match) parts.push("Episode match · verify release")
        else if (evidence.title_id_match) parts.push("Title match · verify release")
        else parts.push("Approximate match · verify release")
        return parts.filter(part => part !== "").join(" · ")
    }

    function timingSummary(value) {
        if (!value) return ""
        var shift = Number(value.offset_ms)
        var seconds = (Math.abs(shift) / 1000).toFixed(2)
        var offset = shift === 0 ? "No fixed offset" : seconds + " s " + (shift < 0 ? "earlier" : "later")
        var rate = Number(value.rate_num) / Number(value.rate_den)
        return isFinite(rate) && Math.abs(rate - 1) > 0.00001 ? offset + " · timing rate " + (rate * 100).toFixed(2) + "%" : offset
    }

    function cueTime(ms) {
        var milliseconds = Math.max(0, Math.round(Number(ms)))
        if (!isFinite(milliseconds)) return "–"
        var seconds = Math.floor(milliseconds / 1000)
        var minutes = Math.floor(seconds / 60)
        var remainder = seconds % 60
        var fraction = String(milliseconds % 1000).padStart(3, "0")
        return minutes + ":" + String(remainder).padStart(2, "0") + "." + fraction
    }

    function reveal(item) {
        var top = item.mapToItem(body, 0, 0).y
        if (top < viewport.contentY)
            viewport.contentY = top
        else if (top + item.height > viewport.contentY + viewport.height)
            viewport.contentY = Math.min(body.height - viewport.height, top + item.height - viewport.height)
    }

    function moveFocus(forward) {
        var from = root.Window.activeFocusItem || back
        var next = from.nextItemInFocusChain(forward)
        for (var i = 0; next && next !== from && i < 150; ++i) {
            if (next.visible && next.enabled && next.activeFocusOnTab) {
                for (var item = next; item; item = item.parent) {
                    if (item === root) {
                        next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
                        return
                    }
                }
            }
            next = next.nextItemInFocusChain(forward)
        }
        back.forceActiveFocus()
    }

    Component.onCompleted: back.forceActiveFocus()
    Keys.onEscapePressed: function(event) { root.backRequested(); event.accepted = true }
    Keys.onTabPressed: function(event) { root.moveFocus(!(event.modifiers & Qt.ShiftModifier)); event.accepted = true }
    Keys.onBacktabPressed: function(event) { root.moveFocus(false); event.accepted = true }
    Keys.onPressed: function(event) { event.accepted = true }

    PressShield { anchors.fill: parent }
    PlayerGlass { anchors.fill: parent; radius: Tokens.rGroup; strong: true }

    Item {
        id: header
        x: root.margin; y: root.margin; width: root.width - root.margin * 2; height: 32

        Btn {
            id: back
            objectName: "playerSubtitleToolsBack"
            width: implicitWidth; height: parent.height
            text: "Back"; icon: "chevron-left"; variant: "quiet"; onArt: true
            onClicked: root.backRequested()
        }
        Txt {
            x: back.width + 12; width: parent.width - x
            anchors.verticalCenter: parent.verticalCenter
            text: root.title; font.pixelSize: Tokens.fsTitle3; font.weight: Font.DemiBold
        }
    }

    Flickable {
        id: viewport
        x: root.margin; y: header.y + header.height + 12
        width: root.width - root.margin * 2
        height: Math.max(0, footer.y - y - 12)
        contentWidth: width; contentHeight: body.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar {
            policy: viewport.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }

        Column {
            id: body
            width: viewport.width; spacing: 10

            Item {
                visible: root.finding && root.searchConfigured
                width: parent.width; height: 32
                Select {
                    id: languageSelect
                    objectName: "playerSubtitleLanguage"
                    label: "Subtitle language"; placeholder: "Language"
                    width: parent.width - search.width - 10; height: parent.height
                    options: root.languages; value: root.language; menuEdge: "left"
                    enabled: !root.busy
                    onPicked: function(value) { root.languageChangedByUser(String(value)) }
                }
                Btn {
                    id: search
                    objectName: "playerSubtitleSearch"
                    anchors.right: parent.right
                    width: implicitWidth; height: parent.height
                    text: "Search"; icon: "search"; onArt: true
                    enabled: !root.busy && root.language !== ""
                    onClicked: root.searchRequested()
                }
            }
            Txt {
                visible: !root.finding && root.trackWords !== ""
                width: parent.width
                text: root.trackWords
                font.pixelSize: Tokens.fsControl; color: Tokens.text2
            }
            Txt {
                objectName: "playerSubtitleToolsStatus"
                visible: text !== ""
                width: parent.width
                text: root.status; wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsControl
                color: root.problem ? Tokens.redText : Tokens.text2
            }

            Repeater {
                model: root.finding && root.searchConfigured ? root.results : []
                Item {
                    id: resultRow
                    required property int index
                    required property var modelData
                    objectName: "playerSubtitleResult" + index
                    width: body.width - (viewport.interactive ? 10 : 0); height: 50
                    activeFocusOnTab: enabled
                    enabled: !root.busy
                    readonly property bool chosen: modelData.id === root.resultId
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: titleLine.text + ", " + detailLine.text
                    Accessible.checked: chosen
                    Accessible.onPressAction: if (enabled) root.resultRequested(modelData.id)
                    Keys.onReturnPressed: root.resultRequested(modelData.id)
                    Keys.onEnterPressed: root.resultRequested(modelData.id)
                    Keys.onSpacePressed: root.resultRequested(modelData.id)
                    onActiveFocusChanged: if (activeFocus) root.reveal(resultRow)
                    Rectangle {
                        anchors.fill: parent; radius: Tokens.rControl
                        color: resultRow.chosen ? Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.30)
                              : resultHover.hovered ? Tokens.fillHover : Tokens.fill
                        border.color: resultRow.activeFocus ? Tokens.accent : Tokens.hairlineStrong
                    }
                    Txt {
                        id: titleLine
                        x: 11; y: 6; width: parent.width - 22
                        text: String(resultRow.modelData.file_name || "Subtitle file")
                        font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
                    }
                    Txt {
                        id: detailLine
                        x: 11; y: 26; width: parent.width - 22
                        text: root.resultDescription(resultRow.modelData)
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                    }
                    HoverHandler { id: resultHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.resultRequested(resultRow.modelData.id) }
                }
            }

            Txt {
                objectName: "playerSubtitleTimingPreview"
                visible: !root.finding && root.timingTransform !== null
                width: parent.width
                text: root.timingSummary(root.timingTransform)
                font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
            }
            Repeater {
                model: !root.finding && root.timingTransform !== null ? root.samples : []
                Txt {
                    required property var modelData
                    width: body.width
                    text: root.cueTime(modelData.original_start_ms) + "–" + root.cueTime(modelData.original_end_ms)
                          + " → " + root.cueTime(modelData.proposed_start_ms) + "–" + root.cueTime(modelData.proposed_end_ms)
                    font.pixelSize: Tokens.fsSmall; font.features: { "tnum": 1 }; color: Tokens.text2
                }
            }
        }
    }

    Row {
        id: footer
        x: root.margin; y: root.height - root.margin - height
        height: 32; spacing: 8

        Btn {
            objectName: "playerSubtitleDownloadApply"
            visible: root.finding && root.searchConfigured
            width: implicitWidth; height: parent.height
            text: "Download & apply"; variant: "primary"
            enabled: !root.busy && root.resultId !== ""
            onClicked: root.downloadRequested()
        }
        Btn {
            objectName: "playerSubtitleAnalyze"
            visible: !root.finding && !root.canApply && !root.canCancel && root.timingTransform === null
            width: implicitWidth; height: parent.height
            text: "Analyze timing"; variant: "primary"
            enabled: !root.busy && root.canAnalyze
            onClicked: root.analyzeRequested()
        }
        Btn {
            objectName: "playerSubtitleCancelTiming"
            visible: !root.finding && root.canCancel
            width: implicitWidth; height: parent.height
            text: "Cancel analysis"; onArt: true
            onClicked: root.cancelRequested()
        }
        Btn {
            objectName: "playerSubtitleApplyTiming"
            visible: !root.finding && root.canApply
            width: implicitWidth; height: parent.height
            text: "Apply correction"; variant: "primary"
            enabled: !root.busy
            onClicked: root.applyRequested()
        }
        Btn {
            objectName: "playerSubtitleRestoreTiming"
            visible: !root.finding && root.canRestore
            width: implicitWidth; height: parent.height
            text: "Restore original"; onArt: true
            enabled: !root.busy
            onClicked: root.restoreRequested()
        }
    }
}
