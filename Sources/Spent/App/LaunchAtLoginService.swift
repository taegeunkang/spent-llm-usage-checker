import ServiceManagement

enum LaunchAtLoginPresentation {
    static let sectionTitle = "앱 실행"
    static let toggleLabel = "로그인 시 자동 실행"
}

@MainActor
struct LaunchAtLoginService {
    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
