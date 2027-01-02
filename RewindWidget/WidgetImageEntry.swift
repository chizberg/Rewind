//
//  WidgetImageEntry.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import SwiftUI
import UIKit
import WidgetKit

struct WidgetImage {
  var info: Network.Image
  var image: UIImage
  var titleStyle: ImageCardTitleStyle
}

enum WidgetImageUnavailability {
  case noLocation
  case locationUnavailable
  case nothingNearby
  case loadingFailed
  case noFavorites
}

struct WidgetImageEntry: TimelineEntry {
  enum Content {
    case image(WidgetImage)
    case unavailable(WidgetImageUnavailability)
  }

  var date: Date
  var content: Content
}

extension WidgetImageUnavailability {
  var message: LocalizedStringKey {
    switch self {
    case .noLocation: "No location access"
    case .locationUnavailable: "Location unavailable"
    case .nothingNearby: "Nothing here yet"
    case .loadingFailed: "No connection"
    case .noFavorites: "No favorites yet"
    }
  }

  var symbol: String {
    switch self {
    case .noLocation, .locationUnavailable: "location.slash"
    case .nothingNearby: "binoculars"
    case .loadingFailed: "wifi.slash"
    case .noFavorites: "star"
    }
  }
}

extension WidgetImage {
  static let sample = WidgetImage(
    info: Network.Image(
      cid: 0,
      file: "",
      title: String(localized: "Lyskovo village"),
      dir: nil,
      geo: [],
      year: 1894,
      year2: 1894,
    ),
    image: UIImage(resource: .demo),
    titleStyle: .dark,
  )
}
