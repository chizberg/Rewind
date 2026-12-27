//
//  RewindRemotes.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 08.02.2025.
//

import Foundation
import MapKit

struct RewindRemotes {
  var annotations: Remote<AnnotationLoadingParams, ([Model.Image], [Model.Cluster])>
  var imageDetails: Remote<Int, Model.ImageDetails>
  var streetViewAvailability: Remote<Coordinate, StreetViewAvailability>
  var translate: Remote<TranslateParams, String>
  var colorizationManifest: Remote<Void, ColorizationManifest>
}

struct AnnotationLoadingParams {
  var zoom: Int
  var coordinates: [[Double]]
  var startAt: TimeInterval
  var filters: ImageRequestFilters

  init(
    region: Region,
    zoom: Int,
    filters: ImageRequestFilters,
  ) {
    self.zoom = zoom
    self.coordinates = region.paddedForClusterGrid(zoom: zoom).geoJSONCoordinates
    self.startAt = Date().timeIntervalSince1970
    self.filters = filters
  }
}

struct TranslateParams {
  var text: String
  var target: String
}

extension RewindRemotes {
  init(
    requestPerformer: RequestPerformer,
    imageLoader: ImageLoader,
    imageDetailsLoader: ImageDetailsLoader,
    connectionMonitor: ConnectionMonitor,
  ) {
    annotations = Remote { params in
      let (nis, ncs) = try await requestPerformer.perform(
        request: .byBounds(
          zoom: params.zoom,
          coordinates: params.coordinates,
          startAt: params.startAt,
          yearRange: params.filters.yearRange,
          isPainting: params.filters.imageKind == .painting,
        ),
      )
      let images = nis.map {
        let loadableImage = imageLoader.makeImage(path: $0.file)
        return Model.Image($0, image: loadableImage)
      }
      let clusters = ncs.map {
        let loadableImage = imageLoader.makeImage(path: $0.preview.file)
        return Model.Cluster(nc: $0, image: loadableImage)
      }
      return (images, clusters)
    }.monitored(by: connectionMonitor).exponentialBackoff()
    imageDetails = Remote { cid in
      try await imageDetailsLoader.load(cid: cid)
    }.monitored(by: connectionMonitor).exponentialBackoff()
    streetViewAvailability = Remote { coordinate in
      try await requestPerformer.perform(request: .streetViewAvailability(coordinate: coordinate))
    }.monitored(by: connectionMonitor)
    translate = Remote { params in
      try await requestPerformer.perform(request: .translate(params: params))
    }.monitored(by: connectionMonitor)
    colorizationManifest = Remote {
      try await requestPerformer.perform(request: .colorizationManifest())
    }.monitored(by: connectionMonitor).exponentialBackoff()
  }
}

extension Region {
  fileprivate func paddedForClusterGrid(zoom: Int) -> Region {
    guard !isLocalWork(zoom: zoom) else { return self }
    let cell = clusterCellSize * 360 / (256 * pow(2, Double(zoom)))
    let top = min(center.latitude + span.latitudeDelta / 2 + cell, 89)
    let bottom = center.latitude - span.latitudeDelta / 2
    let left = center.longitude - span.longitudeDelta / 2
    let paddedLeft = left < -180 ? left : max(left - cell, -180)
    let right = center.longitude + span.longitudeDelta / 2
    return Region(
      center: Coordinate(latitude: (top + bottom) / 2, longitude: (paddedLeft + right) / 2),
      span: MKCoordinateSpan(latitudeDelta: top - bottom, longitudeDelta: right - paddedLeft),
    )
  }
}

private let clusterCellSize = 105.0
