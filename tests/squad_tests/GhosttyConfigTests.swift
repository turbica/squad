import XCTest
@testable import SquadCore

final class GhosttyConfigTests: XCTestCase {
    func testParseAndRoundTripGhosttyConfig() {
        let input = """
        # User Ghostty config
        theme = dark:Tokyo Night,light:Catppuccin Latte
        font-family = "JetBrainsMono Nerd Font"
        font-size = 15
        font-thicken = true
        background-opacity = 0.92
        background-blur-radius = 24
        cursor-style = bar
        cursor-style-blink = false
        scrollback-limit = 25000
        working-directory = ~/Develop/repositories
        window-padding-x = 12
        window-padding-y = 8
        keybind = clear
        keybind = super+t=new_tab
        keybind = cmd+shift+d=new_split:down
        keybind = opt+ctrl+n=launch_subscription:2
        """

        let parsed = GhosttyConfigParser.parse(input)
        XCTAssertEqual(parsed.themeExpression, "dark:Tokyo Night,light:Catppuccin Latte")
        XCTAssertEqual(parsed.fontFamily, "JetBrainsMono Nerd Font")
        XCTAssertEqual(parsed.fontSize, 15)
        XCTAssertTrue(parsed.fontThicken)
        XCTAssertEqual(parsed.backgroundOpacity, 0.92, accuracy: 0.001)
        XCTAssertEqual(parsed.backgroundBlurRadius, 24)
        XCTAssertEqual(parsed.cursorStyle, .bar)
        XCTAssertFalse(parsed.cursorStyleBlink)
        XCTAssertEqual(parsed.scrollbackLimit, 25_000)
        XCTAssertEqual(parsed.workingDirectory, "~/Develop/repositories")
        XCTAssertEqual(parsed.windowPaddingX, 12)
        XCTAssertEqual(parsed.windowPaddingY, 8)
        XCTAssertEqual(parsed.keybinds.count, 3)

        let themes = parsed.parsedDarkAndLightThemes()
        XCTAssertEqual(themes.dark, "Tokyo Night")
        XCTAssertEqual(themes.light, "Catppuccin Latte")
        XCTAssertNil(themes.single)

        // Round-trip serialization
        let serialized = GhosttyConfigParser.serialize(parsed)
        let reparsed = GhosttyConfigParser.parse(serialized)
        XCTAssertEqual(reparsed.fontFamily, parsed.fontFamily)
        XCTAssertEqual(reparsed.fontSize, parsed.fontSize)
        XCTAssertEqual(reparsed.cursorStyle, parsed.cursorStyle)
        XCTAssertEqual(reparsed.keybinds.map(\.action), parsed.keybinds.map(\.action))
        XCTAssertEqual(reparsed.keybinds.map(\.trigger), parsed.keybinds.map(\.trigger))
    }

    func testModifierAliasesAndMatching() {
        let cmdTrigger = KeyTrigger.parse("command+shift+d")
        let superTrigger = KeyTrigger.parse("super+shift+d")
        XCTAssertNotNil(cmdTrigger)
        XCTAssertEqual(cmdTrigger, superTrigger)

        let rule = KeybindingRule(trigger: cmdTrigger!, action: .newSplitDown)
        let matched = KeybindEngine.match(modifiers: [.super, .shift], key: "D", rules: [rule])
        XCTAssertEqual(matched, .newSplitDown)

        XCTAssertEqual(KeybindAction.parse("toggle_fullscreen_terminal"), .toggleFullscreenTerminal)
        XCTAssertEqual(KeybindAction.parse("toggle_pane_zoom"), .togglePaneZoom)
        XCTAssertEqual(
            KeybindEngine.match(modifiers: [.super, .shift], key: "f", rules: KeybindEngine.defaultRules),
            .toggleFullscreenTerminal
        )
        XCTAssertEqual(
            KeybindEngine.match(modifiers: [.super, .shift], key: "enter", rules: KeybindEngine.defaultRules),
            .togglePaneZoom
        )
    }

    func testThemeResolutionForLightAndDarkModes() {
        let dark = ThemeRegistry.resolveTheme(
            name: "Dracula",
            appearanceMode: .auto,
            darkThemeName: "Tokyo Night",
            lightThemeName: "Solarized Light",
            systemIsDark: true
        )
        XCTAssertEqual(dark.name, "Tokyo Night")
        XCTAssertTrue(dark.isDark)

        let light = ThemeRegistry.resolveTheme(
            name: "Dracula",
            appearanceMode: .auto,
            darkThemeName: "Tokyo Night",
            lightThemeName: "Solarized Light",
            systemIsDark: false
        )
        XCTAssertEqual(light.name, "Solarized Light")
        XCTAssertFalse(light.isDark)
    }

    func testParseCustomGhosttyThemeFile() {
        let themeContent = """
        background = #11121D
        foreground = #E2E8F0
        cursor-color = #38BDF8
        palette = 0=#1E293B
        palette = 1=#F87171
        palette = 4=#60A5FA
        """
        let parsed = ThemeRegistry.parseGhosttyThemeFile(name: "Midnight", content: themeContent)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.background, "#11121D")
        XCTAssertEqual(parsed?.foreground, "#E2E8F0")
        XCTAssertEqual(parsed?.palette[1], "#F87171")
        XCTAssertTrue(parsed?.isDark ?? false)
    }
}
