/*
 *
 * AutoRaise Launcher
 *
 * Copyright (c) 2024 Stefan Post (sbmpost), Lothar Haeger
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import CoreServices
import Cocoa
import Foundation
import AppKit
import ServiceManagement

class URLButton: NSButton {
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }
}

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {

    // Settings
    var window: NSWindow!

    var delaySliderLabel: NSTextField!
    var focusDelaySliderLabel: NSTextField!
    var delaySlider: NSSlider!
    var focusDelaySlider: NSSlider!
    var enableWarpButton: NSButton!
    var enableCurserScalingButton: NSButton!
    var enableAltTaskSwitcherButton: NSButton!
    var warpOnlyAcrossScreensButton: NSButton!
    var enableOnLaunchButton: NSButton!
    var launchAtLoginButton: NSButton!
    var hideIconButton: NSButton!
    var shortcutView: MASShortcutView!
    var ignoreAppsEdit: NSTextField!
    var ignoreTitlesEdit: NSTextField!
    var stayFocusedBundleIdsEdit: NSTextField!
    var invertDisableKeyButton: NSButton!
    var disableKeyBox: NSComboBox!
    var requireMouseStopButton: NSButton!
    var requireMultipleScreensButton: NSButton!
    var requireScreenChangeButton: NSButton!
    var ignoreSpaceChangedButton: NSButton!
    var invertIgnoreAppsButton: NSButton!
    var mouseDeltaEdit: NSTextField!
    var pollMillisEdit: NSTextField!

    // About
    var aboutText: NSTextField!
    var homePage: URLButton!
    var autoRaisePage: URLButton!
    
    let appVersionString: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String
    let buildNumber: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as! String

    let appAbout =  "AutoRaise & Launcher\n" +
        "Version 5.8.0, 2026-12-09\n\n" +
        "©2026 Stefan Post, Lothar Haeger\n" +
        "Icons made by https://www.flaticon.com/authors/fr"

    let homePageUrl = "https://github.com/sbmpost/AutoRaise-UI"
    let autoRaiseUrl = "https://github.com/sbmpost/AutoRaise"

    let prefs = UserDefaults.standard

    var statusBar = NSStatusBar.system
    var menuBarItem : NSStatusItem = NSStatusItem()
    var enableSwitch: NSSwitch!
    var statusDot: NSView!
    var statusLabel: NSTextField!
    var accessibilityGroup: NSView!
    var panes: [NSToolbarItem.Identifier: NSView] = [:]
    var paneContainer: NSView!
    var accessibilityTimer: Timer?
    var wasTrusted = true
    var autoRaiseService: Process = Process()

    var autoRaiseDelay : NSInteger = 0
    var autoFocusDelay : NSInteger = 0
    var mouseDelta : NSInteger = 0
    var pollMillis : NSInteger = 0
    var enableWarp = NSControl.StateValue.off
    var enableCursorScaling = NSControl.StateValue.off
    var enableAltTaskSwitcher = NSControl.StateValue.off
    var warpOnlyAcrossScreens = NSControl.StateValue.off
    var enableOnLaunch = NSControl.StateValue.off
    var hideIcon = NSControl.StateValue.off
    var requireMouseStop = NSControl.StateValue.on
    var requireMultipleScreens = NSControl.StateValue.off
    var requireScreenChange = NSControl.StateValue.off
    var ignoreSpaceChanged = NSControl.StateValue.off
    var invertDisableKey = NSControl.StateValue.off
    var invertIgnoreApps = NSControl.StateValue.off
    var ignoreApps: String = ""
    var ignoreTitles: String = ""
    var stayFocusedBundleIds: String = ""
    var disableKey: String = "control"

    let icon = NSImage(named: "MenuIcon")
    let iconRunning = NSImage(named: "MenuIconRunning")

    override func awakeFromNib() {
        if window != nil { return }

        menuBarItem = statusBar.statusItem(withLength: NSStatusItem.variableLength)
        menuBarItem.button?.title = ""

        if let button = menuBarItem.button {
            button.action = #selector(menuBarItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.image = icon
        }

        buildPreferencesWindow()
    }

    func updateHotkey() { }

    @objc func toggleService() {
        if autoRaiseService.isRunning {
            self.stopService(self)
        } else {
            self.startService(self)
        }
    }

    // AutoRaise itself runs as a subprocess of this app and inherits its accessibility
    // trust, so asking here answers for the engine as well.
    func updateAccessibilityState() {
        let trusted = AXIsProcessTrusted()
        accessibilityGroup.isHidden = trusted
        enableSwitch.isEnabled = trusted

        // Nothing tells us when the permission is granted, so keep looking while it
        // is missing. AutoRaise has to start again to be able to use it.
        if trusted {
            accessibilityTimer?.invalidate()
            accessibilityTimer = nil
            if !wasTrusted && autoRaiseService.isRunning {
                stopService(self)
                startService(self)
            }
        } else if accessibilityTimer == nil {
            accessibilityTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                self.updateAccessibilityState()
            }
        }
        wasTrusted = trusted
        menuBarItem.button?.appearsDisabled = !trusted
        menuBarItem.button?.toolTip = trusted ? nil :
            "AutoRaise has no accessibility permission and can not raise or focus anything"
    }

    @objc func requestAccessibility(_ sender: AnyObject) {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        updateAccessibilityState()
    }

    @objc func menuBarItemClicked(_ sender: NSStatusBarButton) {
        updateAccessibilityState()
        let event = NSApp.currentEvent!
        if event.type == NSEvent.EventType.leftMouseUp {
            Preferences(self)
        } else if AXIsProcessTrusted() {
            toggleService()
        } else {
            requestAccessibility(self)
        }
    }

    @IBAction func enableOnLaunch(_ sender: NSButton) {
        enableOnLaunch = enableOnLaunchButton.state
        self.prefs.set(enableOnLaunch == NSControl.StateValue.on ? "1" : "0", forKey: "enableOnLaunch")
    }

    @IBAction func launchAtLogin(_ sender: NSButton) {
        guard #available(macOS 13.0, *) else {
            syncLaunchAtLoginButton()
            return
        }

        do {
            if sender.state == .on {
                if SMAppService.mainApp.status == .requiresApproval {
                    showLoginItemApproval()
                } else if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                    if SMAppService.mainApp.status == .requiresApproval {
                        showLoginItemApproval()
                    }
                }
            } else if SMAppService.mainApp.status != .notRegistered {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "Could not update the login item"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }

        syncLaunchAtLoginButton()
    }

    func syncLaunchAtLoginButton() {
        guard #available(macOS 13.0, *) else {
            launchAtLoginButton.state = .off
            launchAtLoginButton.isEnabled = false
            launchAtLoginButton.toolTip = "Requires macOS 13 or later"
            return
        }

        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginButton.state = .on
            launchAtLoginButton.toolTip = nil
        case .requiresApproval:
            launchAtLoginButton.state = .off
            launchAtLoginButton.toolTip = "Requires approval in System Settings > General > Login Items"
        case .notRegistered, .notFound:
            launchAtLoginButton.state = .off
            launchAtLoginButton.toolTip = nil
        @unknown default:
            launchAtLoginButton.state = .off
            launchAtLoginButton.toolTip = "Unknown login item status"
        }
    }

    @available(macOS 13.0, *)
    func showLoginItemApproval() {
        let alert = NSAlert()
        alert.messageText = "Approval required"
        alert.informativeText = "Allow AutoRaise under System Settings > General > Login Items to open it automatically when you log in."
        alert.addButton(withTitle: "Open Login Items")
        alert.addButton(withTitle: "Not Now")
        if alert.runModal() == .alertFirstButtonReturn {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    @IBAction func hideIcon(_ sender: NSButton) {
        hideIcon = hideIconButton.state
        menuBarItem.isVisible = hideIcon == NSControl.StateValue.off
        self.prefs.set(hideIcon == NSControl.StateValue.on ? "1" : "0",
            forKey: "hideIcon")
    }

    @IBAction func autoRaiseDelay(_ sender: Any) {
        autoRaiseDelay = delaySlider.integerValue
        if (autoRaiseDelay == 0) {
            delaySliderLabel.stringValue = "Window raise disabled"
        } else {
            delaySliderLabel.stringValue = "Delay window raise for " + String(
                pollMillis*(autoRaiseDelay/pollMillis - 1)) + " ms"
        }
        self.prefs.set(autoRaiseDelay, forKey: "autoRaiseDelay")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func autoFocusDelay(_ sender: Any) {
        autoFocusDelay = focusDelaySlider.integerValue
        if (autoFocusDelay == 0) {
            focusDelaySliderLabel.stringValue = "Window focus disabled"
        } else {
            focusDelaySliderLabel.stringValue = "Delay window focus for " + String(
                pollMillis*(autoFocusDelay/pollMillis - 1)) + " ms"
        }
        self.prefs.set(autoFocusDelay, forKey: "autoFocusDelay")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func mouseDelta(_ sender: Any) {
        mouseDelta = mouseDeltaEdit.integerValue
        if (mouseDelta < 0) {
            mouseDeltaEdit.integerValue = 0
            mouseDelta = mouseDeltaEdit.integerValue
        }
        self.prefs.set(mouseDelta, forKey: "mouseDelta")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func enableWarp(_ sender: NSButton) {
        enableWarp = enableWarpButton.state
        enableCurserScalingButton.isEnabled = (enableWarp == NSControl.StateValue.on)
        enableAltTaskSwitcherButton.isEnabled = (enableWarp == NSControl.StateValue.on)
        warpOnlyAcrossScreensButton.isEnabled = (enableWarp == NSControl.StateValue.on)
        self.prefs.set(enableWarp == NSControl.StateValue.on ? "1" : "0", forKey: "enableWarp")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func enableCursorScaling(_ sender: NSButton) {
        enableCursorScaling = enableCurserScalingButton.state
        self.prefs.set(enableCursorScaling == NSControl.StateValue.on ? "1" : "0", forKey: "enableCursorScaling")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    
    @IBAction func warpOnlyAcrossScreens(_ sender: NSButton) {
        warpOnlyAcrossScreens = warpOnlyAcrossScreensButton.state
        self.prefs.set(warpOnlyAcrossScreens == NSControl.StateValue.on ? "1" : "0",
            forKey: "warpOnlyAcrossScreens")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func enableAltTaskSwitcher(_ sender: NSButton) {
        enableAltTaskSwitcher = enableAltTaskSwitcherButton.state
        self.prefs.set(enableAltTaskSwitcher == NSControl.StateValue.on ? "1" : "0", forKey: "enableAltTaskSwitcher")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }
    
    @IBAction func ignoreApps(_ sender: Any) {
        ignoreApps = ignoreAppsEdit.stringValue
        self.prefs.set(ignoreApps, forKey: "ignoreApps")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func ignoreTitles(_ sender: Any) {
        ignoreTitles = ignoreTitlesEdit.stringValue
        self.prefs.set(ignoreTitles, forKey: "ignoreTitles")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func stayFocusedBundleIds(_ sender: Any) {
        stayFocusedBundleIds = stayFocusedBundleIdsEdit.stringValue
        self.prefs.set(stayFocusedBundleIds, forKey: "stayFocusedBundleIds")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func disableKey(_ sender: Any) {
        disableKey = disableKeyBox.stringValue
        self.prefs.set(disableKey, forKey: "disableKey")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func requireMouseStop(_ sender: Any) {
        requireMouseStop = requireMouseStopButton.state
        self.prefs.set(requireMouseStop == NSControl.StateValue.on ? "1" : "0",
            forKey: "requireMouseStop")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func requireMultipleScreens(_ sender: Any) {
        requireMultipleScreens = requireMultipleScreensButton.state
        self.prefs.set(requireMultipleScreens == NSControl.StateValue.on ? "1" : "0",
            forKey: "requireMultipleScreens")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func requireScreenChange(_ sender: Any) {
        requireScreenChange = requireScreenChangeButton.state
        self.prefs.set(requireScreenChange == NSControl.StateValue.on ? "1" : "0",
            forKey: "requireScreenChange")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func ignoreSpaceChanged(_ sender: Any) {
        ignoreSpaceChanged = ignoreSpaceChangedButton.state
        self.prefs.set(ignoreSpaceChanged == NSControl.StateValue.on ? "1" : "0",
            forKey: "ignoreSpaceChanged")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func invertDisableKey(_ sender: Any) {
        invertDisableKey = invertDisableKeyButton.state
        self.prefs.set(invertDisableKey == NSControl.StateValue.on ? "1" : "0",
            forKey: "invertDisableKey")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func invertIgnoreApps(_ sender: Any) {
        invertIgnoreApps = invertIgnoreAppsButton.state
        self.prefs.set(invertIgnoreApps == NSControl.StateValue.on ? "1" : "0",
            forKey: "invertIgnoreApps")
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    @IBAction func pollMillis(_ sender: Any) {
        let oldPollMillis = pollMillis
        pollMillis = pollMillisEdit.integerValue
        if (pollMillis < 20) {
            pollMillisEdit.integerValue = 50
            pollMillis = pollMillisEdit.integerValue
        }
        self.prefs.set(pollMillis, forKey: "pollMillis")

        delaySlider.maxValue = Double((delaySlider.numberOfTickMarks - 1) * pollMillis)
        focusDelaySlider.maxValue = Double((focusDelaySlider.numberOfTickMarks - 1) * pollMillis)
        delaySlider.integerValue = pollMillis * autoRaiseDelay/oldPollMillis
        focusDelaySlider.integerValue = pollMillis * autoFocusDelay/oldPollMillis

        autoRaiseDelay(sender)
        autoFocusDelay(sender)
        if autoRaiseService.isRunning {
            self.stopService(self)
            self.startService(self)
        }
    }

    func readPreferences() {
        autoRaiseDelay = prefs.integer(forKey: "autoRaiseDelay")
        autoFocusDelay = prefs.integer(forKey: "autoFocusDelay")
        mouseDelta = prefs.integer(forKey: "mouseDelta")
        if (mouseDelta < 0) { mouseDelta = 0 }
        pollMillis = prefs.integer(forKey: "pollMillis")
        if (pollMillis < 20) { pollMillis = 50 }
        if let rawValue = prefs.string(forKey: "enableWarp") {
            enableWarp = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "enableCursorScaling") {
            enableCursorScaling = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "warpOnlyAcrossScreens") {
            warpOnlyAcrossScreens = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "enableAltTaskSwitcher") {
            enableAltTaskSwitcher = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "enableOnLaunch") {
            enableOnLaunch = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "hideIcon") {
            hideIcon = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "requireMouseStop") {
            requireMouseStop = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "requireMultipleScreens") {
            requireMultipleScreens = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "requireScreenChange") {
            requireScreenChange = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "ignoreSpaceChanged") {
            ignoreSpaceChanged = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "invertDisableKey") {
            invertDisableKey = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        if let rawValue = prefs.string(forKey: "invertIgnoreApps") {
            invertIgnoreApps = NSControl.StateValue(rawValue: Int(rawValue) ?? 0)
        }
        ignoreApps = prefs.string(forKey: "ignoreApps") ?? ""
        ignoreTitles = prefs.string(forKey: "ignoreTitles") ?? ""
        stayFocusedBundleIds = prefs.string(forKey: "stayFocusedBundleIds") ?? ""
        disableKey = prefs.string(forKey: "disableKey") ?? "control"

        delaySlider.maxValue = Double(delaySlider.numberOfTickMarks * pollMillis)
        focusDelaySlider.maxValue = Double(focusDelaySlider.numberOfTickMarks * pollMillis)
        if (autoRaiseDelay == 0 && autoFocusDelay == 0 && enableWarp == NSControl.StateValue.off) {
            delaySlider.integerValue = pollMillis
            autoRaiseDelay(self)
        }

        if (autoRaiseDelay == 0) {
            delaySliderLabel.stringValue = "Window raise disabled"
        } else {
            delaySliderLabel.stringValue = "Delay window raise for " + String(
                pollMillis*(autoRaiseDelay/pollMillis - 1)) + " ms"
        }
        if (autoFocusDelay == 0) {
            focusDelaySliderLabel.stringValue = "Window focus disabled"
        } else {
            focusDelaySliderLabel.stringValue = "Delay window focus for " + String(
                pollMillis*(autoFocusDelay/pollMillis - 1)) + " ms"
        }

        enableOnLaunchButton.state = enableOnLaunch
        enableWarpButton.state = enableWarp
        enableCurserScalingButton.state = enableCursorScaling
        enableAltTaskSwitcherButton.state = enableAltTaskSwitcher
        warpOnlyAcrossScreensButton.state = warpOnlyAcrossScreens
        ignoreAppsEdit.stringValue = ignoreApps
        ignoreTitlesEdit.stringValue = ignoreTitles
        stayFocusedBundleIdsEdit.stringValue = stayFocusedBundleIds
        disableKeyBox.stringValue = disableKey
        hideIconButton.state = hideIcon
        menuBarItem.isVisible = hideIcon == NSControl.StateValue.off
        requireMouseStopButton.state = requireMouseStop
        requireMultipleScreensButton.state = requireMultipleScreens
        requireScreenChangeButton.state = requireScreenChange
        ignoreSpaceChangedButton.state = ignoreSpaceChanged
        invertDisableKeyButton.state = invertDisableKey
        invertIgnoreAppsButton.state = invertIgnoreApps
        if enableWarp == NSControl.StateValue.on {
            enableCurserScalingButton.isEnabled = true
            enableAltTaskSwitcherButton.isEnabled = true
            warpOnlyAcrossScreensButton.isEnabled = true
        } else {
            enableCurserScalingButton.isEnabled = false
            enableAltTaskSwitcherButton.isEnabled = false
            warpOnlyAcrossScreensButton.isEnabled = false
        }
        delaySlider.integerValue = autoRaiseDelay
        focusDelaySlider.integerValue = autoFocusDelay
        pollMillisEdit.integerValue = pollMillis
        mouseDeltaEdit.integerValue = mouseDelta
    }

    @IBAction func homePagePressed(_ sender: NSButton) {
        let url = URL(string: homePageUrl)!
        NSWorkspace.shared.open(url)
    }
    
    @IBAction func autoRaisePagePressed(_ sender: NSButton) {
        let url = URL(string: autoRaiseUrl)!
        NSWorkspace.shared.open(url)
    }

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        icon?.isTemplate = true
        iconRunning?.isTemplate = true

        // readPreferences stores the delay the first time it runs
        let firstStart = prefs.object(forKey: "autoRaiseDelay") == nil

        readPreferences()
        syncLaunchAtLoginButton()
        sizePreferencesWindow()
        updateAccessibilityState()
        updateServiceState()

        let shortcut = shortcutView.shortcutValue
        shortcutView.associatedUserDefaultsKey = "HotKey"

        shortcutView.shortcutValueChange = { (sender) in
            MASShortcutMonitor.shared()?.unregisterAllShortcuts()
            if shortcut != nil {
                MASShortcutMonitor.shared().register(shortcut, withAction:{
                    self.toggleService()
                })
            }
        }

        if self.shortcutView.shortcutValue != nil {
            MASShortcutMonitor.shared().register(self.shortcutView.shortcutValue, withAction: toggleService)
        }

        // update about tab contents
        aboutText.stringValue = appAbout
        ignoreAppsEdit.placeholderString = "App1,App2,... (confirm with enter)"
        ignoreTitlesEdit.placeholderString = "Regex1,Regex2,... (confirm with enter)"
        // homepage link
        let pstyle = NSMutableParagraphStyle()
        pstyle.alignment = NSTextAlignment.center
        let customColor = NSColor(red: 0.5, green: 0.5, blue: 0.9, alpha: 1.0)
        homePage.attributedTitle = NSAttributedString(
            string: homePageUrl,
            attributes: [ NSAttributedString.Key.font: NSFont.systemFont(ofSize: 13.0),
                          NSAttributedString.Key.foregroundColor: customColor,
                          NSAttributedString.Key.underlineStyle: 1,
                          NSAttributedString.Key.paragraphStyle: pstyle])
        autoRaisePage.attributedTitle = NSAttributedString(
            string: autoRaiseUrl,
            attributes: [ NSAttributedString.Key.font: NSFont.systemFont(ofSize: 13.0),
                          NSAttributedString.Key.foregroundColor: customColor,
                          NSAttributedString.Key.underlineStyle: 1,
                          NSAttributedString.Key.paragraphStyle: pstyle])

        let instances = NSWorkspace.shared.runningApplications.filter {
            $0.localizedName == "AutoRaise" && $0 != NSRunningApplication.current
        }

        if (instances.count == 0 || stopOtherInstances(instances)) {
            if enableOnLaunch == NSControl.StateValue.on {
                startService(self)
            }
            // AutoRaise starts silently, except the very first time and when the
            // permission is missing, as it would do nothing without saying why.
            if firstStart || !AXIsProcessTrusted() {
                Preferences(self)
            }
        } else {
            NSRunningApplication.current.terminate()
        }
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        stopService(self)
        MASShortcutMonitor.shared().unregisterAllShortcuts()
    }

    func applicationDidBecomeActive(_ aNotification: Notification) {
        updateAccessibilityState()
    }

    // Launching the app again while it is running opens the preferences. With the
    // menubar icon hidden this is the way to get to them.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Preferences(self)
        return true
    }

    func stopOtherInstances(_ instances: [NSRunningApplication]) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Another AutoRaise instance is already running"
        alert.informativeText = "Only one instance can run at a time"
        alert.addButton(withTitle: "Stop other instance")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() != .alertFirstButtonReturn { return false }

        // ask nicely first, so that a menubar app gets to stop its own AutoRaise
        for instance in instances { instance.terminate() }
        let deadline = Date(timeIntervalSinceNow: 2)
        while instances.contains(where: { !$0.isTerminated }) && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        for instance in instances where !instance.isTerminated { instance.forceTerminate() }
        return true
    }

    @objc func Preferences(_ sender: AnyObject){
        NSApp.activate(ignoringOtherApps: true)
        self.window.makeKeyAndOrderFront(self)
    }

    @objc func enableSwitchClicked(_ sender: NSSwitch) {
        toggleService()
    }

    func updateServiceState() {
        let running = autoRaiseService.isRunning
        menuBarItem.button?.image = running ? iconRunning : icon
        enableSwitch.state = running ? NSControl.StateValue.on : NSControl.StateValue.off
        statusLabel.stringValue = running ? "Running" : "Stopped"
        statusDot.layer?.backgroundColor = (running ? NSColor.systemGreen : NSColor.systemGray).cgColor
    }
    
    @objc func startService(_ sender: AnyObject) {
        if !autoRaiseService.isRunning {
            autoRaiseService = Process()
            let autoRaiseCmd = Bundle.main.url(forResource: "AutoRaise", withExtension: "")
            if FileManager().fileExists(atPath: autoRaiseCmd!.path) {
                autoRaiseService.launchPath = autoRaiseCmd?.path
                autoRaiseService.arguments = ["-delay", String(autoRaiseDelay / pollMillis)]
                autoRaiseService.arguments! += ["-focusDelay", String(autoFocusDelay / pollMillis)]
                autoRaiseService.arguments! += ["-mouseDelta", String(mouseDelta)]
                autoRaiseService.arguments! += ["-pollMillis", String(pollMillis)]
                if ( enableWarp == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-warpX", "0.5", "-warpY", "0.5"]
                    if ( enableCursorScaling == NSControl.StateValue.on ) {
                        autoRaiseService.arguments! += ["-scale", "2.0"]
                    } else {
                        autoRaiseService.arguments! += ["-scale", "1.0"]
                    }
                    if ( warpOnlyAcrossScreens == NSControl.StateValue.on ) {
                        autoRaiseService.arguments! += ["-warpOnlyAcrossScreens", "true"]
                    }
                }
                if ( enableAltTaskSwitcher == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-altTaskSwitcher", "true"]
                }
                if ( !ignoreApps.isEmpty ) {
                    autoRaiseService.arguments! += ["-ignoreApps", ignoreApps]
                }
                if ( !ignoreTitles.isEmpty ) {
                    autoRaiseService.arguments! += ["-ignoreTitles", ignoreTitles]
                }
                if ( !stayFocusedBundleIds.isEmpty ) {
                    autoRaiseService.arguments! += ["-stayFocusedBundleIds", stayFocusedBundleIds]
                }
                if ( !disableKey.isEmpty ) {
                    autoRaiseService.arguments! += ["-disableKey", disableKey]
                }
                if ( requireMouseStop == NSControl.StateValue.off ) {
                    autoRaiseService.arguments! += ["-requireMouseStop", "false"]
                }
                if ( requireMultipleScreens == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-requireMultipleScreens", "true"]
                }
                if ( requireScreenChange == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-requireScreenChange", "true"]
                }
                if ( ignoreSpaceChanged == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-ignoreSpaceChanged", "true"]
                }
                if ( invertDisableKey == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-invertDisableKey", "true"]
                }
                if ( invertIgnoreApps == NSControl.StateValue.on ) {
                    autoRaiseService.arguments! += ["-invertIgnoreApps", "true"]
                }
            }
            autoRaiseService.launch()
        }
        updateServiceState()
    }

    @objc func stopService(_ sender: AnyObject) {
        if autoRaiseService.isRunning {
            autoRaiseService.terminate()
            autoRaiseService.waitUntilExit()
        }
        updateServiceState()
    }

    @objc func quitApplication(_ sender: AnyObject) {
        NSApplication.shared.terminate(sender)
    }
}

// The preferences window. It is built in code: one pane per toolbar item, and a footer
// that is the same on every pane.

class GroupView: NSView {
    override var wantsUpdateLayer: Bool { return true }

    override func updateLayer() {
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.5).cgColor
    }
}

extension AppDelegate: NSToolbarDelegate {

    static let footerHeight: CGFloat = 46

    static let paneItems: [(identifier: NSToolbarItem.Identifier, title: String, symbol: String)] = [
        (NSToolbarItem.Identifier("general"), "General", "gearshape"),
        (NSToolbarItem.Identifier("raiseFocus"), "Raise & Focus", "macwindow.on.rectangle"),
        (NSToolbarItem.Identifier("mouseWarp"), "Mouse Warp", "cursorarrow.rays"),
        (NSToolbarItem.Identifier("exceptions"), "Exceptions", "nosign"),
        (NSToolbarItem.Identifier("advanced"), "Advanced", "slider.horizontal.3"),
        (NSToolbarItem.Identifier("about"), "About", "info.circle")]

    func buildPreferencesWindow() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 380),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.title = "AutoRaise"
        window.isReleasedWhenClosed = false

        let content = NSView()
        let container = NSView()
        let footer = buildFooter()
        paneContainer = container
        for view in [container, footer] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }

        let builders: [() -> NSView] = [buildGeneralPane, buildRaiseFocusPane,
            buildMouseWarpPane, buildExceptionsPane, buildAdvancedPane, buildAboutPane]
        for (item, builder) in zip(AppDelegate.paneItems, builders) {
            let pane = builder()
            pane.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(pane)
            NSLayoutConstraint.activate([
                pane.topAnchor.constraint(equalTo: container.topAnchor),
                pane.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                pane.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                pane.trailingAnchor.constraint(equalTo: container.trailingAnchor)])
            panes[item.identifier] = pane
        }

        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 500),
            container.topAnchor.constraint(equalTo: content.topAnchor),
            container.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            footer.topAnchor.constraint(equalTo: container.bottomAnchor),
            footer.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: AppDelegate.footerHeight)])
        window.contentView = content

        let toolbar = NSToolbar(identifier: "preferences")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.toolbarStyle = .preference
        showPane(AppDelegate.paneItems[0].identifier)

    }

    // Every pane gets the height of the tallest one, so the window never resizes. This
    // has to wait until the panes have their contents.
    func sizePreferencesWindow() {
        let height = panes.values.map { $0.fittingSize.height }.max() ?? 0
        paneContainer.heightAnchor.constraint(equalToConstant: height).isActive = true
        window.setContentSize(NSSize(width: 500, height: height + AppDelegate.footerHeight))
        window.center()
    }

    func showPane(_ identifier: NSToolbarItem.Identifier) {
        for (key, pane) in panes { pane.isHidden = key != identifier }
        window.toolbar?.selectedItemIdentifier = identifier
    }

    @objc func paneSelected(_ sender: NSToolbarItem) {
        showPane(sender.itemIdentifier)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return AppDelegate.paneItems.map { $0.identifier }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return AppDelegate.paneItems.map { $0.identifier }
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return AppDelegate.paneItems.map { $0.identifier }
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let paneItem = AppDelegate.paneItems.first(where: { $0.identifier == itemIdentifier }) else {
            return nil
        }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = paneItem.title
        item.image = NSImage(systemSymbolName: paneItem.symbol, accessibilityDescription: paneItem.title)
        item.target = self
        item.action = #selector(paneSelected(_:))
        return item
    }

    // building blocks

    func label(_ text: String, hint: String? = nil) -> NSView {
        let title = NSTextField(labelWithString: text)
        guard let hint = hint else { return title }
        let stack = NSStackView(views: [title, hintLabel(hint)])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        return stack
    }

    func hintLabel(_ text: String) -> NSTextField {
        let hint = NSTextField(labelWithString: text)
        hint.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = NSColor.secondaryLabelColor
        return hint
    }

    func checkbox(_ title: String, _ action: Selector) -> NSButton {
        return NSButton(checkboxWithTitle: title, target: self, action: action)
    }

    func textField(_ action: Selector, width: CGFloat? = nil) -> NSTextField {
        let field = NSTextField(string: "")
        field.target = self
        field.action = action
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        if let width = width {
            field.alignment = .right
            field.formatter = NumberFormatter()
            field.widthAnchor.constraint(equalToConstant: width).isActive = true
        } else {
            field.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
            field.setContentCompressionResistancePriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        }
        return field
    }

    func spacer() -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        return view
    }

    func row(_ views: [NSView], indent: CGFloat = 0) -> NSStackView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.distribution = .fill
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 8, left: 12 + indent, bottom: 8, right: 12)
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 34).isActive = true
        if views.count == 1 { views[0].setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal) }
        return row
    }

    func group(_ rows: [NSView]) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.distribution = .fill
        stack.alignment = .leading
        stack.spacing = 0
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = NSBox()
                line.boxType = .separator
                stack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        let group = GroupView()
        group.wantsLayer = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        group.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: group.topAnchor),
            stack.bottomAnchor.constraint(equalTo: group.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: group.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: group.trailingAnchor)])
        return group
    }

    func pane(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.distribution = .fill
        stack.alignment = .leading
        stack.spacing = 12
        for view in views where view is GroupView {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        let pane = NSView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        pane.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: pane.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: pane.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: pane.trailingAnchor, constant: -22),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: pane.bottomAnchor, constant: -16)])
        return pane
    }

    func sliderRow(_ slider: NSSlider, _ sliderLabel: NSTextField, _ action: Selector) -> NSStackView {
        slider.minValue = 0
        slider.maxValue = 1000
        slider.numberOfTickMarks = 21
        slider.allowsTickMarkValuesOnly = true
        slider.target = self
        slider.action = action

        let stack = NSStackView(views: [sliderLabel, slider])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        slider.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return row([stack])
    }

    // the panes

    func buildGeneralPane() -> NSView {
        let grant = NSButton(title: "Grant…", target: self, action: #selector(requestAccessibility(_:)))
        let missing = NSStackView(views: [
            NSTextField(labelWithString: "AutoRaise has no accessibility permission"),
            hintLabel("Without it AutoRaise can not raise or focus anything"),
            hintLabel("Enabled already? Remove AutoRaise from that list and add it again")])
        missing.orientation = .vertical
        missing.alignment = .leading
        missing.spacing = 2
        accessibilityGroup = group([row([missing, spacer(), grant])])

        enableSwitch = NSSwitch()
        enableSwitch.target = self
        enableSwitch.action = #selector(enableSwitchClicked(_:))
        let title = NSTextField(labelWithString: "AutoRaise")
        title.font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        let enable = NSStackView(views: [title, hintLabel("Raise and/or focus the window under the mouse pointer")])
        enable.orientation = .vertical
        enable.alignment = .leading
        enable.spacing = 2

        enableOnLaunchButton = checkbox("Enable AutoRaise when app opens", #selector(enableOnLaunch(_:)))
        launchAtLoginButton = checkbox("Open AutoRaise at login", #selector(launchAtLogin(_:)))
        hideIconButton = checkbox("Hide menubar icon", #selector(hideIcon(_:)))
        let hideHint = hintLabel("Open AutoRaise again to get back to this window")

        shortcutView = MASShortcutView(frame: NSRect(x: 0, y: 0, width: 130, height: 22))
        shortcutView.widthAnchor.constraint(equalToConstant: 130).isActive = true
        shortcutView.heightAnchor.constraint(equalToConstant: 22).isActive = true

        return pane([
            accessibilityGroup,
            group([row([enable, spacer(), enableSwitch])]),
            group([row([enableOnLaunchButton]), row([launchAtLoginButton]),
                row([hideIconButton, spacer(), hideHint])]),
            group([row([label("Keyboard shortcut to enable/disable", hint: "Restart required"),
                spacer(), shortcutView])])])
    }

    func buildRaiseFocusPane() -> NSView {
        delaySlider = NSSlider()
        focusDelaySlider = NSSlider()
        delaySliderLabel = NSTextField(labelWithString: "")
        focusDelaySliderLabel = NSTextField(labelWithString: "")
        requireMouseStopButton = checkbox("Require mouse to stop moving before raise/focus",
            #selector(requireMouseStop(_:)))
        ignoreSpaceChangedButton = checkbox("Do not raise/focus on space change",
            #selector(ignoreSpaceChanged(_:)))
        requireMultipleScreensButton = checkbox("Only raise/focus with two or more screens",
            #selector(requireMultipleScreens(_:)))
        requireScreenChangeButton = checkbox("Only raise/focus when changing screen",
            #selector(requireScreenChange(_:)))

        return pane([
            group([sliderRow(delaySlider, delaySliderLabel, #selector(autoRaiseDelay(_:))),
                sliderRow(focusDelaySlider, focusDelaySliderLabel, #selector(autoFocusDelay(_:)))]),
            group([row([requireMouseStopButton]), row([ignoreSpaceChangedButton]),
                row([requireMultipleScreensButton]), row([requireScreenChangeButton])])])
    }

    func buildMouseWarpPane() -> NSView {
        enableWarpButton = checkbox("Warp mouse pointer to center of activated windows",
            #selector(enableWarp(_:)))
        enableCurserScalingButton = checkbox("Temporarily increase cursor size after warping",
            #selector(enableCursorScaling(_:)))
        warpOnlyAcrossScreensButton = checkbox("Only warp to windows on another screen",
            #selector(warpOnlyAcrossScreens(_:)))
        enableAltTaskSwitcherButton = checkbox("Use alternative task switcher (other than command-tab)",
            #selector(enableAltTaskSwitcher(_:)))

        return pane([
            group([row([enableWarpButton]), row([enableCurserScalingButton], indent: 20),
                row([warpOnlyAcrossScreensButton], indent: 20),
                row([enableAltTaskSwitcherButton], indent: 20)])])
    }

    func buildExceptionsPane() -> NSView {
        ignoreAppsEdit = textField(#selector(ignoreApps(_:)))
        ignoreTitlesEdit = textField(#selector(ignoreTitles(_:)))
        stayFocusedBundleIdsEdit = textField(#selector(stayFocusedBundleIds(_:)))
        invertIgnoreAppsButton = checkbox("Invert", #selector(invertIgnoreApps(_:)))
        invertDisableKeyButton = checkbox("Invert", #selector(invertDisableKey(_:)))

        disableKeyBox = NSComboBox()
        disableKeyBox.addItems(withObjectValues: ["control", "option", "disabled"])
        disableKeyBox.numberOfVisibleItems = 3
        disableKeyBox.target = self
        disableKeyBox.action = #selector(disableKey(_:))
        disableKeyBox.widthAnchor.constraint(equalToConstant: 110).isActive = true

        let titles = [label("Ignore apps"), label("Ignore titles"), label("Stay focused")]
        for title in titles { title.widthAnchor.constraint(equalToConstant: 84).isActive = true }
        let stayFocused = NSStackView(views: [stayFocusedBundleIdsEdit,
            hintLabel("Bundle ids of apps that keep the focus while frontmost")])
        stayFocused.orientation = .vertical
        stayFocused.alignment = .leading
        stayFocused.spacing = 3
        stayFocusedBundleIdsEdit.widthAnchor.constraint(equalTo: stayFocused.widthAnchor).isActive = true

        return pane([
            group([row([titles[0], ignoreAppsEdit, invertIgnoreAppsButton]),
                row([titles[1], ignoreTitlesEdit]),
                row([titles[2], stayFocused])]),
            group([row([label("Key to temporarily disable AutoRaise"), spacer(),
                disableKeyBox, invertDisableKeyButton])])])
    }

    func buildAdvancedPane() -> NSView {
        mouseDeltaEdit = textField(#selector(mouseDelta(_:)), width: 64)
        pollMillisEdit = textField(#selector(pollMillis(_:)), width: 64)

        return pane([
            group([row([label("Mouse delta", hint: "0 = most sensitive"), spacer(), mouseDeltaEdit]),
                row([label("Poll interval in milliseconds", hint: "Minimum 20"), spacer(), pollMillisEdit])]),
            hintLabel("Note: A lower poll interval increases responsiveness but also CPU load.")])
    }

    func buildAboutPane() -> NSView {
        let image = NSImageView(image: NSApp.applicationIconImage)
        image.widthAnchor.constraint(equalToConstant: 72).isActive = true
        image.heightAnchor.constraint(equalToConstant: 72).isActive = true

        aboutText = NSTextField(wrappingLabelWithString: "")
        aboutText.alignment = .center
        homePage = URLButton(title: "", target: self, action: #selector(homePagePressed(_:)))
        autoRaisePage = URLButton(title: "", target: self, action: #selector(autoRaisePagePressed(_:)))
        homePage.isBordered = false
        autoRaisePage.isBordered = false

        let stack = NSStackView(views: [image, aboutText, autoRaisePage, homePage])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.setCustomSpacing(14, after: aboutText)

        let pane = NSView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        pane.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: pane.topAnchor, constant: 24),
            stack.centerXAnchor.constraint(equalTo: pane.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: pane.widthAnchor, constant: -44),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: pane.bottomAnchor, constant: -16)])
        return pane
    }

    func buildFooter() -> NSView {
        let quit = NSButton(title: "Quit AutoRaise", target: self, action: #selector(quitApplication(_:)))
        statusLabel = NSTextField(labelWithString: "")
        statusLabel.textColor = NSColor.secondaryLabelColor
        statusDot = NSView()
        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 4
        statusDot.widthAnchor.constraint(equalToConstant: 8).isActive = true
        statusDot.heightAnchor.constraint(equalToConstant: 8).isActive = true

        let line = NSBox()
        line.boxType = .separator
        let stack = row([quit, spacer(), statusDot, statusLabel])
        stack.edgeInsets = NSEdgeInsets(top: 11, left: 16, bottom: 11, right: 16)

        let footer = NSView()
        for view in [line, stack] {
            view.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(view)
        }
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: footer.topAnchor),
            line.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            stack.topAnchor.constraint(equalTo: line.bottomAnchor),
            stack.bottomAnchor.constraint(equalTo: footer.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: footer.trailingAnchor)])
        return footer
    }
}
