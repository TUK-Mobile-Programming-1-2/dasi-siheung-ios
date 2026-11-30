import Foundation
import Observation
import SwiftUI
import UIKit

enum ThemeMode: String, CaseIterable, Sendable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"

    var label: String {
        switch self {
        case .system: return "시스템"
        case .light: return "라이트"
        case .dark: return "다크"
        }
    }

    var description: String {
        switch self {
        case .system: return "기기의 다크 모드 설정을 따라 자동으로 바뀌어요"
        case .light: return "기기 설정과 관계없이 항상 라이트 모드로 보여요"
        case .dark: return "기기 설정과 관계없이 항상 다크 모드로 보여요"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    static func fromStored(_ raw: String?) -> ThemeMode {
        guard let raw, let parsed = ThemeMode(rawValue: raw) else {
            return .system
        }
        return parsed
    }
}

@MainActor
@Observable
final class ThemeModeStore {
    static let shared = ThemeModeStore()

    private let defaults: UserDefaults
    private let key: String

    var mode: ThemeMode {
        didSet {
            guard mode != oldValue else { return }
            defaults.set(mode.rawValue, forKey: key)
            applyWindowStyle()
        }
    }

    init(defaults: UserDefaults = .standard, key: String = "theme_mode") {
        self.defaults = defaults
        self.key = key
        self.mode = ThemeMode.fromStored(defaults.string(forKey: key))
    }

    func applyWindowStyle() {
        let style = mode.userInterfaceStyle
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}
