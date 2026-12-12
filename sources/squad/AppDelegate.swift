import Foundation
import AppKit
import UserNotifications
import SquadCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var viewModel: WorkspaceViewModel?
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if WorkspaceViewModel.canUseUserNotifications {
            let center = UNUserNotificationCenter.current()
            center.delegate = self
            center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        }

        installKeybindMonitor()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        if let vm = viewModel {
            vm.stopAllRunners()
            let session = PersistedSession(tabs: vm.tabs, selectedTabID: vm.selectedTabID)
            try? SessionStore.save(session)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let tabIDStr = userInfo["tabID"] as? String
        let paneIDStr = userInfo["paneID"] as? String

        Task { @MainActor in
            NSApp.activate(ignoringOtherApps: true)
            if let tabStr = tabIDStr, let tabID = UUID(uuidString: tabStr) {
                if let paneStr = paneIDStr, let paneID = UUID(uuidString: paneStr) {
                    self.viewModel?.focusPane(paneID, in: tabID)
                } else {
                    self.viewModel?.selectTab(tabID)
                }
            }
            completionHandler()
        }
    }

    // MARK: - Ghostty-compatible Keybind Monitor

    private func installKeybindMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let vm = self.viewModel else { return event }
            let mods = Self.extractModifiers(from: event.modifierFlags)

            // Allow Escape to dismiss Command Palette or Terminal Search
            if event.keyCode == 53 {
                if vm.isCommandPaletteOpen {
                    vm.isCommandPaletteOpen = false
                    return nil
                }
                if vm.isTerminalSearchOpen {
                    vm.isTerminalSearchOpen = false
                    return nil
                }
            }

            // Only intercept shortcuts that include Command (.super) or Ctrl+Shift to never hijack normal shell typing
            let shouldCheckKeybind = mods.contains(.super) || (mods.contains(.ctrl) && mods.contains(.shift))
            guard shouldCheckKeybind,
                  let keyToken = Self.extractKeyToken(from: event) else {
                return event
            }

            if let action = KeybindEngine.match(
                modifiers: mods,
                key: keyToken,
                rules: vm.settings.keybindings
            ) {
                if vm.perform(action: action) {
                    return nil
                }
            }
            return event
        }
    }

    static func extractModifiers(from flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.command) { result.insert(.super) }
        if flags.contains(.control) { result.insert(.ctrl) }
        if flags.contains(.option) { result.insert(.alt) }
        if flags.contains(.shift) { result.insert(.shift) }
        return result
    }

    static func extractKeyToken(from event: NSEvent) -> String? {
        switch event.keyCode {
        case 123: return "left"
        case 124: return "right"
        case 125: return "down"
        case 126: return "up"
        case 36: return "enter"
        case 48: return "tab"
        case 49: return "space"
        case 53: return "escape"
        case 43: return "comma"
        case 47: return "period"
        case 24: return "plus"
        case 27: return "minus"
        default:
            guard let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty else {
                return nil
            }
            if chars == "=" { return "plus" }
            return KeyTrigger.normalizeKey(chars)
        }
    }
}
