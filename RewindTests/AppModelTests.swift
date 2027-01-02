//
//  AppModelTests.swift
//  RewindTests
//

import CoreLocation
@testable import Rewind
import Testing
import VGSL

@MainActor
struct AppModelTests {
  @Test func showOnMapSelectsMapPopsToRootAndFocuses() {
    var calls: [String] = []
    var focused: (Coordinate, Int)?
    let model = makeAppModel(
      imageDetailsFactory: { _, _ in fatalError() },
      searchModelFactory: { fatalError() },
      performMapAction: { action in
        if case let .focusOn(coordinate, zoom) = action {
          calls.append("focus")
          focused = (coordinate, zoom)
        }
      },
      onboardingViewModel: nil,
      settings: Property(initialValue: .default),
      requestAppStoreReview: {},
      checkConnection: {},
      pushScreen: { _ in },
      popToRoot: { calls.append("popToRoot") },
      openedScreens: .constant([]),
      loadImage: { _ in fatalError() },
    )
    let coordinate = CLLocationCoordinate2D(latitude: 55.75, longitude: 37.62)

    model(.selectTab(.favorites))
    model(.showOnMap(coordinate))

    #expect(model.state.selectedTab == .map)
    #expect(calls == ["popToRoot", "focus"])
    #expect(focused?.0.latitude == coordinate.latitude)
    #expect(focused?.0.longitude == coordinate.longitude)
    #expect(focused?.1 == 17)
  }

  @Test func openImagePushesOverMapAfterFocus() async {
    var calls: [String] = []
    let model = makeLinkModel(
      screens: { [] },
      calls: { calls.append($0) },
      loadImage: { _ in .mock }
    )

    model(.openImage(cid: 1))

    #expect(await eventually { calls == ["focus", "push"] })
  }

  @Test func openImageIsDroppedWhenScreensChangeDuringLoad() async {
    var screens: [Screen] = []
    var calls: [String] = []
    let model = makeLinkModel(screens: { screens }, calls: { calls.append($0) }, loadImage: { _ in
      screens = [makeListScreen()]
      return .mock
    })

    model(.openImage(cid: 1))
    await sleep(.milliseconds(300))

    #expect(calls.isEmpty)
  }

  @Test func failedOpenImageShowsAlert() async {
    var calls: [String] = []
    let model = makeLinkModel(screens: { [] }, calls: { calls.append($0) }, loadImage: { _ in
      throw URLError(.notConnectedToInternet)
    })

    model(.openImage(cid: 1))

    #expect(await eventually { model.state.alertModel != nil })
    #expect(calls.isEmpty)
  }

  private func makeLinkModel(
    screens: @escaping () -> [Screen],
    calls: @escaping (String) -> Void,
    loadImage: @escaping (Int) async throws -> Model.Image,
  ) -> AppModel {
    makeAppModel(
      imageDetailsFactory: { _, _ in makeListScreen() },
      searchModelFactory: { fatalError() },
      performMapAction: { if case .focusOn = $0 { calls("focus") } },
      onboardingViewModel: nil,
      settings: Property(initialValue: .default),
      requestAppStoreReview: {},
      checkConnection: {},
      pushScreen: { _ in calls("push") },
      popToRoot: {},
      openedScreens: Variable(screens),
      loadImage: loadImage,
    )
  }

  private func makeListScreen() -> Screen {
    Screen(.list(makeImageListModel(
      title: "",
      kind: .favorites,
      source: nil,
      images: [],
      listUpdates: .empty,
      imageDetailsFactory: { _, _ in fatalError() },
      sorting: nil,
      pushScreen: { _ in },
      isLastScreen: .constant(true),
    ).viewStore))
  }
}
