import QtQml
import QtCore

// The look an earlier version kept: true for the new look, false when the person had chosen the
// classic look, which has since been retired. This part reads it once, when it is complete, and
// says whether it found the classic look kept. It writes the kept value back as the new look only
// when the window calls frameBuilt(), once the frame that tells the person has been built, and at
// no other time: a frame that cannot be built leaves the kept value as it was, and the person is
// told at the next start whose frame is built.
QtObject {
    id: part

    // The settings file to read and write. Left unset, as the app leaves it, the app's own
    // settings are used; a test points it at a file of its own.
    property url location

    // True when this start found the classic look kept. It does not change once read, not even
    // after the new look has been written back.
    readonly property bool foundClassic: memo.foundClassic

    // The kept value. It is read through its typed property (in a settings file a bare read gives
    // the word "false", which a test for truth takes as true). With nothing kept, the settings
    // store their own default, the new look, by themselves.
    readonly property Settings kept: Settings {
        location: part.location
        category: "appearance"
        property bool glasshouse: true
    }

    // What this part found and did; not settings, so they are kept apart from them.
    readonly property QtObject memo: QtObject {
        property bool foundClassic: false
        property bool written: false
    }

    // Called by the window with the frame, once the frame is built and has been told that the
    // classic look has been retired. Writes the kept value back as the new look, so the next start
    // says nothing; written and stored in the file at once, not left for the settings to store a
    // moment later. Does nothing when the classic look was not kept, when it has already been
    // written, or when there is no frame or the frame has not been told, as the person would not
    // have been told either.
    function frameBuilt(frame) {
        if (!memo.foundClassic || memo.written) {
            return
        }
        if (!frame || frame.lookRetired !== true) {
            return
        }
        memo.written = true
        kept.setValue("glasshouse", true)
        kept.sync()
    }

    // Said once, when this part is complete and foundClassic holds what it found.
    signal ready()

    // Read only: nothing is written here.
    Component.onCompleted: {
        if (!kept.glasshouse) {
            memo.foundClassic = true
        }
        ready()
    }
}
