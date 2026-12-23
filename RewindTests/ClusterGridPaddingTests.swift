//
//  ClusterGridPaddingTests.swift
//  RewindTests
//

import MapKit
@testable import Rewind
import Testing
import VGSL

struct ClusterGridPaddingTests {
  private let serverCellAtZoom12 = 0.036

  @Test func padsLeftAndTopByServerCellBelowZoom17() {
    let visible = region(44.8, 20.46, span: 0.06, 0.05)
    let request = Bounds(params(visible, zoom: 12).coordinates)
    let shown = Bounds(visible.geoJSONCoordinates)
    #expect(request.right.isApproximatelyEqualTo(shown.right))
    #expect(request.bottom.isApproximatelyEqualTo(shown.bottom))
    #expect(shown.left - request.left >= serverCellAtZoom12)
    #expect(request.top - shown.top >= serverCellAtZoom12)
  }

  @Test func keepsVisibleAreaFromZoom17() {
    let visible = region(44.8, 20.46, span: 0.004, 0.003)
    #expect(params(visible, zoom: 17).coordinates == visible.geoJSONCoordinates)
  }

  @Test func paddingStopsAtAntimeridian() {
    let visible = region(60, -165, span: 10, 25)
    let request = Bounds(params(visible, zoom: 5).coordinates)
    let shown = Bounds(visible.geoJSONCoordinates)
    #expect(request.left.isApproximatelyEqualTo(-180))
    #expect(request.right.isApproximatelyEqualTo(shown.right))
  }

  @Test func paddingStaysBelowPole() {
    let visible = region(60, 0, span: 50, 60)
    let request = Bounds(params(visible, zoom: 3).coordinates)
    let shown = Bounds(visible.geoJSONCoordinates)
    #expect(request.top >= shown.top && request.top < 90)
  }

  private func region(
    _ latitude: Double,
    _ longitude: Double,
    span latitudeDelta: Double,
    _ longitudeDelta: Double,
  ) -> Region {
    Region(
      center: Coordinate(latitude: latitude, longitude: longitude),
      span: MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta),
    )
  }

  private func params(_ region: Region, zoom: Int) -> AnnotationLoadingParams {
    AnnotationLoadingParams(region: region, zoom: zoom, filters: .default)
  }
}

private struct Bounds {
  var left = Double.infinity
  var right = -Double.infinity
  var bottom = Double.infinity
  var top = -Double.infinity

  init(_ coordinates: [[Double]]) {
    for point in coordinates {
      left = min(left, point[0])
      right = max(right, point[0])
      bottom = min(bottom, point[1])
      top = max(top, point[1])
    }
  }
}
