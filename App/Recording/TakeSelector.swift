//
//  TakeSelector.swift
//  TapCap
//
//  Created on 12/18/26.
//

import TapCapCore
import SwiftUI

/// What a take puts out and what it's recorded on, as two menus in the toolbar: "Outputs" and the device. What's
/// recorded is picked in the sidebar. Record Take is beside them (`RecordTakeButton`).
struct TakeSelector: View {
    let documentViewModel: DocumentViewModel
    @Bindable var devicesViewModel: DevicesViewModel
    let recordingViewModel: RecordingViewModel
    @State private var isShowingOutputs = false

    var body: some View {
        HStack(spacing: 4) {
            self.outputsButton

            self.deviceMenu
        }
    }

    /// What a take puts out besides its own videos, in a popover that stays open while they're chosen.
    private var outputsButton: some View {
        Button {
            self.isShowingOutputs.toggle()
        } label: {
            Label {
                Text(self.documentViewModel.outputsSummary)
            } icon: {
                self.icon(symbol: "square.stack", isEnabled: true)
            }
            .labelStyle(.titleAndIcon)
        }
        .help("What each take puts out besides its own videos")
        .accessibilityIdentifier("Outputs")
        // macOS keeps a toolbar item's label from when it was made, so VoiceOver hears what's chosen now as its
        // value.
        .accessibilityValue(self.documentViewModel.outputsSummary)
        .popover(isPresented: self.$isShowingOutputs, arrowEdge: .bottom) {
            OutputsPopover(documentViewModel: self.documentViewModel)
        }
    }

    /// The simulator or emulator to record. It can't change during a take.
    private var deviceMenu: some View {
        Menu {
            if self.devicesViewModel.devices.isEmpty {
                Text("No \(DevicePlatform.deviceKinds(of: self.devicesViewModel.platforms)) running")
            }

            ForEach(self.devicesViewModel.devices, id: \.id) { device in
                Toggle(isOn: self.isSelected(device: device)) {
                    Label(device.name, systemImage: Self.symbol(platform: device.platform))
                }
            }
        } label: {
            Label {
                Text(self.devicesViewModel.selected?.name ?? "No Device")
            } icon: {
                self.icon(symbol: Self.symbol(platform: self.devicesViewModel.selected?.platform), isEnabled: !self.recordingViewModel.isBusy)
            }
            .labelStyle(.titleAndIcon)
        }
        .fixedSize()
        .disabled(self.recordingViewModel.isBusy)
        .help("The simulator or emulator to record")
        .accessibilityIdentifier("Device")
    }

    /// An icon in the accent color, or grey while its control is disabled. Palette keeps the color, which a menu's
    /// label otherwise drops; the symbol's inner parts (a phone's screen) are fainter, or it would be a solid block.
    private func icon(symbol: String, isEnabled: Bool) -> some View {
        let color = isEnabled ? Color.accentOnGlass : Color.secondary

        return Image(systemName: symbol)
            .symbolRenderingMode(.palette)
            .foregroundStyle(color, color.opacity(0.3), color.opacity(0.3))
    }

    private func isSelected(device: any Device) -> Binding<Bool> {
        return Binding(
            get: {
                return self.devicesViewModel.selectedID == device.id
            },
            set: { selected in
                if selected {
                    self.devicesViewModel.selectedID = device.id
                }
            }
        )
    }

    private static func symbol(platform: DevicePlatform?) -> String {
        switch platform {
        case .iOS:
            return "iphone"

        case .android:
            return "smartphone"

        case nil:
            return "iphone.slash"
        }
    }
}
