//
//  NearbyImageProvider.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import CoreLocation
import Foundation
import UIKit
import VGSL
import WidgetKit

struct NearbyImageProvider: TimelineProvider {
  func placeholder(in context: Context) -> WidgetImageEntry {
    sampleEntry(in: context)
  }

  func getSnapshot(in context: Context, completion: @escaping (WidgetImageEntry) -> Void) {
    guard !context.isPreview else {
      completion(sampleEntry(in: context))
      return
    }
    Task {
      await completion(makeEntry(in: context))
    }
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<WidgetImageEntry>) -> Void,
  ) {
    Task {
      let entry = await makeEntry(in: context)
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

  private func makeEntry(in context: Context) async -> WidgetImageEntry {
    do {
      let coordinate = try await WidgetLocationLoader.load()
      guard let image = try await loadImage(near: coordinate, in: context) else {
        return WidgetImageEntry(date: .now, content: .unavailable(.nothingNearby))
      }
      return WidgetImageEntry(date: .now, content: .image(image))
    } catch WidgetLocationError.notAuthorized {
      return WidgetImageEntry(date: .now, content: .unavailable(.noLocation))
    } catch WidgetLocationError.unavailable {
      return WidgetImageEntry(date: .now, content: .unavailable(.locationUnavailable))
    } catch {
      return WidgetImageEntry(date: .now, content: .unavailable(.loadingFailed))
    }
  }

  private func loadImage(
    near coordinate: Coordinate,
    in context: Context,
  ) async throws -> WidgetImage? {
    let found = try await requestPerformer.perform(
      request: .nearestImages(coordinate: coordinate, radius: searchRadius),
    )
    guard let picked = found.rotationPick(
      near: coordinate,
      preferredRadius: preferredRadius,
      slot: Int(Date.now.timeIntervalSince1970 / nextPhotoInterval),
      offset: NearbyImageWidget.families.firstIndex(of: context.family) ?? 0,
    ) else { return nil }
    let image = try await requestPerformer.perform(
      request: .image(path: picked.file, quality: .medium),
    )
    let fitted = image.downscaled(maxPixelArea: context.archivableImageArea)
    return await WidgetImage(
      info: picked,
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
      case .noLocation, .nothingNearby: nextPhotoInterval
      }
    }
  }
}

extension TimelineProviderContext {
  fileprivate var archivableImageArea: CGFloat {
    let scale = environmentVariants.displayScale?.min() ?? fallbackDisplayScale
    return displaySize.width * displaySize.height * scale * scale * maxImageToWidgetArea
  }
}

private let requestPerformer = RequestPerformer(
  urlRequestPerformer: URLSession(configuration: widgetSessionConfiguration).data,
)

private let widgetSessionConfiguration: URLSessionConfiguration = {
  let configuration = URLSessionConfiguration.default
  configuration.timeoutIntervalForRequest = 8
  configuration.timeoutIntervalForResource = 8
  return configuration
}()

private let searchRadius: CLLocationDistance = 10000
private let preferredRadius: CLLocationDistance = 1000
private let nextPhotoInterval: TimeInterval = 2 * 60 * 60
private let errorRetryInterval: TimeInterval = 30 * 60
private let maxImageToWidgetArea: CGFloat = 3
private let fallbackDisplayScale: CGFloat = 2
