//
//  NearbyImageWidget.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import SwiftUI
import WidgetKit

struct NearbyImageWidget: Widget {
  static let families: [WidgetFamily] = [
    .systemSmall,
    .systemMedium,
    .systemLarge,
    .systemExtraLarge
  ]

  let kind = "NearbyImageWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: NearbyImageProvider()) { entry in
      WidgetView(entry: entry)
    }
    .configurationDisplayName("Photos around you")
    .description("An old photo taken near you.")
    .supportedFamilies(Self.families)
    .contentMarginsDisabled()
  }
}

#if DEBUG
#Preview("small", as: .systemSmall) {
  NearbyImageWidget()
} timeline: {
  WidgetImageEntry(date: .now, content: .image(.sample))
  WidgetImageEntry(date: .now, content: .unavailable(.noLocation))
}

#Preview("large", as: .systemLarge) {
  NearbyImageWidget()
} timeline: {
  WidgetImageEntry(date: .now, content: .image(.mock))
  WidgetImageEntry(date: .now, content: .unavailable(.nothingNearby))
}

extension WidgetImage {
  fileprivate static let mock = WidgetImage(
    info: Network.Image(
      cid: 1_959_860,
      file: "",
      title: "Celkový pohled na Staronovou synagogu v Josefově s kašnou",
      dir: nil,
      geo: [],
      year: 1890,
      year2: 1895,
    ),
    image: sample.image,
    titleStyle: .plain,
  )
}
#endif
