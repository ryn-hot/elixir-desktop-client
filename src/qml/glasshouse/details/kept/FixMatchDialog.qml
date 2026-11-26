import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5

import "../../../components"
import "../.." as Glasshouse
import "../../settings" as Settings
import "../../Plain.js" as Plain
import Elixir 1.0

// The "Fix Match" dialog of the classic Details page, kept as it is and opened from the rebuilt
// page until its own milestone rebuilds it. It keeps the classic look on purpose.
//
// The page calls openForEntry(entry) with a pending review entry. The dialog asks for that
// entry's detail and takes only the answer about it. Apply sends the match as before, inside a
// request ticket of its own, so a second press while it is out sends nothing, and the answer
// said is the answer to that press. applied() tells the page to refresh.
Dialog {
    id: root
    objectName: "fixMatchDialog"

    property string mediaId: ""
    property string kind: ""
    // `title` is the Dialog's own property; the page sets it to the title's name. The Dialog
    // would show it in a header of its own, which the classic dialog did not have.
    header: null
    readonly property bool busy: applying.busy

    // applied() is the Dialog's own signal; it is given out when a match has been applied, so
    // that the page can refresh.

    property string reviewStatusText: ""
    property string activeReviewId: ""
    property var activeReview: null
    // The request for the detail of the entry shown, so that only its failure is said here.
    property double detailTicket: 0
    // How long the dialog waits for the entry's detail before it says no answer came.
    property int detailLimit: 60000
    // Why the entry's detail could not be loaded; "" when it did not fail.
    property string detailFailure: ""
    // Until the detail has come the dialog cannot say what the match is or what to pick.
    readonly property bool detailLoading: activeReview === null && detailTicket !== 0

    property Glasshouse.Ask applying: Glasshouse.Ask {
        failWords: "Request failed."
        canRetry: false
        limit: 60000                 // as every other press on the page: not the ten-minute default
        onFinished: function(ok, result) { root.answered(ok) }
    }

    // The entry the apply out now is for: its answer is said only while that entry is shown.
    property string applyingReviewId: ""

    function answered(ok) {
        var shown = applyingReviewId === activeReviewId
        applyingReviewId = ""
        if (ok) {
            if (shown) {
                reviewStatusText = "Match applied."
            }
            applied()
        } else if (shown) {
            reviewStatusText = applying.error
        }
    }

    function openForEntry(entry) {
        if (!entry || !entry.id) {
            reviewStatusText = "No review entry found for this file."
            return
        }
        activeReviewId = String(entry.id)
        activeReview = null
        reviewStatusText = ""
        loadDetail()
        open()
    }

    // Asks for the detail of the entry shown; "Try again" asks the same.
    function loadDetail() {
        if (activeReviewId === "") {
            return
        }
        detailFailure = ""
        var ticket = apiClient.beginRequestTicket()
        detailTicket = ticket
        apiClient.fetchReviewQueueDetail(activeReviewId)
        apiClient.endRequestTicket(ticket)
    }

    Settings.LoadWatch {
        id: detailWatch
        ticket: root.detailTicket
        limit: root.detailLimit
        onGaveUp: function(ticket) {
            root.detailTicket = 0
            if (root.activeReview === null) {
                root.detailFailure = "Could not load the matches. " + Plain.reason(detailWatch.said)
            }
        }
    }

    function normalizeCandidates(review) {
        if (!review || !review.candidates) {
            return []
        }
        if (Array.isArray(review.candidates)) {
            return review.candidates
        }
        if (review.candidates.candidates && Array.isArray(review.candidates.candidates)) {
            return review.candidates.candidates
        }
        return []
    }

    function idsLabel(ids) {
        if (!ids) {
            return ""
        }
        var parts = []
        if (ids.imdb) parts.push("IMDb " + ids.imdb)
        if (ids.tmdb) parts.push("TMDB " + ids.tmdb)
        if (ids.tvdb_series || ids.tvdb) parts.push("TVDB " + (ids.tvdb_series || ids.tvdb))
        if (ids.tvdb_movie) parts.push("TVDB Movie " + ids.tvdb_movie)
        if (ids.anilist) parts.push("AniList " + ids.anilist)
        return parts.join(" • ")
    }

    function externalIdsFromCandidate(candidate) {
        if (!candidate) {
            return {}
        }
        var ids = candidate.ids || candidate.external_ids || candidate.externalIds || {}
        var result = {}
        if (ids.imdb) result.imdb = ids.imdb
        if (ids.tmdb) result.tmdb = ids.tmdb
        if (ids.tvdb) result.tvdb = ids.tvdb
        if (ids.tvdb_series) result.tvdb_series = ids.tvdb_series
        if (ids.tvdb_movie) result.tvdb_movie = ids.tvdb_movie
        if (ids.anilist) result.anilist = ids.anilist
        if (!result.imdb && candidate.imdb) result.imdb = candidate.imdb
        if (!result.anilist && candidate.anilist) result.anilist = candidate.anilist
        return result
    }

    function candidateTitle(candidate) {
        if (!candidate) {
            return ""
        }
        var title = candidate.title || candidate.name || ""
        if (candidate.year) {
            title += " (" + candidate.year + ")"
        }
        return title
    }

    function apply(candidate) {
        if (applying.busy || activeReviewId === "") {
            return
        }
        var reviewId = activeReviewId
        var ids = externalIdsFromCandidate(candidate)
        var type = kind
        reviewStatusText = ""
        applyingReviewId = reviewId
        applying.run(function() { apiClient.applyReviewMatch(reviewId, type, ids, "") })
    }

    Connections {
        target: apiClient
        function onReviewDetailReceived(detail) {
            if (detail && String(detail.id) === root.activeReviewId) {
                root.activeReview = detail
                root.detailFailure = ""
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.detailTicket === 0 || ticket !== root.detailTicket) {
                return
            }
            root.detailTicket = 0
            if (!ok && !(result && result.cancelled === true) && root.activeReview === null) {
                var why = Plain.reason(Plain.firstMessage(result))
                root.detailFailure = why === "" ? "Could not load the matches." : "Could not load the matches. " + why
            }
        }
    }

    // ---- the classic dialog, as it was ----

    modal: true
    x: parent ? (parent.width - width) / 2 : 0
    y: parent ? Math.max(Theme.spacingLarge, (parent.height - height) / 2) : 0
    width: parent ? Math.min(parent.width * 0.9, 720) : 720
    height: parent ? Math.min(parent.height * 0.9, 540) : 540
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle {
        color: Theme.backgroundCard
        radius: Theme.radiusLarge
        border.color: Theme.border
    }

    contentItem: Flickable {
        clip: true
        contentWidth: width
        contentHeight: dialogContent.implicitHeight + Theme.spacingLarge

        ColumnLayout {
            id: dialogContent
            width: parent.width
            spacing: Theme.spacingMedium
            anchors.margins: Theme.spacingLarge

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingSmall
                Label {
                    objectName: "fixMatchTitle"
                    text: "Fix Match"
                    color: Theme.textPrimary
                    font.pixelSize: 18
                    font.family: Theme.fontDisplay
                }
                Item { Layout.fillWidth: true }
                Button {
                    id: closeButton
                    objectName: "closeFixMatch"
                    text: "Close"
                    onClicked: root.close()
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: Theme.backgroundCardRaised
                        border.color: Theme.border
                    }
                    contentItem: Label {
                        text: closeButton.text
                        color: Theme.textPrimary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                radius: Theme.radiusMedium
                color: Theme.backgroundCardRaised
                border.color: Theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.spacingMedium
                    spacing: Theme.spacingSmall

                    Label {
                        text: "Current match"
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                    }

                    Label {
                        objectName: "currentMatch"
                        // Before the detail has come nothing is known about the match.
                        text: root.activeReview && root.activeReview.current_match
                              ? (root.activeReview.current_match.title + " (" + (root.activeReview.current_match.kind || "") + ")")
                              : (root.activeReview || root.activeReviewId === "" ? "Unmatched" : "")
                        color: Theme.textPrimary
                        font.pixelSize: 14
                        font.family: Theme.fontDisplay
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                radius: Theme.radiusMedium
                color: Theme.backgroundCardRaised
                border.color: Theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.spacingMedium
                    spacing: Theme.spacingSmall

                    Label {
                        text: "Candidates"
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                    }

                    Repeater {
                        objectName: "candidates"
                        model: root.normalizeCandidates(root.activeReview)
                        delegate: Rectangle {
                            objectName: "candidate:" + index
                            Layout.fillWidth: true
                            radius: Theme.radiusSmall
                            color: Theme.backgroundCard
                            border.color: Theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: Theme.spacingMedium
                                spacing: Theme.spacingMedium

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Label {
                                        objectName: "candidateTitle"
                                        text: root.candidateTitle(modelData)
                                        color: Theme.textPrimary
                                        font.pixelSize: 13
                                        font.family: Theme.fontBody
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        objectName: "candidateIds"
                                        text: root.idsLabel(modelData.ids || modelData.external_ids || modelData.externalIds || modelData)
                                        color: Theme.textMuted
                                        font.pixelSize: 11
                                        font.family: Theme.fontBody
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        objectName: "candidateSource"
                                        text: modelData.provider ? ("Source: " + modelData.provider) : ""
                                        color: Theme.textMuted
                                        font.pixelSize: 10
                                        font.family: Theme.fontBody
                                        visible: text !== ""
                                    }
                                }

                                Button {
                                    id: applyButton
                                    objectName: "applyMatch"
                                    text: "Apply"
                                    enabled: !root.applying.busy && Object.keys(root.externalIdsFromCandidate(modelData)).length > 0
                                    onClicked: root.apply(modelData)
                                    background: Rectangle {
                                        radius: Theme.radiusSmall
                                        color: Theme.accent
                                    }
                                    contentItem: Label {
                                        text: applyButton.text
                                        color: Theme.textOnAccent
                                        font.pixelSize: 12
                                        font.family: Theme.fontBody
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                }
                            }
                        }
                    }

                    Label {
                        objectName: "noCandidates"
                        text: root.detailLoading ? "Loading the matches…" : "No candidates available."
                        color: Theme.textMuted
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        visible: root.detailFailure === ""
                                 && root.normalizeCandidates(root.activeReview).length === 0
                    }

                    RowLayout {
                        objectName: "detailFailure"
                        Layout.fillWidth: true
                        spacing: Theme.spacingSmall
                        visible: root.detailFailure !== ""

                        Label {
                            objectName: "detailFailureWords"
                            Layout.fillWidth: true
                            text: root.detailFailure
                            color: Theme.accentDanger
                            font.pixelSize: 12
                            font.family: Theme.fontBody
                            wrapMode: Text.Wrap
                        }

                        Button {
                            id: retryDetailButton
                            objectName: "retryDetail"
                            text: "Try again"
                            enabled: root.detailTicket === 0
                            onClicked: root.loadDetail()
                            background: Rectangle {
                                radius: Theme.radiusSmall
                                color: Theme.backgroundCardRaised
                                border.color: Theme.border
                            }
                            contentItem: Label {
                                text: retryDetailButton.text
                                color: Theme.textPrimary
                                font.pixelSize: 12
                                font.family: Theme.fontBody
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
            }

            InlineToast {
                objectName: "fixMatchMessage"
                text: root.reviewStatusText
                autoClear: false
                color: Theme.textSecondary
                font.pixelSize: 11
                font.family: Theme.fontBody
            }
        }
    }
}
