//
//  TakeSelector.swift
//  Adept
//
//  Created on 12/18/26.
//

import AdeptCore
import SwiftUI

/// What a take puts out and what it's recorded on, as two menus in the toolbar: "Outputs" and the device. What's
/// recorded is picked in the sidebar. Record Take is beside them (`RecordTakeButton`).
struct TakeSelector: View {
    @Bindable var devicesViewModel: DevicesViewModel
    let recordingViewModel: RecordingViewModel

    var body: some View {
        HStack(spacing: 4) {
            self.outputsMenu

            self.deviceMenu
        }
    }

    /// What a take puts out besides its own videos. The outputs aren't built yet.
    private var outputsMenu: some View {
        Menu {
            Section("Outputs") {
                Button("App Store Preview") {
                }
                .disabled(true)

                Button("Square") {
                }
                .disabled(true)

                Button("16:9") {
                }
                .disabled(true)
            }

            Divider()

            Button("Take Options…") {
            }
            .disabled(true)
        } label: {
            Label("Outputs", systemImage: "square.stack")
                .labelStyle(.titleAndIcon)
        }
        .fixedSize()
        .help("What each take puts out besides its own videos")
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
