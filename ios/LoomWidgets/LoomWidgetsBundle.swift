//
//  LoomWidgetsBundle.swift
//  LoomWidgets
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct LoomWidgetsBundle: WidgetBundle {
    var body: some Widget {
        LoomLiveActivity()
    }
}

// MARK: - Live Activity

private enum Zinc {
    static let background = Color(red: 0x09 / 255, green: 0x09 / 255, blue: 0x0B / 255)
    static let foreground = Color(red: 0xFA / 255, green: 0xFA / 255, blue: 0xFA / 255)
    static let muted = Color(red: 0xA1 / 255, green: 0xA1 / 255, blue: 0xAA / 255)
}

struct LoomLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LoomActivityAttributes.self) { context in
            // Lock Screen / banner.
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(context.state.name)
                        .font(.subheadline)
                        .foregroundColor(Zinc.muted)
                        .lineLimit(1)
                    LoomTimerText(start: context.state.effectiveStart, size: 32)
                }
                Spacer()
                PauseButton(loomId: context.attributes.loomId)
            }
            .padding()
            .activityBackgroundTint(Zinc.background)
            .activitySystemActionForegroundColor(Zinc.foreground)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.name)
                        .font(.subheadline)
                        .foregroundColor(Zinc.muted)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    PauseButton(loomId: context.attributes.loomId)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LoomTimerText(start: context.state.effectiveStart, size: 28)
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundColor(Zinc.foreground)
            } compactTrailing: {
                LoomTimerText(start: context.state.effectiveStart, size: 12)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 64)
            } minimal: {
                Image(systemName: "timer").foregroundColor(Zinc.foreground)
            }
        }
    }
}

private struct LoomTimerText: View {
    let start: Date
    let size: CGFloat

    var body: some View {
        Text(timerInterval: start...Date.distantFuture, countsDown: false)
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .foregroundColor(Zinc.foreground)
            .multilineTextAlignment(.leading)
    }
}

private struct PauseButton: View {
    let loomId: String

    var body: some View {
        Button(intent: PauseLoomIntent(loomId: loomId)) {
            Image(systemName: "pause.fill")
                .font(.title2)
                .foregroundColor(Zinc.foreground)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pause")
    }
}
