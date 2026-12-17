//
//  SettingsView.swift
//  Adept
//
//  Created on 12/17/26.
//

import SwiftUI

/// Adept ▸ Settings…
struct SettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    @State private var isShowingDelayHelp = false
    @State private var isShowingHideHelp = false

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    HStack {
                        Slider(value: self.$viewModel.liveViewDelay, in: SettingsViewModel.liveViewDelayRange, step: 0.05)
                            .frame(width: 200)

                        Text(self.delayText)
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("Live view delay")

                        Button {
                            self.isShowingDelayHelp = true
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("How the live view delay works")
                        .popover(isPresented: self.$isShowingDelayHelp, arrowEdge: .trailing) {
                            LiveViewDelayHelp()
                        }
                    }
                }

                Text("How far behind the simulator the Live Simulator runs during a take. Recorded videos aren't affected.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle(isOn: self.$viewModel.hidesSimulatorDuringAutomatedTakes) {
                    HStack(spacing: 6) {
                        Text("Hide the Simulator during automated takes")

                        Button {
                            self.isShowingHideHelp = true
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Why hide the Simulator")
                        .popover(isPresented: self.$isShowingHideHelp, arrowEdge: .trailing) {
                            HideSimulatorHelp()
                        }
                    }
                }
            } header: {
                Text("Live Simulator")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var delayText: String {
        if self.viewModel.liveViewDelay == 0 {
            return "No delay"
        }

        return "\(self.viewModel.liveViewDelay.formatted(.number.precision(.fractionLength(2)))) s"
    }
}

/// Hiding the Simulator explained.
private struct HideSimulatorHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hide the Simulator during automated takes")
                .font(.headline)

            Text("During a flow or UI test take, the Simulator window and the Live Simulator show the same screen. The Live Simulator also draws the touches, and with a live view delay it runs behind the Simulator window, which is distracting to watch side by side.")

            Text("With this on, Adept hides the Simulator (as ⌘H would) when an automated take starts, leaving just the Live Simulator, and shows it again when the take ends. It never hides it during manual takes, which need it.")
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 380)
    }
}

/// The live view delay explained: what it does, and what no delay and a delay each cost.
private struct LiveViewDelayHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Live view delay")
                .font(.headline)

            Text("During a take, the Live Simulator shows the simulator's screen with each touch drawn on it. Both reach Adept a moment after they happen: how long depends on your Mac and how busy it is, and it differs from touch to touch. So the Live Simulator is never exactly in step with the Simulator window.")

            Text("No delay")
                .font(.subheadline.weight(.semibold))

            Text("The screen shows as soon as it arrives, and each touch is drawn as soon as Adept learns of it, so it lands slightly after it really happened. Usually that's too little to notice. On a slow or busy Mac, touches can visibly lag what's on screen, and short taps can be cut off.")

            Text("A delay")
                .font(.subheadline.weight(.semibold))

            Text("Adept keeps the last moments of the screen and shows them that far behind, which gives each touch time to arrive. Every touch that arrives within the delay is drawn exactly when and where it happened; one that takes longer is drawn late. A longer delay keeps more of the screen in memory, and what you watch is further behind.")

            Text("Start with no delay. If touches in the Live Simulator look late or cut short, set a delay and raise it until they don't. Recorded videos always draw every touch exactly when and where it happened, whatever this is set to.")
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 380)
    }
}

#Preview {
    SettingsView(viewModel: SettingsViewModel())
}
