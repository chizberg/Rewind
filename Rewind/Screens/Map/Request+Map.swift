//
//  Request+Map.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 1. 1. 2027.
//

import Foundation

extension Network.Request {
  static func byBounds(
    zoom: Int,
    coordinates: [[Double]],
    startAt: TimeInterval,
    yearRange: ClosedRange<Int>,
    isPainting: Bool,
  ) -> Network.Request<([Network.Image], [Network.Cluster])> {
    Network.byBounds(
      zoom: zoom,
      coordinates: coordinates,
      startAt: startAt,
      yearRange: yearRange,
      isPainting: isPainting,
    )
  }
}

extension Network {
  fileprivate static func byBounds(
    zoom: Int,
    coordinates: [[Double]],
    startAt: TimeInterval,
    yearRange: ClosedRange<Int>,
    isPainting: Bool,
  ) -> Request<([Image], [Cluster])> {
    struct RawParams: Encodable {
      struct Geometry: Encodable {
        let type: String = "Polygon"
        let coordinates: [[[Double]]]
      }

      let z: Int
      let year: Int
      let year2: Int
      let isPainting: Bool
      let localWork: Bool
      let geometry: Geometry
      let startAt: TimeInterval
    }

    struct RawResponse: Decodable {
      struct ClusteredImages: Decodable {
        let photos: [Network.Image]?
        let clusters: [Network.Cluster]?
      }

      let result: ClusteredImages
    }

    return Request<([Image], [Cluster])>(
      makeURLRequest: {
        var components = makeBaseURLComponents()
        components.path = "/api2"
        let rawParams = RawParams(
          z: zoom,
          year: yearRange.lowerBound,
          year2: yearRange.upperBound,
          isPainting: isPainting,
          localWork: isLocalWork(zoom: zoom),
          geometry: .init(
            coordinates: [coordinates],
          ),
          startAt: startAt,
        )
        let paramsString = try String(data: JSONEncoder().encode(rawParams), encoding: .utf8)
        components.queryItems = [
          URLQueryItem(name: "method", value: "photo.getByBounds"),
          URLQueryItem(name: "params", value: paramsString),
        ]
        return URLRequest(url: components.url!)
      },
      parseResult: { data in
        let raw = try JSONDecoder().decode(RawResponse.self, from: data)
        return (raw.result.photos ?? [], raw.result.clusters ?? [])
      },
    )
  }
}
