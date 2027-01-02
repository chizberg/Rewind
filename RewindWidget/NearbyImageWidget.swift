//
//  NearbyImageWidget.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import CoreLocation
import SwiftUI
import WidgetKit

struct NearbyImageWidget: Widget {
  let kind = WidgetKind.nearbyImage

  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: kind,
      provider: ImageTimelineProvider(makeContent: Self.makeContent),
    ) { entry in
      WidgetView(entry: entry)
    }
    .configurationDisplayName("Photos around you")
    .description("An old photo taken near you.")
    .supportedFamilies(ImageTimelineProvider.families)
    .contentMarginsDisabled()
  }

  private static func makeContent(
    in context: TimelineProviderContext,
  ) async -> WidgetImageEntry.Content {
    do {
      let coordinate = try await WidgetLocationLoader.load()
      let found = try await widgetRequestPerformer.perform(
        request: .nearestImages(coordinate: coordinate, radius: searchRadius),
      )
      guard let picked = found.rotationPick(
        near: coordinate,
        preferredRadius: preferredRadius,
        slot: Int(Date.now.timeIntervalSince1970 / nextPhotoInterval),
        offset: ImageTimelineProvider.families.firstIndex(of: context.family) ?? 0,
      ) else { return .unavailable(.nothingNearby) }
      return try await .image(WidgetImage.load(info: picked, in: context))
    } catch WidgetLocationError.notAuthorized {
      return .unavailable(.noLocation)
    } catch WidgetLocationError.unavailable {
      return .unavailable(.locationUnavailable)
    } catch {
      return .unavailable(.loadingFailed)
    }
  }
}

private let searchRadius: CLLocationDistance = 10000
private let preferredRadius: CLLocationDistance = 1000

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
