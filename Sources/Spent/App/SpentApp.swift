import SwiftUI

@main
struct SpentApp: App {
    @NSApplicationDelegateAdaptor(SpentAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(
                coordinator: appDelegate.coordinator,
                guide: appDelegate.guide,
                launchAtLogin: appDelegate.launchAtLogin
            )
        } label: {
            MenuBarLabel(coordinator: appDelegate.coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}
