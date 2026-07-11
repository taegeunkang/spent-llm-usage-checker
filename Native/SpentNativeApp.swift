import SwiftUI

@main
struct SpentNativeApp: App {
    @NSApplicationDelegateAdaptor(SpentAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(
                coordinator: appDelegate.coordinator,
                guide: appDelegate.guide,
                launchAtLogin: appDelegate.launchAtLogin,
                showSettingsInDock: {
                    appDelegate.showSettingsInDock()
                }
            )
        } label: {
            MenuBarLabel(coordinator: appDelegate.coordinator)
        }
        .menuBarExtraStyle(.window)

        Window("Spent 설정", id: SpentSettingsWindow.id) {
            SpentSettingsWindowContent(coordinator: appDelegate.coordinator)
                .onAppear {
                    appDelegate.showSettingsInDock()
                }
                .onDisappear {
                    appDelegate.returnToMenuBarOnly()
                }
        }
        .defaultSize(
            width: SpentSettingsWindow.width,
            height: SpentSettingsWindow.height
        )
        .windowResizability(.contentSize)
    }
}
