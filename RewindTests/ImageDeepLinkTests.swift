//
//  ImageDeepLinkTests.swift
//  RewindTests
//

import Foundation
@testable import Rewind
import Testing

struct ImageDeepLinkTests {
  @Test func urlRoundTripsThroughCid() {
    let url = ImageDeepLink.url(cid: 1_959_860)
    #expect(url.absoluteString == "rewind://image/1959860")
    #expect(ImageDeepLink.cid(from: url) == 1_959_860)
  }

  @Test func foreignURLsHaveNoCid() throws {
    let foreign = [
      "https://pastvu.com/p/1959860",
      "rewind://settings/1959860",
      "rewind://image/not-a-number",
      "rewind://image/-5",
      "rewind://image",
    ]
    for string in foreign {
      let url = try #require(URL(string: string))
      #expect(ImageDeepLink.cid(from: url) == nil)
    }
  }
}
