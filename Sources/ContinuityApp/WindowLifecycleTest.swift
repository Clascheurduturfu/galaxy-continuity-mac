import AppKit
import Foundation

/// Explicit development launch only. Starts no account, clipboard, audio or phone services.
@MainActor enum WindowLifecycleTest {
    private static var started = false
    static func start() {
        guard !started else { return }; started = true
        Task { await run() }
    }
    private static func run() async {
        var result: [String: Bool] = [:]
        do {
            try await Task.sleep(nanoseconds: 1_500_000_000)
            let main = NSApp.windows.first { $0.identifier?.rawValue == "GalaxyContinuityMain" && $0.isVisible }
            result["initialWindowVisible"] = main != nil
            if let main, let splitView = main.contentView.flatMap(AppWindowPolicy.descendantSplitView(in:)),
               let splitController = splitView.delegate as? NSSplitViewController,
               let sidebarItem = splitController.splitViewItems.first(where: { $0.behavior == .sidebar }) {
                result["sidebarUsesConstraints"] = sidebarItem.collapseBehavior == .useConstraints
                splitController.toggleSidebar(nil)
                try await Task.sleep(nanoseconds: 450_000_000)
                splitController.toggleSidebar(nil)
                var maxOverflow: CGFloat = 0
                for _ in 0..<8 {
                    try await Task.sleep(nanoseconds: 40_000_000)
                    if splitView.arrangedSubviews.count > 1 {
                        let overflow = splitView.arrangedSubviews[1].frame.width - main.frame.width
                        maxOverflow = max(maxOverflow, overflow)
                    }
                }
                result["sidebarOpenNoDetailOverflow"] = maxOverflow <= 1.0
            } else {
                result["sidebarUsesConstraints"] = false
                result["sidebarOpenNoDetailOverflow"] = false
            }
            main?.close()
            try await Task.sleep(nanoseconds: 700_000_000)
            result["dockHiddenAfterClose"] = NSApp.activationPolicy() == .accessory
            AppWindowPolicy.shared.show(.nearby)
            try await Task.sleep(nanoseconds: 1_500_000_000)
            result["windowReopened"] = NSApp.windows.contains { $0.identifier?.rawValue == "GalaxyContinuityMain" && $0.isVisible }
            result["dockRestoredWhileOpen"] = NSApp.activationPolicy() == .regular
            result["requestedSectionRestored"] = AppWindowPolicy.shared.displayedSection == .nearby
            if let reopened = NSApp.windows.first(where: { $0.identifier?.rawValue == "GalaxyContinuityMain" && $0.isVisible }),
               let splitView = reopened.contentView.flatMap(AppWindowPolicy.descendantSplitView(in:)),
               let splitController = splitView.delegate as? NSSplitViewController,
               let sidebarItem = splitController.splitViewItems.first(where: { $0.behavior == .sidebar }) {
                result["reopenedSidebarUsesConstraints"] = sidebarItem.collapseBehavior == .useConstraints
            } else {
                result["reopenedSidebarUsesConstraints"] = false
            }
            let args = CommandLine.arguments
            if let i = args.firstIndex(of: "--ui-test-result"), i + 1 < args.count {
                let url = URL(fileURLWithPath: args[i + 1])
                try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]).write(to: url, options: .atomic)
                chmod(url.path, 0o600)
            }
        } catch {}
        NSApp.terminate(nil)
    }
}
