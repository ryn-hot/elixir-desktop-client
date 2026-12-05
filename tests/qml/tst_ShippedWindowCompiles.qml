import QtQuick
import QtTest

// The shipped first window, its frame and the page for fixing problems, compiled from the app's
// own resources. The window loads its frame by name, so a file left out of the resources or a
// fault in one of them shows only here, before the app is started.
TestCase {
    name: "ShippedWindowCompiles"

    function test_the_shipped_window_frame_and_fault_page_compile_from_the_resources() {
        for (var url of ["qrc:/qml/main.qml",
                         "qrc:/qml/KeptLook.qml",
                         "qrc:/qml/glasshouse/Frame.qml",
                         "qrc:/qml/views/AdvancedExtensionsView.qml"]) {
            var c = Qt.createComponent(url)
            compare(c.status, Component.Ready, url + ": " + c.errorString())
        }
    }
}
