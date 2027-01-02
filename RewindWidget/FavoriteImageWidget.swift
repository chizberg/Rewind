//
//  FavoriteImageWidget.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 2. 1. 2027.
//

import SwiftUI
import VGSL
import WidgetKit

struct FavoriteImageWidget: Widget {
  let kind = WidgetKind.favoriteImage

  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: kind,
      provider: ImageTimelineProvider(makeContent: Self.makeContent),
    ) { entry in
      WidgetView(entry: entry)
    }
    .configurationDisplayName("Favorites")
    .description("A photo from your favorites.")
    .supportedFamilies(ImageTimelineProvider.families)
    .contentMarginsDisabled()
  }

  private static func makeContent(
    in context: TimelineProviderContext,
  ) async -> WidgetImageEntry.Content {
    let favorites = UserDefaults(suiteName: FavoritesWidgetCopy.suiteName)?
      .makeCodableField(key: FavoritesWidgetCopy.key, default: [Network.Image]())
      .value ?? []
    guard let picked = favorites.rotationPick(
      slot: context.rotationSlot,
      offset: context.rotationOffset,
    ) else { return .unavailable(.noFavorites) }
    do {
      return try await .image(WidgetImage.load(info: picked, in: context))
    } catch {
      return .unavailable(.loadingFailed)
    }
  }
}
