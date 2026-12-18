import SwiftUI

@available(macOS 27.3, *)
struct IslandPane: View {
    @Environment(Preferences.self) private var prefs

    private let island = IslandController.shared

    var body: some View {
        @Bindable var prefs = prefs
        Form {
            Section {
                IslandPreview(state: island.preview)
                    .opacity(prefs.islandEnabled ? 1 : 0.4)
                    .animation(.smooth(duration: 0.2), value: prefs.islandEnabled)
            }
            Section {
                Toggle(L.islandEnabled, isOn: $prefs.islandEnabled)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Group {
                    Toggle(L.islandAlwaysVisible, isOn: $prefs.islandAlwaysVisible)
                    Picker(L.islandValue, selection: $prefs.islandValue) {
                        Text(L.valuePercent).tag(IslandValue.percent)
                        Text(L.valueTime).tag(IslandValue.time)
                        Text(L.valuePower).tag(IslandValue.power)
                    }
                }
                .disabled(!prefs.islandEnabled)
            } footer: {
                footer(L.islandFooter)
            }
            Section {
                Toggle(L.islandControls, isOn: $prefs.islandControls)
            } footer: {
                footer(L.controlsFooter)
            }
            .disabled(!prefs.islandEnabled)
            Section {
                ForEach(IslandAlert.allCases, id: \.self) { alert in
                    Toggle(alert.title, isOn: binding(for: alert))
                }
            } header: {
                Text(L.alertsHeader)
            } footer: {
                footer(L.alertsFooter)
            }
            .disabled(!prefs.islandEnabled)
        }
        .formStyle(.grouped)
    }

    private var problem: String? {
        guard prefs.islandEnabled else { return nil }
        if !island.isAllowed { return L.islandDenied }
        return island.isWaitingForFocus ? L.islandWaiting : nil
    }

    private func binding(for alert: IslandAlert) -> Binding<Bool> {
        Binding {
            prefs.islandAlerts.contains(alert)
        } set: { enabled in
            if enabled {
                prefs.islandAlerts.insert(alert)
            } else {
                prefs.islandAlerts.remove(alert)
            }
        }
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@available(macOS 27.3, *)
private struct IslandPreview: View {
    let state: IslandState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    IslandBattery(state: state)
                    Spacer(minLength: 72)
                    IslandValueText(state: state)
                }
                .padding(.horizontal, 14)
                .frame(width: 236, height: 32)
                .background(.black, in: Capsule())
                IslandRing(state: state)
                    .frame(width: 32, height: 32)
                    .background(.black, in: Circle())
            }
            IslandCard(state: state)
                .frame(width: 380)
                .background(.black, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L.islandPreview)
    }
}

extension IslandAlert {
    var title: String {
        switch self {
        case .limitReached: L.alertLimit
        case .heatPaused: L.alertHeat
        case .calibrating: L.alertCalibration
        }
    }
}
