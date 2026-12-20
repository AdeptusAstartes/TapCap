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
            Label(self.documentViewModel.outputsSummary, systemImage: "square.stack")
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
            Label(self.devicesViewModel.selected?.name ?? "No Device", systemImage: Self.symbol(platform: self.devicesViewModel.selected?.platform))
                .labelStyle(.titleAndIcon)
        }
        .fixedSize()
        .disabled(self.recordingViewModel.isBusy)
        .help("The simulator or emulator to record")
        .accessibilityIdentifier("Device")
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
