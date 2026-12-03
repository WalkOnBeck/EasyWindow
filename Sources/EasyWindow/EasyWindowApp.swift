import AppKit
import SwiftUI

@main
struct EasyWindowApp: App {
    @NSApplicationDelegateAdaptor(EasyWindowAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    init() {
        let model = AppModel()
        _model = StateObject(wrappedValue: model)
        appDelegate.model = model
        Task { @MainActor in
            await Task.yield()
            model.start()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(model: model)
                .task { model.start() }
        } label: {
            Image(systemName: model.isPaused ? "pause.rectangle" : "rectangle.split.2x1")
        }
        .menuBarExtraStyle(.window)

        WindowGroup("Welcome", id: "welcome") {
            WelcomeView(model: model)
                .frame(minWidth: 480, minHeight: 420)
                .task { model.start() }
        }
        .windowResizability(.contentSize)

        WindowGroup("Setups", id: "setups") {
            SetupManagementView(model: model)
                .task { model.start() }
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView(model: model)
                .task { model.start() }
        }
    }
}

final class EasyWindowAppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?
    private var welcomeWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        guard let model, !model.hasCompletedOnboarding else { return }

        model.start()
        model.markWelcomePresented()
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "EasyWindow"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WelcomeView(model: model, onClose: { [weak window] in
            window?.close()
        }))
        window.center()
        welcomeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
