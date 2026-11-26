import QtQuick
import ".."

// "About this episode": what the row has no room for. The episode's name, its still, how long it
// runs and its whole description; for an episode that is not in the library, where it stands and
// what the server itself says about it. It only shows; its one button closes it.
//
//     infoSheet.showEpisode({ label: "S2 · E4  The Night Market", stillUrl: "", subWords: "48 min",
//                             description: "...", state: "missing", trailingWords: "Failed",
//                             message: "No safe release was found." })
Sheet {
    id: root
    objectName: "episodeInfoSheet"
    property string label: ""
    property url stillUrl
    property string subWords: ""
    property string description: ""
    property bool missing: false
    property string stateWords: ""
    property string message: ""

    function showEpisode(row) {
        var given = row || ({})
        label = String(given.label || given.title || "")
        stillUrl = String(given.stillUrl || "")
        subWords = String(given.subWords || "")
        description = String(given.description || "")
        missing = given.state === "missing"
        // The row says "Not in your library yet" when the server gives no state of its own.
        stateWords = missing ? (String(given.trailingWords || "") !== "" ? String(given.trailingWords) : "Not in your library yet") : ""
        message = missing ? String(given.message || "") : ""
        open()
    }

    title: label !== "" ? label : "About this episode"
    width: 520

    Item {
        width: root.innerWidth; height: 180
        Art {
            objectName: "episodeInfoStill"
            width: 320; height: 180
            radius: 10
            source: root.stillUrl; title: root.label; decodeWidth: 640
            opacity: root.missing ? 0.4 : 1
        }
    }
    Item { width: 1; height: 12 }
    Txt {
        objectName: "episodeInfoLength"
        visible: text !== ""
        width: root.innerWidth
        text: root.subWords
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
    }
    Item { width: 1; height: 8; visible: root.subWords !== "" }
    Txt {
        objectName: "episodeInfoDescription"
        width: root.innerWidth
        text: root.description !== "" ? root.description : "No description available."
        font.pixelSize: Tokens.fsBody; color: root.description !== "" ? Tokens.text : Tokens.text3
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
    }
    Item { width: 1; height: 12; visible: root.missing }
    Txt {
        objectName: "episodeInfoState"
        visible: root.missing
        width: root.innerWidth
        text: root.stateWords
        font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 4; visible: root.missing && root.message !== "" }
    Txt {
        objectName: "episodeInfoMessage"
        visible: root.missing && root.message !== ""
        width: root.innerWidth
        text: "The server says: " + root.message
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
    }
    Item { width: 1; height: 8 }

    footer: [
        Btn {
            objectName: "episodeInfoClose"
            text: "Close"
            onClicked: root.close()
        }
    ]
}
