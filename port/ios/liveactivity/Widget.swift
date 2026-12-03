// SPDX-License-Identifier: GPL-3.0-or-later
// The Live Activity extension: the disc import's progress on the Lock Screen and Dynamic Island.
import ActivityKit
import SwiftUI
import WidgetKit

@main
struct OpenRACActivityBundle: WidgetBundle {
    var body: some Widget { ImportLiveActivity() }
}

struct ImportLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ImportAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                Label(context.attributes.title, systemImage: context.state.done ? (context.state.failed ? "xmark.circle" : "checkmark.circle") : "opticaldisc")
                    .font(.headline)
                Text(context.state.line).font(.caption).lineLimit(2)
                if !context.state.done { ProgressView().progressViewStyle(.linear) }
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading) {
                        Text(context.attributes.title).font(.headline)
                        Text(context.state.line).font(.caption).lineLimit(2)
                    }
                }
            } compactLeading: {
                Image(systemName: "opticaldisc")
            } compactTrailing: {
                Text(context.state.done ? (context.state.failed ? "Failed" : "Done") : "…")
            } minimal: {
                Image(systemName: "opticaldisc")
            }
        }
    }
}
