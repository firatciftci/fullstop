import AppKit

extension BatteryGlyph {
    @MainActor static func styled(percent: Int, limit: Int, status: ChargeStatus, label: String) -> NSImage? {
        let prefs = Preferences.shared
        let spec = GlyphSpec.current(percent: percent, status: status)
        let style = spec.style(showsBattery: prefs.showIcon, percentInside: prefs.showPercentage && prefs.percentInside)
        let glyph = image(percent: percent, limit: spec.showsLimit ? limit : nil, symbol: spec.symbol, style: style)
        glyph?.accessibilityDescription = label
        return glyph
    }
}

extension GlyphSpec {
    @MainActor static func current(percent: Int, status: ChargeStatus) -> Self {
        let prefs = Preferences.shared
        var tint = prefs.colorIcon ? status.accent ?? (percent <= 10 ? .red : nil) : nil
        if EnergySettings.shared.isLowPowerMode { tint = .yellow }
        return GlyphSpec(
            tint: tint, modern: prefs.iconStyle == .modern,
            symbol: status.statusSymbol.flatMap { prefs.statusSymbols.contains($0) ? $0.systemName : nil },
            symbolInside: prefs.symbolsInside, showsLimit: prefs.showLimitMarker)
    }
}
