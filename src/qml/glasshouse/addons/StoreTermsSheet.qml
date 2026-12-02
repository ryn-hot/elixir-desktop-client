import QtQuick
import ".."

// The sheet that asks before something of the add-on store is turned on: the safe connection
// (Cloudflare's terms, with their two pages), helping run the store for others, and paid support
// (each with the server's own agreement, shown in full as the server sends it). Opened read-only
// from "What this means" it offers only "Close".
//
// It sends nothing itself. "Agree…" closes the sheet and says `agreed()`; whoever opened it then
// sends the change under the pressed control's own request. Cancel, Escape and the x close it and
// nothing happens.
//
//     sheet.offer({ use: "help", readOnly: false, serverText: store.agreement.text })
Sheet {
    id: root
    objectName: "storeTermsSheet"
    width: 560

    property string use: ""                 // vpn | help | paid
    property bool readOnly: false
    property string serverText: ""          // the server's own words (not used for vpn)
    property var words: ownWords            // a StoreText
    property string agreeWords: ""          // the first start's own button words, in place of Settings'
    signal agreed()

    StoreText { id: ownWords }

    readonly property var look: words.termsSheet(use, serverText)
    title: look.title

    function offer(config) {
        var c = config || ({})
        use = String(c.use || "")
        readOnly = c.readOnly === true
        serverText = String(c.serverText || "")
        agreeWords = String(c.agreeWords || "")
        open()
    }
    function agree() {
        close()
        agreed()
    }

    Column {
        width: root.innerWidth
        spacing: 14
        Txt {
            objectName: "storeTermsLine"
            width: parent.width
            text: root.look.line
            font.pixelSize: Tokens.fsBody; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        SectionHeader { width: parent.width; small: true; title: root.look.heading }
        Txt {
            objectName: "storeTermsBody"
            width: parent.width
            text: root.look.body
            textFormat: Text.PlainText
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Row {
            visible: root.look.links.length > 0
            spacing: 10
            Repeater {
                model: root.look.links
                Btn {
                    required property var modelData
                    required property int index
                    objectName: "storeTermsLink:" + index
                    variant: "quiet"
                    icon: "arrow-right"
                    text: String(modelData.words)
                    onClicked: Qt.openUrlExternally(String(modelData.address))
                }
            }
        }
        Item { width: 1; height: 2 }
    }

    footer: [
        Btn {
            objectName: "storeTermsCancel"
            text: root.readOnly ? root.look.close : root.words.addons.cancelWords
            variant: "secondary"
            onClicked: root.close()
        },
        Btn {
            objectName: "storeTermsAgree"
            visible: !root.readOnly
            variant: "primary"
            text: root.agreeWords !== "" ? root.agreeWords : root.look.agree
            onClicked: root.agree()
        }
    ]
}
