//
//  Request+Widget.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 1. 1. 2027.
//

import CoreLocation
import Foundation

extension Network.Request {
  static func nearestImages(
    coordinate: Coordinate,
    radius: CLLocationDistance,
  ) -> Network.Request<[Network.Image]> {
    Network.nearestImages(coordinate: coordinate, radius: radius)
  }
}

extension Network {
  fileprivate static func nearestImages(
    coordinate: Coordinate,
    radius: CLLocationDistance,
  ) -> Request<[Image]> {
    struct RawParams: Encodable {
      let geo: [Double]
      let distance: CLLocationDistance
      let limit: Int
    }

    struct RawResponse: Decodable {
      struct Result: Decodable {
        let photos: [Network.Image]?
      }

      let result: Result
    }

    return Request<[Image]>(
      makeURLRequest: {
        var components = makeBaseURLComponents()
        components.path = "/api2"
        let rawParams = RawParams(
          geo: [coordinate.latitude, coordinate.longitude],
          distance: radius,
          limit: maxNearestImages,
        )
        let paramsString = try String(data: JSONEncoder().encode(rawParams), encoding: .utf8)
        components.queryItems = [
          URLQueryItem(name: "method", value: "photo.giveNearestPhotos"),
          URLQueryItem(name: "params", value: paramsString),
        ]
        return URLRequest(url: components.url!)
      },
      parseResult: { data in
        let raw = try JSONDecoder().decode(RawResponse.self, from: data)
        return raw.result.photos ?? []
      },
    )
  }
}

private let maxNearestImages = 30
