import ActivityKit
import AppIntents
import SwiftUI

nonisolated enum IslandValue: String, Codable, Hashable, Sendable, CaseIterable {
    case percent, time, power
}

nonisolated enum IslandAction: String, Codable, Hashable, Sendable, AppEnum {
    case chargeToFull, useBattery, stop

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Charging Action" }

    static var caseDisplayRepresentations: Dictionary<Self, DisplayRepresentation> {
        [.chargeToFull: "Charge to Full", .useBattery: "Use Battery", .stop: "Stop"]
    }

    var title: String {
        switch self {
        case .chargeToFull: IslandText.chargeToFull
        case .useBattery: IslandText.useBattery
        case .stop: IslandText.stop
        }
    }

    var symbol: String {
        switch self {
        case .chargeToFull: "bolt.fill"
        case .useBattery: "arrow.down"
        case .stop: "stop.fill"
        }
    }

    var color: Color {
        switch self {
        case .chargeToFull: Color(nsColor: GlyphTint.green.color)
        case .useBattery: Color(nsColor: GlyphTint.yellow.color)
        case .stop: .primary
        }
    }
}

enum IslandActions {
    static var perform: (IslandAction) -> Void = { _ in }
}

nonisolated enum IslandText {
    static let chargeToFull = "Charge to Full"
    static let useBattery = "Use Battery"
    static let stop = "Stop"
    static let battery = "Battery"
    static let limit = "Limit"
    static func untilLimit(_ limit: String) -> String { "to \(limit)" }
}

@available(macOS 27.3, *)
nonisolated struct ChargeActivityAttributes: ActivityAttributes {
    static let panelURL = URL(string: "fullstop://panel")

    struct ContentState: Codable, Hashable, Sendable {
        var percent: Int
        var limit: Int
        var floor: Int?
        var glyph: GlyphSpec
        var title: String
        var detail: String?
        var target: Int?
        var end: Date?
        var watts: Double
        var value: IslandValue
        var actions: Array<IslandAction>

        var hasLimit: Bool { limit < 100 }
        var showsLimit: Bool { hasLimit && glyph.showsLimit }
        var accent: Color { glyph.tint.map { Color(nsColor: $0.color) } ?? .primary }
        var hasPowerFlow: Bool { abs(watts) >= 0.5 }
        var fraction: Double { Double(min(max(percent, 0), 100)) / 100 }
    }
}

@available(macOS 27.3, *)
struct IslandActionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Change Charging"
    static let isDiscoverable = false

    @Parameter(title: "Action")
    var action: IslandAction

    init() {}

    init(_ action: IslandAction) {
        self.action = action
    }

    @MainActor func perform() -> some IntentResult {
        IslandActions.perform(action)
        return .result()
    }
}
