//
//  NearbyImageRotationTests.swift
//  RewindTests
//

@testable import Rewind
import Testing

struct NearbyImageRotationTests {
  @Test(arguments: [2, 4, 30])
  func slotsWalkThroughAllImagesAndSizesDiffer(count: Int) throws {
    let origin = Coordinate(latitude: 48.85, longitude: 2.35)
    let images = (1...count).map { cid in
      Network.Image(
        cid: cid,
        file: "",
        title: "",
        dir: nil,
        geo: [origin.latitude, origin.longitude],
        year: 1900,
        year2: nil,
      )
    }
    func pick(slot: Int, offset: Int) throws -> Int {
      try #require(images.shuffled().rotationPick(
        near: origin,
        preferredRadius: 1000,
        slot: slot,
        offset: offset,
      )).cid
    }

    let shown = try Set((0..<count).map { try pick(slot: 1_000_000 + $0, offset: 0) })
    #expect(shown.count == count)
    #expect(try pick(slot: 7, offset: 0) != pick(slot: 7, offset: 1))
  }
}
