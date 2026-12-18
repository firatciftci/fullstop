import Foundation
import SwiftUI

extension Int {
    var percentText: String { (Double(self) / 100).formatted(.percent) }
}

extension Double {
    var wattsText: String {
        Measurement(value: self, unit: UnitPower.watts)
            .formatted(
                .measurement(
                    width: .abbreviated, usage: .asProvided,
                    numberFormatStyle: .number.precision(.fractionLength(abs(self) < 10 ? 1 : 0))))
    }

    var signedWattsText: String {
        switch self {
        case 0.05...: "+\(wattsText)"
        case ...(-0.05): "\u{2212}\(abs(self).wattsText)"
        default: 0.0.wattsText
        }
    }
}

nonisolated struct Hatching: Shape {
    var spacing: CGFloat = 5
    var lineWidth: CGFloat = 1.5

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += spacing
        }
        return path.strokedPath(StrokeStyle(lineWidth: lineWidth))
    }
}
