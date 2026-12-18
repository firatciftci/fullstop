import AppIntents
import SwiftUI

@available(macOS 27.3, *)
typealias IslandState = ChargeActivityAttributes.ContentState

@available(macOS 27.3, *)
struct IslandBattery: View {
    let state: IslandState
    var scale = 1.0

    var body: some View {
        if let glyph = BatteryGlyph.image(
            percent: state.percent, limit: state.showsLimit ? state.limit : nil, symbol: state.glyph.symbol,
            style: state.glyph.style(showsBattery: true, percentInside: false))
        {
            Image(nsImage: glyph.rasterized(scale: 3 * scale))
                .renderingMode(glyph.isTemplate ? .template : .original)
                .resizable()
                .frame(width: glyph.size.width * scale, height: glyph.size.height * scale)
                .foregroundStyle(.primary)
                .accessibilityHidden(true)
        }
    }
}

@available(macOS 27.3, *)
struct IslandValueText: View {
    let state: IslandState

    var body: some View {
        content
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(state.accent)
            .lineLimit(1)
            .multilineTextAlignment(.trailing)
    }

    @ViewBuilder private var content: some View {
        switch state.value {
        case .percent:
            Text(state.percent.percentText)
        case .time:
            if let end = state.end, end > .now {
                Text(timerInterval: Date.now...end, countsDown: true)
            } else {
                Text(state.percent.percentText)
            }
        case .power:
            Text(state.hasPowerFlow ? state.watts.signedWattsText : state.percent.percentText)
        }
    }
}

@available(macOS 27.3, *)
struct IslandRing: View {
    let state: IslandState
    var size: CGFloat = 20

    private let lineWidth: CGFloat = 2.5

    var body: some View {
        ZStack {
            Circle()
                .stroke(.primary.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: state.fraction)
                .stroke(state.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if state.showsLimit {
                Capsule()
                    .fill(.primary)
                    .frame(width: 1.5, height: lineWidth * 2)
                    .offset(y: -(size - lineWidth) / 2)
                    .rotationEffect(.degrees(Double(state.limit) * 3.6))
            }
            if let symbol = state.glyph.symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(state.accent)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel([state.percent.percentText, state.title].joined(separator: ", "))
    }
}

@available(macOS 27.3, *)
struct IslandTrack: View {
    let state: IslandState
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let limitX = width * Double(state.limit) / 100
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.primary.opacity(0.14))
                if let floor = state.floor, state.hasLimit {
                    let floorX = width * Double(floor) / 100
                    Rectangle()
                        .fill(state.accent.opacity(0.28))
                        .frame(width: max(limitX - floorX, 0))
                        .offset(x: floorX)
                }
                Rectangle()
                    .fill(state.accent.gradient)
                    .frame(width: width * state.fraction)
                if state.showsLimit {
                    Hatching(spacing: 4, lineWidth: 1)
                        .foregroundStyle(.primary.opacity(0.16))
                        .frame(width: width - limitX)
                        .offset(x: limitX)
                }
            }
            .clipShape(Capsule())
            .overlay(alignment: .leading) {
                if state.showsLimit {
                    Capsule()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1)
                        .frame(width: 3, height: height + 6)
                        .offset(x: limitX - 1.5)
                }
            }
        }
        .frame(height: height)
        .padding(.vertical, 3)
        .accessibilityHidden(true)
    }
}

@available(macOS 27.3, *)
struct IslandSummary: View {
    let state: IslandState

    var body: some View {
        HStack(spacing: 12) {
            IslandBattery(state: state, scale: 1.6)
            Text(state.percent.percentText)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(state.percent)))
        }
        .accessibilityElement(children: .combine)
    }
}

@available(macOS 27.3, *)
struct IslandEstimate: View {
    let state: IslandState

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if let end = state.end, let target = state.target, end > .now {
                Text(timerInterval: Date.now...end, countsDown: true)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(state.accent)
                Text(IslandText.untilLimit(target.percentText))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            } else if state.hasPowerFlow || !state.hasLimit {
                Text(state.watts.signedWattsText)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(state.accent)
                Text(IslandText.battery)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                Text(state.limit.percentText)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(state.accent)
                Text(IslandText.limit)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

@available(macOS 27.3, *)
struct IslandDetails: View {
    let state: IslandState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                if let symbol = state.glyph.symbol {
                    Image(systemName: symbol)
                        .foregroundStyle(state.accent)
                        .accessibilityHidden(true)
                }
                Text(state.title)
                    .fontWeight(.semibold)
                if let detail = state.detail {
                    Text(detail)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 14))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .accessibilityElement(children: .combine)
            IslandTrack(state: state)
            if !state.actions.isEmpty {
                HStack(spacing: 10) {
                    ForEach(state.actions, id: \.self) { action in
                        Button(intent: IslandActionIntent(action)) {
                            Label(action.title, systemImage: action.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .tint(action.color)
                    }
                }
            }
        }
        .frame(minWidth: 380)
    }
}

@available(macOS 27.3, *)
struct IslandCard: View {
    let state: IslandState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                IslandSummary(state: state)
                Spacer()
                IslandEstimate(state: state)
            }
            IslandDetails(state: state)
        }
        .padding(16)
    }
}
