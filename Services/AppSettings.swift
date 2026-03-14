import Foundation

@MainActor
final class AppSettings: ObservableObject {
    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    @Published var baseURLString: String {
        didSet { defaults.set(baseURLString, forKey: Keys.baseURL) }
    }

    @Published var debugModeEnabled: Bool {
        didSet { defaults.set(debugModeEnabled, forKey: Keys.debugModeEnabled) }
    }

    @Published var handwritingPointsPerSecond: Double {
        didSet { defaults.set(handwritingPointsPerSecond, forKey: Keys.handwritingPointsPerSecond) }
    }

    @Published var handwritingWordDelay: Double {
        didSet { defaults.set(handwritingWordDelay, forKey: Keys.handwritingWordDelay) }
    }

    @Published var handwritingLetterSpacing: Double {
        didSet { defaults.set(handwritingLetterSpacing, forKey: Keys.handwritingLetterSpacing) }
    }

    @Published var handwritingSpaceWidth: Double {
        didSet { defaults.set(handwritingSpaceWidth, forKey: Keys.handwritingSpaceWidth) }
    }

    let availableModels = [
        "anthropic/claude-opus-4.1",
        "anthropic/claude-3-opus",
        "gpt-4o",
        "gpt-4-turbo"
    ]

    private let defaults: UserDefaults

    private enum Keys {
        static let model = "settings.model"
        static let baseURL = "settings.baseURL"
        static let debugModeEnabled = "settings.debugModeEnabled"
        static let handwritingPointsPerSecond = "settings.handwritingPointsPerSecond"
        static let handwritingWordDelay = "settings.handwritingWordDelay"
        static let handwritingLetterSpacing = "settings.handwritingLetterSpacing"
        static let handwritingSpaceWidth = "settings.handwritingSpaceWidth"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.model = defaults.string(forKey: Keys.model) ?? "gpt-4o"
        self.baseURLString = defaults.string(forKey: Keys.baseURL) ?? "https://api.openai.com"
        self.debugModeEnabled = defaults.bool(forKey: Keys.debugModeEnabled)

        let storedPointsPerSecond = defaults.object(forKey: Keys.handwritingPointsPerSecond) as? Double
        self.handwritingPointsPerSecond = storedPointsPerSecond ?? 140

        let storedWordDelay = defaults.object(forKey: Keys.handwritingWordDelay) as? Double
        self.handwritingWordDelay = storedWordDelay ?? 0.22

        let storedLetterSpacing = defaults.object(forKey: Keys.handwritingLetterSpacing) as? Double
        self.handwritingLetterSpacing = storedLetterSpacing ?? 6

        let storedSpaceWidth = defaults.object(forKey: Keys.handwritingSpaceWidth) as? Double
        self.handwritingSpaceWidth = storedSpaceWidth ?? 16
    }

    var baseURL: URL {
        URL(string: baseURLString) ?? URL(string: "https://api.openai.com")!
    }
}
