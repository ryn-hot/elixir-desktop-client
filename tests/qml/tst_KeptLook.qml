import QtQuick
import QtCore
import QtTest

// The part of the first window that reads the look an earlier version kept, and writes it back
// as the new look. Each test points it at a settings file of its own in the temporary folder,
// never at the app's own settings. The promise held here: the kept value is written back only
// once the window says the frame is built, and nothing is written at any other time, so a person
// who still had the classic look kept is told at the next start whose frame is built.
TestCase {
    id: testCase
    name: "KeptLook"

    property var made: []
    property int files: 0

    // A settings file in the temporary folder, new for each test.
    function newFile() {
        files += 1
        return StandardPaths.writableLocation(StandardPaths.TempLocation)
                + "/kept-look-" + Date.now() + "-" + files + ".ini"
    }

    // A frame as the window hands it over once built: told, or not yet told, that the classic
    // look has been retired.
    Component {
        id: frameMaker
        QtObject { property bool lookRetired: false }
    }

    function builtFrame(told) {
        var frame = frameMaker.createObject(testCase, { lookRetired: told })
        made.push(frame)
        return frame
    }

    Component {
        id: settingsAt
        Settings { category: "appearance" }
    }

    // Writes "glasshouse" in the file's [appearance] group and stores it at once.
    function keep(location, value) {
        var writer = settingsAt.createObject(testCase, { location: location })
        writer.setValue("glasshouse", value)
        writer.sync()
        writer.destroy()
    }

    // What the file keeps for the look, as text: "false", "true", or "(nothing)".
    function keptIn(location) {
        var reader = settingsAt.createObject(testCase, { location: location })
        reader.sync()
        var value = reader.value("glasshouse", "(nothing)")
        reader.destroy()
        return String(value)
    }

    function makePart(location) {
        var component = Qt.createComponent("qrc:/qml/KeptLook.qml")
        compare(component.status, Component.Ready, component.errorString())
        var part = component.createObject(testCase, { location: location })
        verify(part !== null, "the part could not be made")
        made.push(part)
        return part
    }

    function cleanup() {
        for (var i = 0; i < made.length; ++i) {
            if (made[i])
                made[i].destroy()
        }
        made = []
        wait(0)
    }

    // A file that says the classic look: the part reports it, and writes nothing while the
    // frame is not built, not even after the half second in which settings store what they hold.
    function test_a_kept_classic_look_is_reported_and_nothing_is_written_before_the_frame() {
        var location = newFile()
        keep(location, false)
        compare(keptIn(location), "false")
        var part = makePart(location)
        verify(part.foundClassic, "the part did not report the kept classic look")
        wait(1000)
        compare(keptIn(location), "false",
                "the kept value was written before the frame was built")
        verify(part.foundClassic)
    }

    // Told that the frame is built, it writes the new look into the file at once; told again,
    // it does no harm.
    function test_told_the_frame_is_built_it_writes_the_new_look_at_once() {
        var location = newFile()
        keep(location, false)
        var part = makePart(location)
        verify(part.foundClassic)
        var frame = builtFrame(true)
        part.frameBuilt(frame)
        compare(keptIn(location), "true",
                "the new look was not in the file straight after the frame was built")
        part.frameBuilt(frame)
        compare(keptIn(location), "true")
        verify(part.foundClassic, "what this start found must not change once written")
        wait(700)
        compare(keptIn(location), "true")
    }

    // Never told that the frame is built (it could not be built): the file still says the
    // classic look once the part is gone.
    function test_never_told_it_writes_nothing_even_when_it_is_destroyed() {
        var location = newFile()
        keep(location, false)
        var part = makePart(location)
        verify(part.foundClassic)
        wait(700)
        part.destroy()
        made = []
        wait(50)
        compare(keptIn(location), "false",
                "the kept value was written although the frame was never built")
    }

    // Told before there is a frame, or before the frame has been told that the classic look has
    // been retired, it writes nothing: the person would not have been told, and the next start
    // must tell them.
    function test_told_without_a_frame_that_has_said_so_it_writes_nothing() {
        var location = newFile()
        keep(location, false)
        var part = makePart(location)
        verify(part.foundClassic)
        part.frameBuilt(null)
        part.frameBuilt(undefined)
        part.frameBuilt(builtFrame(false))
        compare(keptIn(location), "false",
                "the kept value was written although no frame had told the person")
        part.frameBuilt(builtFrame(true))
        compare(keptIn(location), "true")
    }

    // A file that says the new look: nothing to report, and being told changes nothing.
    function test_a_kept_new_look_is_not_reported_and_stays() {
        var location = newFile()
        keep(location, true)
        var part = makePart(location)
        verify(!part.foundClassic)
        part.frameBuilt(builtFrame(true))
        compare(keptIn(location), "true")
        verify(!part.foundClassic)
    }

    // No file at all: nothing to report, and nothing kept but the new look.
    function test_nothing_kept_is_not_reported() {
        var location = newFile()
        compare(keptIn(location), "(nothing)")
        var part = makePart(location)
        verify(!part.foundClassic)
        part.frameBuilt(builtFrame(true))
        verify(!part.foundClassic)
        var kept = keptIn(location)
        verify(kept === "(nothing)" || kept === "true", kept)
    }
}
