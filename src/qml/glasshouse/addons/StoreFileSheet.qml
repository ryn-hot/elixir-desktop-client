import QtQuick
import ".."

// "Install from a developer's file": a sheet over the add-on store's page. The person pastes the
// file a developer gave them; "Check it" has the server check its signature and shows what it is,
// with who made it, whether it is a test version, whether anyone watches it for safety problems,
// and the server's own warning. "Install" hands the checked file to the frame's install sheet.
//
// Every outcome is said beside the box: nothing pasted, too long, not a developer's file, the
// check's failure, its answer that could not be read, a check that has run out. While the check
// is out its button is busy, and Escape and the x wait, so the answer is not lost; after ten
// seconds a line says that it can take a while.
//
// The page's store does the work (store.checkFile, fileEdited, dropFile) and holds the state
// (fileState, fileWords, filePreview, fileSlow). Closing in any way but "Install" lets go of the
// checked file; every close empties the box.
//
//   installAsked()     "Install" was pressed: the sheet has closed, the check is still held by the
//                      client, and the page hands it to the install (the store then forgets it)
Sheet {
    id: root

    // The words: the page's StoreText. Read through say(), which gives "" while there are none.
    property var text: null
    function say(name) {
        return text !== null && text !== undefined && text[name] !== undefined ? String(text[name]) : ""
    }
    // The page's store.
    property var store: null
    signal installAsked()

    readonly property string fileState: store !== null && store !== undefined ? String(store.fileState) : ""
    readonly property bool checking: fileState === "checking" || fileState === "waiting"
    readonly property var preview: fileState === "shown" && store ? store.filePreview : ({})
    readonly property string problem: fileState === "failed" && store ? String(store.fileWords || "")
                                    : fileState === "expired" ? say("fileExpiredWords") : ""

    // "Install" closes the sheet without letting go of the check.
    property bool installing: false
    // The box is being emptied by the sheet itself: that is no edit of the person's.
    property bool emptying: false
    function empty() {
        emptying = true
        box.text = ""
        emptying = false
    }

    title: say("fileTitle")
    busy: checking
    onAboutToHide: {
        if (!installing && store) {
            store.dropFile()
        }
        installing = false
        empty()
    }

    Column {
        width: root.innerWidth
        spacing: 12
        Txt {
            objectName: "storeFileIntro"
            width: root.innerWidth
            text: root.say("fileIntro")
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
        }
        TextBox {
            id: box
            objectName: "storeFileBox"
            width: root.innerWidth
            label: root.say("fileBoxLabel")
            placeholder: root.say("filePlaceholder")
            boxH: 160
            error: root.problem
            onEdited: if (!root.emptying && root.store) root.store.fileEdited()
        }
        Row {
            spacing: 8
            Btn {
                objectName: "storeFileCheck"
                text: root.say("fileCheckWords")
                busy: root.checking
                onClicked: if (root.store) root.store.checkFile(box.text)
            }
            Btn {
                objectName: "storeFileClear"
                variant: "quiet"
                text: root.say("fileClearWords")
                enabled: !root.checking
                onClicked: {
                    root.empty()
                    if (root.store) root.store.dropFile()
                }
            }
        }
        Txt {
            objectName: "storeFileSlowLine"
            visible: root.store !== null && root.store.fileSlow === true
            width: root.innerWidth
            text: root.say("fileSlowWords")
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        }
        // What was checked.
        Group {
            objectName: "storeFilePreview"
            visible: root.fileState === "shown"
            width: root.innerWidth
            Item {
                width: parent.width
                height: facts.implicitHeight + 32
                Column {
                    id: facts
                    x: 16; y: 16; width: parent.width - 32
                    spacing: 6
                    Txt {
                        objectName: "storeFilePreviewTitle"
                        width: parent.width
                        text: root.text && root.fileState === "shown" ? root.text.filePreviewTitle(root.preview) : ""
                        font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                    }
                    Txt {
                        objectName: "storeFilePreviewBy"
                        visible: text !== ""
                        width: parent.width
                        text: root.text && root.fileState === "shown" ? root.text.byWords(root.preview.publisher) : ""
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                    }
                    Txt {
                        objectName: "storeFilePreviewSigned"
                        width: parent.width
                        text: root.say("fileSignedWords")
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    Txt {
                        objectName: "storeFilePreviewTest"
                        visible: root.preview.stable === false
                        width: parent.width
                        text: root.say("fileTestVersionWords")
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    Txt {
                        objectName: "storeFilePreviewNotWatched"
                        visible: root.preview.security_tracked === false
                        width: parent.width
                        text: root.say("fileNotWatchedWords")
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    // The server's own warning, as it sent it.
                    Txt {
                        objectName: "storeFilePreviewWarningLabel"
                        visible: String(root.preview.warning || "") !== ""
                        topPadding: 4
                        text: root.say("serverSaysLabel")
                        font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
                    }
                    Txt {
                        objectName: "storeFilePreviewWarning"
                        visible: text !== ""
                        width: parent.width
                        text: String(root.preview.warning || "")
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                    }
                }
            }
        }
    }

    footer: [
        Btn {
            objectName: "storeFileCancel"
            text: root.text ? String(root.text.addons.cancelWords) : ""
            enabled: !root.checking
            onClicked: root.close()
        },
        Btn {
            objectName: "storeFileInstall"
            variant: "primary"
            text: root.say("fileInstallWords")
            enabled: root.fileState === "shown"
            onClicked: {
                root.installing = true
                // The install's sheet opens over the page: the link behind its shade must not get
                // the keyboard back when this one has closed.
                root.cameFrom = null
                root.close()
                root.installAsked()
            }
        }
    ]
}
