import AppKit
import Combine
import MonitchCore
import MonitchDDC
import SwiftUI

@main
@MainActor
struct MonitchApplication {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = DisplayStore(backend: NativeDisplayBackend())
    private let hotKeys = GlobalHotKeys()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var hotKeyObserver: AnyCancellable?
    private var keyDownMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "Monitch")
        item.button?.toolTip = "Display input switch"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
        installApplicationMenu()
        refreshHotKeys()

        let bindingChanges = Publishers.CombineLatest(store.$shortcutBindings, store.$shortcutCombinations)
        hotKeyObserver = Publishers.CombineLatest3(
            bindingChanges, store.$targetDisplayID, store.$recordingShortcutNumber
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _, _, recordingNumber in
            guard let self else { return }
            if recordingNumber == nil {
                self.refreshHotKeys()
                self.removeKeyDownMonitor()
            } else {
                self.hotKeys.unregister()
                self.installKeyDownMonitor()
            }
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(displayConfigurationChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displayConfigurationChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displayConfigurationChanged),
            name: NSWorkspace.screensDidWakeNotification, object: nil)
        store.start()
    }

    private func installApplicationMenu() {
        let applicationMenu = NSMenu(title: "Monitch")
        addAction("Settings…", action: #selector(showSettings), to: applicationMenu)
            .keyEquivalent = ","
        addAction("Close Settings", action: #selector(closeSettings), to: applicationMenu)
            .keyEquivalent = "w"
        addAction("Quit Monitch", action: #selector(quit), to: applicationMenu)
            .keyEquivalent = "q"

        let applicationMenuItem = NSMenuItem()
        applicationMenuItem.submenu = applicationMenu
        let mainMenu = NSMenu()
        mainMenu.addItem(applicationMenuItem)
        NSApplication.shared.mainMenu = mainMenu
    }

    private func refreshHotKeys() {
        store.shortcutStatus = hotKeys.register(activeHotKeys: store.activeShortcutCombinations) {
            [weak self] number in
            self?.store.performShortcut(number)
        }
    }

    private func installKeyDownMonitor() {
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.store.handleRecordedShortcut(event) else { return event }
            return nil
        }
    }

    private func removeKeyDownMonitor() {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
        }
        keyDownMonitor = nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
        hotKeys.unregister()
        hotKeyObserver?.cancel()
        removeKeyDownMonitor()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if store.displays.isEmpty {
            addInformation(store.isRefreshing ? "Scanning displays…" : "No external displays found", to: menu)
        } else {
            for display in store.displays {
                let parent = NSMenuItem(title: display.name, action: nil, keyEquivalent: "")
                let submenu = NSMenu()
                submenu.autoenablesItems = false
                if display.status == .unsupported {
                    addInformation("DDC input switching is not supported", to: submenu)
                } else {
                    let ports = store.ports(for: display)
                    if ports.isEmpty {
                        addInformation("No inputs configured", to: submenu)
                    } else {
                        for port in ports {
                            let item = NSMenuItem(
                                title: port.name,
                                action: #selector(selectInput(_:)),
                                keyEquivalent: "")
                            item.target = self
                            item.representedObject = InputSelection(displayID: display.id, code: port.code)
                            item.state =
                                display.status == .ready && display.selectedInput == port.code ? .on : .off
                            item.isEnabled = store.canSelect(display)
                            submenu.addItem(item)
                        }
                    }
                }
                parent.submenu = submenu
                menu.addItem(parent)
            }
        }
        menu.addItem(.separator())
        addShortcutActions(to: menu)
        menu.addItem(.separator())
        addAction("Settings…", action: #selector(showSettings), to: menu)
        addAction("Quit Monitch", action: #selector(quit), to: menu)
    }

    @objc private func displayConfigurationChanged() { store.refresh() }

    @objc private func selectInput(_ sender: NSMenuItem) {
        guard let selection = sender.representedObject as? InputSelection else { return }
        store.select(displayID: selection.displayID, code: selection.code)
    }

    @objc private func invokeShortcut(_ sender: NSMenuItem) {
        guard let number = sender.representedObject as? NSNumber else { return }
        store.performShortcut(number.uint32Value)
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 600, height: 580),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.title = "Monitch Settings"
            window.backgroundColor = NSColor.windowBackgroundColor
            window.isMovableByWindowBackground = true
            window.contentViewController = NSHostingController(
                rootView: SettingsView(store: store).frame(width: 600, height: 580)
            )
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func closeSettings() {
        settingsWindow?.performClose(nil)
    }

    @objc private func quit() { NSApplication.shared.terminate(nil) }

    private func addShortcutActions(to menu: NSMenu) {
        let numbers: [UInt32] = [1, 2, 0]
        for number in numbers {
            let actionTitle =
                number == 0 ? "Rotate input" : store.shortcutActionTitle(for: number)
            guard let combination = store.shortcutCombination(for: number) else { continue }
            let title =
                combination.menuKeyEquivalent == nil
                ? "\(actionTitle) (\(combination.displayText))" : actionTitle
            let item = NSMenuItem(
                title: title,
                action: #selector(invokeShortcut(_:)),
                keyEquivalent: combination.menuKeyEquivalent ?? ""
            )
            item.keyEquivalentModifierMask = combination.menuModifierMask
            item.target = self
            item.representedObject = NSNumber(value: number)
            item.isEnabled = store.canPerformShortcut(number)
            menu.addItem(item)
        }
    }

    private func addInformation(_ title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    @discardableResult
    private func addAction(_ title: String, action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

}

private struct InputSelection {
    let displayID: String
    let code: UInt16
}
