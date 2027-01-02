//
//  RandomImageWidget.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 2. 1. 2027.
//

import SwiftUI
import WidgetKit

struct RandomImageWidget: Widget {
  let kind = WidgetKind.randomImage

  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: kind,
      provider: ImageTimelineProvider(makeContent: Self.makeContent),
    ) { entry in
      WidgetView(entry: entry)
    }
    .configurationDisplayName("Random photo")
    .description("An old photo from anywhere in the world.")
    .supportedFamilies(ImageTimelineProvider.families)
    .contentMarginsDisabled()
  }

  private static func makeContent(
    in context: TimelineProviderContext,
  ) async -> WidgetImageEntry.Content {
    do {
      for cid in try await widgetRequestPerformer.perform(request: .randomImageIDs()) {
        let details = try await widgetRequestPerformer.perform(request: .imageDetails(cid: cid))
        if let info = details.geotaggedPhoto {
          return try await .image(WidgetImage.load(info: info, in: context))
        }
      }
      return .unavailable(.loadingFailed)
    } catch {
      return .unavailable(.loadingFailed)
    }
  }
}
