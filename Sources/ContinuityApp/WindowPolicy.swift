import SwiftUI
import AppKit
import ContinuityCore

@MainActor final class AppWindowPolicy {
    static let shared = AppWindowPolicy()
    var createWindow: (() -> Void)?
    var selectSection: ((SidebarSection) -> Void)?
    private var observers: [Int: NSObjectProtocol] = [:]
    private var pendingSection: SidebarSection?
    var displayedSection: SidebarSection = .home
    func takePendingSection() -> SidebarSection? { defer { pendingSection = nil }; return pendingSection }
    func attach(_ window: NSWindow) {
        configureSidebarCollapseBehavior(in: window)
        let number = window.windowNumber
        guard !AppVersion.isRenderingDemo, observers[number] == nil else { return }
        window.identifier = NSUserInterfaceItemIdentifier("GalaxyContinuityMain")
        observers[number] = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let token = self?.observers.removeValue(forKey: number) { NotificationCenter.default.removeObserver(token) }
            }
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard self != nil else { return }
                if !NSApp.windows.contains(where: { $0.identifier?.rawValue == "GalaxyContinuityMain" && $0.isVisible }) {
                    self?.selectSection = nil; NSApp.setActivationPolicy(.accessory)
                }
            } }
        }
        NSApp.setActivationPolicy(.regular)
    }
    func show(_ section: SidebarSection? = nil) {
        NSApp.setActivationPolicy(.regular)
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "GalaxyContinuityMain" && ($0.isVisible || $0.isMiniaturized) }) {
            if let section { selectSection?(section) }
            window.deminiaturize(nil); window.makeKeyAndOrderFront(nil)
        } else { pendingSection = section; createWindow?() }
        NSApp.activate(ignoringOtherApps: true)
    }
    func configureSidebarCollapseBehavior(in window: NSWindow, startingFrom anchor: NSView? = nil) {
        let splitView = anchor.flatMap(Self.enclosingSplitView(of:)) ?? window.contentView.flatMap(Self.descendantSplitView(in:))
        guard let splitController = splitView?.delegate as? NSSplitViewController else { return }
        for item in splitController.splitViewItems where item.behavior == .sidebar {
            // macOS 26/27 defaults NavigationSplitView sidebars to `.default`, which
            // temporarily bloats the detail container beyond window width during unfold
            // (covering the sidebar and snapping back at completion). `.useConstraints`
            // keeps the detail container pinned to the window width on every frame.
            if item.collapseBehavior != .useConstraints {
                item.collapseBehavior = .useConstraints
            }
        }
    }

    static func enclosingSplitView(of view: NSView) -> NSSplitView? {
        var cursor: NSView? = view
        while let current = cursor {
            if let splitView = current as? NSSplitView { return splitView }
            cursor = current.superview
        }
        return nil
    }

    static func descendantSplitView(in view: NSView) -> NSSplitView? {
        if let splitView = view as? NSSplitView { return splitView }
        for subview in view.subviews {
            if let found = descendantSplitView(in: subview) { return found }
        }
        return nil
    }
}

final class ContinuityAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { AppWindowPolicy.shared.show() }; return true
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls where url.scheme?.lowercased() == "tel" {
                let abs = url.absoluteString
                let raw = abs.firstIndex(of: ":").map { String(abs[abs.index(after: $0)...]) } ?? abs
                let beforeQuery = raw.split(separator: "?", maxSplits: 1).first.map(String.init) ?? raw
                let beforeParams = beforeQuery.split(separator: ";", maxSplits: 1).first.map(String.init) ?? beforeQuery
                let digits = CallingEmergencyGuard.sanitizeDigits(beforeParams)
                guard !digits.isEmpty else { continue }
                if CallingEmergencyGuard.isEmergencyNumber(digits) {
                    PhoneAppBridge.shared.note?("Emergency calls cannot be routed through Samsung Continuity.")
                    continue
                }
                PhoneAppBridge.shared.pendingDialerNumber = digits
                AppWindowPolicy.shared.show(.calls)
                break
            }
        }
    }
}

final class MainWindowAttachmentView: NSView {
    var attachedWindowNumber: Int?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window else { return }
            self.configure(window)
        }
    }
    func configure(_ window: NSWindow) {
        AppWindowPolicy.shared.configureSidebarCollapseBehavior(in: window, startingFrom: self)
        guard attachedWindowNumber != window.windowNumber else { return }
        attachedWindowNumber = window.windowNumber
        AppWindowPolicy.shared.attach(window)
    }
}

struct MainWindowAttachment: NSViewRepresentable {
    func makeNSView(context: Context) -> MainWindowAttachmentView { MainWindowAttachmentView() }
    func updateNSView(_ nsView: MainWindowAttachmentView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in
            guard let nsView, let window = nsView.window else { return }
            nsView.configure(window)
        }
    }
}
