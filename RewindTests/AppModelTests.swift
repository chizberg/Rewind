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
}
