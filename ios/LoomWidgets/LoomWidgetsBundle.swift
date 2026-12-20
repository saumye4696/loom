//
//  LoomWidgetsBundle.swift
//  LoomWidgets
//
//  Created by Saumye Mehrotra on 20/12/26.
//

import WidgetKit
import SwiftUI

@main
struct LoomWidgetsBundle: WidgetBundle {
    var body: some Widget {
        // Placeholder until Task 7 adds the Loom Live Activity widget here.
        PlaceholderWidget()
    }
}

/// Keeps the bundle compiling. It declares no sizes, so it never shows in the
/// widget gallery. Task 7 replaces it with the real Live Activity widget.
struct PlaceholderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LoomPlaceholder", provider: PlaceholderProvider()) { _ in
            EmptyView()
        }
        .supportedFamilies([])
    }
}

struct PlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry { SimpleEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> Void) {
        completion(SimpleEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> Void) {
        completion(Timeline(entries: [SimpleEntry(date: .now)], policy: .never))
    }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
}
