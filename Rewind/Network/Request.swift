//
//  Request.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 02.02.2025.
//

import Foundation
import UIKit

enum Network {} // namespace only

extension Network {
  struct Request<Response> {
    let makeURLRequest: () throws -> URLRequest
    let parseResult: (Data) throws -> Response
  }
}

extension Network.Request {
  // TODO: more aestetically pleasing extensions
  static func imageDetails(cid: Int) -> Network.Request<Network.ImageDetails> {
    Network.imageDetails(cid: cid)
  }

  static func image(path: String, quality: ImageQuality) -> Network.Request<UIImage> {
    Network.image(path: path, quality: quality)
  }
}

func makeBaseURLComponents() -> URLComponents {
  var components = URLComponents()
  components.scheme = "https"
  components.host = "api.pastvu.com"
  return components
}

func isLocalWork(zoom: Int) -> Bool {
  zoom >= 17
}

extension Network {
  fileprivate static func imageDetails(cid: Int) -> Request<ImageDetails> {
    struct RawParams: Encodable {
      let cid: Int
    }

    struct RawResponse: Decodable {
      struct Result: Decodable {
        let photo: ImageDetails
      }

      let result: Result
    }

    return Request<ImageDetails>(
      makeURLRequest: {
        var components = makeBaseURLComponents()
        components.path = "/api2"
        let rawParams = RawParams(cid: cid)
        let paramsString = try String(data: JSONEncoder().encode(rawParams), encoding: .utf8)
        components.queryItems = [
          URLQueryItem(name: "method", value: "photo.giveForPage"),
          URLQueryItem(name: "params", value: paramsString),
        ]
        return URLRequest(url: components.url!)
      },
      parseResult: { data in
        let raw = try JSONDecoder().decode(RawResponse.self, from: data)
        return raw.result.photo
      },
    )
  }

  fileprivate static func image(path: String, quality: ImageQuality) -> Request<UIImage> {
    // path contains unexpected query parameters, we have to remove them
    func dropUnexpectedQueryItems(from path: String) -> String {
      guard var urlComponents = URLComponents(string: path) else {
        return path
      }
      urlComponents.query = nil
      return urlComponents.string ?? path
    }
    return Request<UIImage>(
      makeURLRequest: {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "img.pastvu.com"
        let clearPath = dropUnexpectedQueryItems(from: path)
        components.path = "/\(quality.linkParam)/\(clearPath)"
        return URLRequest(url: components.url!)
      },
      parseResult: { data in
        // UIImage(data:) would apply the EXIF orientation, and the full-size
        // variant carries a stale one: its pixels are already upright, and the
        // watermark is spliced onto their bottom edge
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
          throw NetworkError.parsingFailure(desc: "Image decoding error")
        }
        return UIImage(cgImage: cgImage)
      },
    )
  }
}
