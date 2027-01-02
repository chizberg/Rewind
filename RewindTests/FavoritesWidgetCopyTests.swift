//
//  FavoritesWidgetCopyTests.swift
//  RewindTests
//

import Foundation
@testable import Rewind
import Testing
import UIKit
import VGSL

final class FavoritesWidgetCopyTests {
  private let suites = [UUID().uuidString, UUID().uuidString]
  private var source: UserDefaults { UserDefaults(suiteName: suites[0])! }
  private var shared: UserDefaults { UserDefaults(suiteName: suites[1])! }
  private var reloads = 0

  deinit {
    for suite in suites {
      UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }
  }

  private var copy: Property<[Network.Image]> {
    shared.makeCodableField(key: FavoritesWidgetCopy.key, default: [])
  }

  private func makeStorage() -> FavoritesStorage {
    FavoritesStorage(
      storage: source,
      widgetCopy: copy,
      reloadWidget: { [unowned self] in reloads += 1 },
      makeLoadableImage: { _ in LoadableUIImage { _ in UIImage() } },
    )
  }

  private func image(cid: Int, year2: Int?) -> Model.Image {
    Model.Image(
      Network.Image(
        cid: cid,
        file: "a/b/\(cid).jpg",
        title: "Title \(cid)",
        dir: "ne",
        geo: [50.08, 14.42],
        year: 1890,
        year2: year2,
      ),
      image: LoadableUIImage { _ in UIImage() },
    )
  }

  @Test func launchWithOldFavoritesWritesCopyAndLeavesSourceAsIs() throws {
    source.makeCodableField(key: "favorites", default: [Storage.Image]()).value = [
      image(cid: 7, year2: 1895),
      image(cid: 3, year2: nil),
    ].map { Storage.Image($0) }
    let sourceBefore = try #require(source.data(forKey: "favorites"))

    _ = makeStorage()

    #expect(source.data(forKey: "favorites") == sourceBefore)
    #expect(reloads == 1)
    let written = copy.value
    #expect(written.map(\.cid) == [7, 3])
    #expect(written[0].file == "a/b/7.jpg")
    #expect(written[0].title == "Title 7")
    #expect(written[0].year == 1890)
    #expect(written[0].year2 == 1895)
    #expect(written[1].year2 == 1890)
    #expect(written[0].geo == [50.08, 14.42])
    #expect(written[0].dir == "ne")
  }

  @Test func addingAndRemovingRewritesCopy() {
    let storage = makeStorage()
    storage.property.value = [image(cid: 1, year2: nil), image(cid: 2, year2: nil)]
    #expect(copy.value.map(\.cid) == [1, 2])
    storage.property.value = [image(cid: 2, year2: nil)]
    #expect(copy.value.map(\.cid) == [2])
    storage.property.value = []
    #expect(copy.value.isEmpty)
    #expect(reloads == 4)
  }

  @Test func corruptedCopyReadsAsEmpty() {
    let corrupted = Data("not json".utf8)
    shared.set(corrupted, forKey: FavoritesWidgetCopy.key)
    #expect(copy.value.isEmpty)
    #expect(shared.data(forKey: FavoritesWidgetCopy.key) == corrupted)
  }
}
