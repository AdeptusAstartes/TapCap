//
//  MissingToolBanner.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// Says that the open flow can't be recorded until a tool is installed, and where to get it. It goes
/// away by itself once the tool is there.
struct MissingToolBanner: View {
    let tool: MissingTool

    var body: some View {
        HStack {
            Label("\(self.tool.name) isn't installed. TapCap needs it to record this flow.", systemImage: "exclamationmark.triangle")
                .frame(maxWidth: .infinity, alignment: .leading)

            Link("Get \(self.tool.name)…", destination: self.tool.installPage)
        }
        .font(.callout)
        .padding(10)
        .background(.orange.opacity(0.18))
    }
}

#Preview("Maestro is missing") {
    MissingToolBanner(tool: MissingTool(name: "Maestro", installPage: Maestro.installPage))
        .frame(width: 700)
}
