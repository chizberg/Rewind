//
//  Request+Comparison.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 1. 1. 2027.
//

import Foundation

extension Network.Request {
  static func streetViewAvailability(coordinate: Coordinate) -> Network
    .Request<StreetViewAvailability> {
    Network.streetViewAvailability(coordinate: coordinate)
  }
}

extension Network {
  // https://developers.google.com/maps/documentation/streetview/metadata
  fileprivate static func streetViewAvailability(coordinate: Coordinate)
    -> Request<StreetViewAvailability> {
    struct Response: Decodable {
      enum Status: String, Decodable {
        case ok = "OK"
        case zeroResults = "ZERO_RESULTS"
        case notFound = "NOT_FOUND"
        case overQueryLimit = "OVER_QUERY_LIMIT"
        case requestDenied = "REQUEST_DENIED"
        case invalidRequest = "INVALID_REQUEST"
        case unknownError = "UNKNOWN_ERROR"
      }

      let status: Status
      let date: String?
    }

    func extractYear(date: String?) throws -> Int {
      guard let date else { throw HandlingError("Date is missing") }
      let s = date.trimmingCharacters(in: .whitespacesAndNewlines)
      guard
        let yearStr = s.split(
          separator: "-",
          maxSplits: 1,
          omittingEmptySubsequences: true,
        ).first,
        yearStr.allSatisfy(\.isNumber),
        let year = Int(yearStr)
      else {
        throw HandlingError("Invalid date format")
      }
      return year
    }

    return Request(
      makeURLRequest: {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.googleapis.com"
        components.path = "/maps/api/streetview/metadata"
        components.queryItems = [
          URLQueryItem(
            name: "location",
            value: "\(coordinate.latitude),\(coordinate.longitude)",
          ),
          URLQueryItem(
            name: "key",
            value: Secrets.googleApiKey,
          ),
        ]
        return URLRequest(url: components.url!)
      },
      parseResult: { data in
        let response = try JSONDecoder().decode(Response.self, from: data)
        if response.status == .ok {
          let year = try extractYear(date: response.date)
          return .available(year: year)
        } else {
          return .unavailable
        }
      },
    )
  }
}
