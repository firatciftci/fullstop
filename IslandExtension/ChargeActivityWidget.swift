import SwiftUI
import WidgetKit

@main
struct IslandBundle: WidgetBundle {
    var body: some Widget {
        ChargeActivityWidget()
    }
}

struct ChargeActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ChargeActivityAttributes.self) { context in
            IslandCard(state: context.state)
                .activityBackgroundTint(.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
                .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandSummary(state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandEstimate(state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandDetails(state: context.state)
                        .padding(.top, 10)
                }
            } compactLeading: {
                IslandBattery(state: context.state)
            } compactTrailing: {
                IslandValueText(state: context.state)
            } minimal: {
                IslandRing(state: context.state)
            }
            .contentMargins(.horizontal, 22, for: .expanded)
            .contentMargins(.vertical, 16, for: .expanded)
            .keylineTint(context.state.accent)
            .widgetURL(ChargeActivityAttributes.panelURL)
        }
    }
}
