import AppKit

extension Int {
    var minutesText: String {
        Duration.seconds(self * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

extension Double {
    var temperatureText: String {
        Measurement(value: self, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

extension ChargeStatus {
    var text: String {
        switch self {
        case let .charging(limit): limit >= Preferences.limitRange.upperBound ? L.statusChargingToFull : L.statusCharging(limit.percentText)
        case let .holding(limit): L.statusHolding(limit.percentText)
        case .resting: L.statusResting
        case let .draining(limit): L.statusDraining(limit.percentText)
        case let .usingBattery(limit): L.statusUsingBattery(limit.percentText)
        case .heatPaused: L.statusHeatPaused
        case .calibrating: L.statusCalibrating
        case .onBattery: L.statusOnBattery
        case .full: L.statusFull
        case .notCharging: L.statusNotCharging
        }
    }

    var symbol: String {
        switch self {
        case .charging: "bolt.fill"
        case .holding: "pause.fill"
        case .resting: "leaf.fill"
        case .draining, .usingBattery: "arrow.down"
        case .heatPaused: "flame.fill"
        case .calibrating: "arrow.clockwise"
        case .onBattery: "battery.100percent"
        case .full: "checkmark"
        case .notCharging: "powerplug.fill"
        }
    }

    var accent: GlyphTint? {
        switch self {
        case .charging: .green
        case .resting: .teal
        case .draining, .usingBattery: .yellow
        case .heatPaused: .orange
        case .calibrating: .purple
        default: nil
        }
    }

    var tint: NSColor? { accent?.color }

    var statusSymbol: StatusSymbol? {
        switch self {
        case .charging: .charging
        case .holding, .full, .notCharging: .limit
        case .resting: .resting
        case .draining, .usingBattery: .usingBattery
        case .heatPaused: .cooling
        case .calibrating: .calibrating
        case .onBattery: nil
        }
    }

    var target: Int? {
        switch self {
        case let .charging(limit), let .draining(limit), let .usingBattery(limit): limit
        default: nil
        }
    }
}

extension StatusSymbol {
    var title: String {
        switch self {
        case .charging: L.symbolCharging
        case .limit: L.symbolLimit
        case .resting: L.symbolResting
        case .usingBattery: L.symbolUsingBattery
        case .cooling: L.symbolCooling
        case .calibrating: L.symbolCalibrating
        }
    }
}

extension EnergyMode {
    var title: String {
        switch self {
        case .automatic: L.energyAutomatic
        case .low: L.energyLow
        case .high: L.energyHigh
        }
    }
}
