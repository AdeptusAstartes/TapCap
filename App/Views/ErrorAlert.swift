//
//  ErrorAlert.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// Shows an error in an alert, and clears it once it's been read.
private struct ErrorAlert: ViewModifier {
    @Binding var message: String?

    private var isShowing: Binding<Bool> {
        return Binding(
            get: {
                return self.message != nil
            },
            set: { showing in
                if !showing {
                    self.message = nil
                }
            }
        )
    }

    func body(content: Content) -> some View {
        content
            .alert(.appName, isPresented: self.isShowing) {
                Button(.commonOk) {
                    self.message = nil
                }
            } message: {
                Text(self.message ?? "")
            }
    }
}

extension View {

    /// Shows an alert while there's an error message.
    func errorAlert(message: Binding<String?>) -> some View {
        return self.modifier(ErrorAlert(message: message))
    }
}
