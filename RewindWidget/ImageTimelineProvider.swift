//
//  ImageTimelineProvider.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import Foundation
import UIKit
import VGSL
import WidgetKit

struct ImageTimelineProvider: TimelineProvider {
  static let families: [WidgetFamily] = [
    .systemSmall,
    .systemMedium,
    .systemLarge,
    .systemExtraLarge
  ]

  let makeContent: (Context) async -> WidgetImageEntry.Content

  func placeholder(in context: Context) -> WidgetImageEntry {
    sampleEntry(in: context)
  }

  func getSnapshot(in context: Context, completion: @escaping (WidgetImageEntry) -> Void) {
    guard !context.isPreview else {
      completion(sampleEntry(in: context))
      return
    }
    Task {
      await completion(WidgetImageEntry(date: .now, content: makeContent(context)))
    }
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<WidgetImageEntry>) -> Void,
  ) {
    Task {
      let entry = await WidgetImageEntry(date: .now, content: makeContent(context))
      let nextReload = Date.now.addingTimeInterval(entry.reloadDelay)
      completion(Timeline(entries: [entry], policy: .after(nextReload)))
    }
  }

  private func sampleEntry(in context: Context) -> WidgetImageEntry {
    let sample = modified(WidgetImage.sample) {
      $0.image = $0.image.downscaled(maxPixelArea: context.archivableImageArea)
    }
    return WidgetImageEntry(date: .now, content: .image(sample))
  }
}

extension WidgetImage {
  static func load(
    info: Network.Image,
    in context: TimelineProviderContext,
  ) async throws -> WidgetImage {
    let image = try await widgetRequestPerformer.perform(
      request: .image(path: info.file, quality: .medium),
    )
    let fitted = image.downscaled(maxPixelArea: context.archivableImageArea)
    return await WidgetImage(
      info: info,
      image: fitted,
      titleStyle: ImageCardTitleStyle.measure(
        fitted,
        widthToHeight: context.displaySize.width / context.displaySize.height,
        captionFraction: 0.3,
      ),
    )
  }
}

extension WidgetImageEntry {
  fileprivate var reloadDelay: TimeInterval {
    switch content {
    case .image: nextPhotoInterval
    case let .unavailable(reason):
      switch reason {
      case .locationUnavailable, .loadingFailed: errorRetryInterval
      case .noLocation, .nothingNearby, .noFavorites: nextPhotoInterval
      }
    }
  }
}

extension TimelineProviderContext {
  var rotationSlot: Int {
    Int(Date.now.timeIntervalSince1970 / nextPhotoInterval)
  }

  var rotationOffset: Int {
    ImageTimelineProvider.families.firstIndex(of: family) ?? 0
  }

  fileprivate var archivableImageArea: CGFloat {
    let scale = environmentVariants.displayScale?.min() ?? fallbackDisplayScale
    return displaySize.width * displaySize.height * scale * scale * maxImageToWidgetArea
  }
}

let widgetRequestPerformer = RequestPerformer(
  urlRequestPerformer: URLSession(configuration: widgetSessionConfiguration).data,
)

private let widgetSessionConfiguration: URLSessionConfiguration = {
  let configuration = URLSessionConfiguration.default
  configuration.timeoutIntervalForRequest = 8
  configuration.timeoutIntervalForResource = 8
  return configuration
}()

private let nextPhotoInterval: TimeInterval = 2 * 60 * 60
private let errorRetryInterval: TimeInterval = 30 * 60
private let maxImageToWidgetArea: CGFloat = 3
private let fallbackDisplayScale: CGFloat = 2
