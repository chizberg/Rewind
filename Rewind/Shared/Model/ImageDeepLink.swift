//
//  ImageDeepLink.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import Foundation

enum ImageDeepLink {
  static func url(cid: Int) -> URL {
    var components = URLComponents()
    components.scheme = scheme
    components.host = host
    components.path = "/\(cid)"
    return components.url!
  }

  static func cid(from url: URL) -> Int? {
    guard url.scheme?.lowercased() == scheme, url.host?.lowercased() == host,
          let cid = Int(url.lastPathComponent), cid > 0 else { return nil }
    return cid
  }
}

private let scheme = "rewind"
private let host = "image"
