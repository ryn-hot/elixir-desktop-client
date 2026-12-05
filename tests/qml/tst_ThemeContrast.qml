import QtQuick
import QtTest
import Elixir 1.0

// The contrast of the classic colours against the classic background: the first window and the
// page for fixing problems still use them. It lived in a test of a retired page, so it lives alone
// here for as long as those colours are used.
TestCase {
    name: "ThemeContrast"

    function test_theme_meets_normal_text_contrast() {
        function linear(channel) {
            return channel <= 0.03928 ? channel / 12.92
                                      : Math.pow((channel + 0.055) / 1.055, 2.4)
        }
        function luminance(color) {
            return 0.2126 * linear(color.r) + 0.7152 * linear(color.g)
                   + 0.0722 * linear(color.b)
        }
        function contrast(a, b) {
            var high = Math.max(luminance(a), luminance(b))
            var low = Math.min(luminance(a), luminance(b))
            return (high + 0.05) / (low + 0.05)
        }
        verify(contrast(Theme.textPrimary, Theme.appBg) >= 4.5)
        verify(contrast(Theme.textSecondary, Theme.appBg) >= 4.5)
        verify(contrast(Theme.textMuted, Theme.appBg) >= 4.5)
    }
}
