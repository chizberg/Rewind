//
//  NearbyImageRotation.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 1. 1. 2027.
//

import CoreLocation

extension [Network.Image] {
  func rotationPick(
    near coordinate: Coordinate,
    preferredRadius: CLLocationDistance,
    slot: Int,
    offset: Int,
  ) -> Network.Image? {
    let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
    let close = filter {
      let found = Coordinate($0.geo)
      let location = CLLocation(latitude: found.latitude, longitude: found.longitude)
      return origin.distance(from: location) <= preferredRadius
    }
    return (close.isEmpty ? self : close).rotationPick(slot: slot, offset: offset)
  }

  func rotationPick(slot: Int, offset: Int) -> Network.Image? {
    let candidates = sorted { $0.cid < $1.cid }
    guard !candidates.isEmpty else { return nil }
    return candidates[(slot + offset) % candidates.count]
  }
}
