import QtQuick
import ".."

// One allowed address of "Allowed addresses": the address as it was typed (it has no spaces, so
// it wraps anywhere), a line saying its kind, where it is and what the server may do with it,
// and "Edit…" and "Remove…". "Edit…" opens the address sheet on this address; "Remove…" asks the
// page's question first, since people watching the add-on are stopped, and then asks the store.
// A refusal of a removal is the row's note, with the server's own code in a closed fold under it.
//
//     LiveSetupAddressRow {
//         store: store; page: page; sheet: addressSheet
//         ruleId: model.ruleId; title: model.title; line: model.line; busy: model.busy
//         note: model.note; noteTone: model.noteTone; noteCode: model.noteCode; noteSaid: model.noteSaid
//     }
//
// Two more parts of the group live here:
//   AddonChoice   the choice of the add-on whose addresses are shown, first in the card; drawn
//                 only with two or more add-ons
//   AddFoot       "Add an address…" at the card's foot, which opens the sheet on a fresh draft
LiveSetupRow {
    id: root
    property var store: null
    property var page: null
    property var sheet: null             // the page's LiveSetupAddressSheet
    property string ruleId: ""
    property string noteCode: ""
    property string noteSaid: ""

    objectName: "liveSetupAddress:" + ruleId
    words: store !== null ? store.words : null
    noteFold: words ? words.failureFold(noteCode, noteSaid) : []

    function edit() {
        if (sheet !== null) {
            sheet.openFor(ruleId)
        }
    }
    function remove() {
        if (store === null || page === null || typeof page.confirm !== "function") {
            return
        }
        var q = words.question("removeAddress", { addonName: store.addressAddonName })
        var id = ruleId
        var at = store
        q.accepted = function() { at.removeAddress(id) }
        page.confirm(q)
    }

    Btn {
        objectName: "liveSetupEdit"
        variant: "secondary"
        text: root.words ? root.words.edit : ""
        // Its own change is out: the busy mark on "Remove…" says so.
        enabled: !root.busy
        onClicked: root.edit()
    }
    Btn {
        objectName: "liveSetupRemove"
        variant: "secondary"
        text: root.words ? root.words.remove : ""
        busy: root.busy
        onClicked: root.remove()
    }

    // The choice of the add-on whose addresses are shown, in a row of its own, 52 tall.
    component AddonChoice: Item {
        id: choice
        property var store: null
        readonly property var choices: store !== null ? store.addonChoices : []
        // The add-ons are offered only while the group may be read: a refused group has none.
        readonly property bool wanted: store !== null && choices.length >= 2
                                       && ["shown", "empty", "failed"].indexOf(store.addressesState) >= 0
        visible: wanted
        width: 744
        height: wanted ? 52 : 0
        Txt {
            id: choiceLabel
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: choice.store !== null ? choice.store.words.addonLabel : ""
            font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
        }
        Select {
            objectName: "liveSetupAddressAddon"
            x: choiceLabel.x + choiceLabel.width + 12
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(240, Math.max(84, choice.width - x - 18))
            options: choice.choices
            value: choice.store !== null ? choice.store.addressAddon : ""
            label: choice.store !== null ? choice.store.words.addonLabel : ""
            menuEdge: "left"
            keyboardBack: true
            onPicked: function(value) { choice.store.chooseAddressAddon(value) }
        }
        Rectangle {
            x: 18; width: parent.width - 36; height: 1
            anchors.bottom: parent.bottom
            color: Tokens.hairline
        }
    }

    // "Add an address…", 52 tall, at the card's foot. Not offered under a group the server refused
    // this person, where the press could only be refused again, nor while no add-on brings Live
    // TV, where an address could be for nothing.
    component AddFoot: Item {
        id: foot
        property var store: null
        property var sheet: null
        readonly property bool wanted: store !== null && store.addressesState !== "notAllowed" && !store.addressesNoAddon
        visible: wanted
        width: 744
        height: wanted ? 52 : 0
        Btn {
            objectName: "liveSetupAddAddress"
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            variant: "quiet"
            icon: "plus"
            text: foot.store !== null ? foot.store.words.addAddress : ""
            onClicked: if (foot.sheet !== null) foot.sheet.openFor("")
        }
    }
}
