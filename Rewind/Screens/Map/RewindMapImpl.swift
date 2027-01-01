//
//  RewindMapImpl.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 03.02.2025.
//

import MapKit
import SwiftUI
import VGSL

@MainActor
final class RewindMapImpl: RewindMap {
  var events: Signal<Event>

  var view: UIView {
    map
  }

  var size: CGSize { view.bounds.size }
  var fullWidthRegion: Region {
    let margins = modified(map.layoutMargins) {
      $0.left = 0
      $0.right = 0
    }
    return map.convert(map.bounds.inset(by: margins), toRegionFrom: map)
  }

  var visibleAnnotations: [MKAnnotation] {
    map.annotations.filter {
      map.visibleMapRect.contains(MKMapPoint($0.coordinate))
    }
  }

  private let map: RewindMapView
  private let delegate: RewindMapDelegate
  private let defaultMargins: NSDirectionalEdgeInsets

  init(
    settings: ObservableVariable<SettingsState>,
    filters: ObservableVariable<ImageRequestFilters>,
  ) {
    map = RewindMapView()
    map.region = initialRegion
    defaultMargins = modified(map.directionalLayoutMargins) { $0.bottom = 0 }

    delegate = RewindMapDelegate(
      gradientScheme: settings.gradientScheme,
      maxYearRange: filters.imageKind.skipRepeats().map(\.maxRange)
    )
    map.delegate = delegate

    events = Signal.merge(
      map.events,
      delegate.events,
    )
  }

  func annotationView(cid: Int) -> UIView? {
    map.annotations.first { annotation in
      switch annotation {
      case let image as Annotation<Model.Image>: image.value.cid == cid
      case let cluster as Annotation<Model.Cluster>: cluster.value.preview.cid == cid
      default: false
      }
    }.flatMap(map.view(for:))
  }

  func annotationView(localClusterID: UUID) -> UIView? {
    map.annotations.first { annotation in
      (annotation as? Annotation<Model.LocalCluster>)?.value.id == localClusterID
    }.flatMap(map.view(for:))
  }

  func annotationView(clusterWith cid: Int) -> UIView? {
    map.annotations.first { annotation in
      (annotation as? MKClusterAnnotation)?.memberAnnotations.contains { member in
        (member as? Annotation<Model.Image>)?.value.cid == cid
      } ?? false
    }.flatMap(map.view(for:)) ?? annotationView(cid: cid)
  }

  func add(annotations: [MKAnnotation]) {
    map.addAnnotations(annotations)
    debugLog(
      "map view: added \(annotations.count), total \(map.annotations.count { !($0 is MKUserLocation) })"
    )
  }

  func remove(annotations: [MKAnnotation]) async {
    await withCheckedContinuation { continuation in
      remove(annotations: annotations) {
        continuation.resume()
      }
    }
  }

  func clear() async {
    await remove(
      annotations: map.annotations.filter { !($0 is MKUserLocation) },
    )
  }

  func deselectAnnotations() {
    map.selectedAnnotations = []
  }

  func set(region: Region, animated: Bool) {
    map.setRegion(region, animated: animated)
  }

  func apply(mapType: MapType) {
    guard map.mapType != mapType.mkMapType else { return }
    map.mapType = mapType.mkMapType
  }

  func update(insets: NSDirectionalEdgeInsets) {
    let oldLeading = map.directionalLayoutMargins.leading
    map.directionalLayoutMargins = NSDirectionalEdgeInsets(
      top: defaultMargins.top + insets.top,
      leading: defaultMargins.leading + insets.leading,
      bottom: defaultMargins.bottom + insets.bottom,
      trailing: defaultMargins.trailing + insets.trailing,
    )
    map.layoutIfNeeded()
    if map.directionalLayoutMargins.leading != oldLeading {
      Task { @MainActor [map, delegate] in delegate.regionChanged(in: map) }
    }
  }

  private func remove(annotations: [MKAnnotation], completion: @escaping Action) {
    debugLog("""
    map view: removing \(annotations.count), \
    \(Set(annotations.map(ObjectIdentifier.init))
      .subtracting(map.annotations.map(ObjectIdentifier.init)).count) of them not on map
    """)
    animateRemoval(
      annotations.compactMap { map.view(for: $0) },
      completion: { [weak self] _ in
        self?.map.removeAnnotations(annotations)
        debugLog(
          "map view: removed, total \(self?.map.annotations.count { !($0 is MKUserLocation) } ?? 0)"
        )
        completion()
      },
    )
  }
}

private final class RewindMapView: MKMapView, UIGestureRecognizerDelegate {
  typealias Event = RewindMapImpl.Event

  var events: Signal<Event> {
    pipe.signal
  }

  private let pipe = SignalPipe<Event>()

  override init(frame: CGRect) {
    super.init(frame: frame)

    showsUserLocation = true
    isPitchEnabled = false
    isRotateEnabled = false
    insetsLayoutMarginsFromSafeArea = false

    register(
      ImageAnnotationView.self,
      forAnnotationViewWithReuseIdentifier: ReuseIdentifier.image,
    )
    register(
      ClusterAnnotationView.self,
      forAnnotationViewWithReuseIdentifier: ReuseIdentifier.cluster,
    )
    register(
      MergedAnnotationView.self,
      forAnnotationViewWithReuseIdentifier: ReuseIdentifier.localCluster,
    )
    register(
      MergedAnnotationView.self,
      forAnnotationViewWithReuseIdentifier: ReuseIdentifier.mkCluster,
    )

    let pan = UIPanGestureRecognizer(
      target: self,
      action: #selector(handlePan(_:))
    )
    pan.delegate = self
    addGestureRecognizer(pan)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    softenTopEdgeEffect()
  }

  @objc
  func handlePan(_ recognizer: UIPanGestureRecognizer) {
    pipe.send(.userDragged(recognizer.location(in: self), frame))
  }

  func gestureRecognizer(
    _: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer,
  ) -> Bool {
    true
  }

  private func softenTopEdgeEffect() {
    guard #available(iOS 26.0, *) else { return }
    let key = "topEdgeEffect"
    let edgeEffect = interactions
      .compactMap { $0 as? NSObject }
      .first { $0.responds(to: NSSelectorFromString(key)) }?
      .value(forKey: key) as? UIScrollEdgeEffect
    edgeEffect?.style = .soft
  }
}

private final class RewindMapDelegate: NSObject, MKMapViewDelegate {
  typealias Event = RewindMapImpl.Event

  var events: Signal<Event> {
    pipe.signal
  }

  private let pipe = SignalPipe<Event>()
  private let gradientScheme: ObservableVariable<GradientScheme>
  private let maxYearRange: ObservableVariable<ClosedRange<Int>>

  init(
    gradientScheme: ObservableVariable<GradientScheme>,
    maxYearRange: ObservableVariable<ClosedRange<Int>>
  ) {
    self.gradientScheme = gradientScheme
    self.maxYearRange = maxYearRange
  }

  func mapView(_: MKMapView, didAdd views: [MKAnnotationView]) {
    animateAddition(views)
  }

  func mapView(_ mapView: MKMapView, regionDidChangeAnimated _: Bool) {
    regionChanged(in: mapView)
  }

  func regionChanged(in mapView: MKMapView) {
    pipe.send(.regionChanged(mapView.convert(
      mapView.bounds.inset(by: mapView.layoutMargins),
      toRegionFrom: mapView,
    )))
  }

  func mapView(_: MKMapView, didSelect view: MKAnnotationView) {
    pipe.send(.annotationSelected(view.annotation))
  }

  func mapView(_: MKMapView, didDeselect view: MKAnnotationView) {
    pipe.send(.annotationDeselected(view.annotation))
  }

  func mapView(
    _ mapView: MKMapView,
    viewFor annotation: any MKAnnotation,
  ) -> MKAnnotationView? {
    if annotation is Annotation<Model.Image> {
      guard let cell = mapView.dequeueReusableAnnotationView(
        withIdentifier: ReuseIdentifier.image,
      ) as? ImageAnnotationView else {
        assertionFailure()
        return nil
      }
      cell.subscribe(gradientScheme: gradientScheme, yearRange: maxYearRange)
      return cell
    } else if annotation is Annotation<Model.Cluster> {
      guard let cell = mapView.dequeueReusableAnnotationView(
        withIdentifier: ReuseIdentifier.cluster,
      ) as? ClusterAnnotationView else {
        assertionFailure()
        return nil
      }
      cell.subscribe(gradientScheme: gradientScheme, yearRange: maxYearRange)
      return cell
    } else if annotation is Annotation<Model.LocalCluster> {
      guard let cell = mapView.dequeueReusableAnnotationView(
        withIdentifier: ReuseIdentifier.localCluster,
      ) as? MergedAnnotationView else {
        assertionFailure()
        return nil
      }
      cell.subscribe(gradientScheme: gradientScheme, yearRange: maxYearRange)
      return cell
    } else if annotation is MKClusterAnnotation {
      guard let cell = mapView.dequeueReusableAnnotationView(
        withIdentifier: ReuseIdentifier.mkCluster,
      ) as? MergedAnnotationView else {
        return nil
      }
      cell.subscribe(gradientScheme: gradientScheme, yearRange: maxYearRange)
      return cell
    } else if annotation is MKUserLocation {
      return nil
    }
    assertionFailure("unknown annotation type: \(type(of: annotation))")
    return nil
  }
}

private enum ReuseIdentifier {
  static let image = "image"
  static let cluster = "cluster"
  static let localCluster = "localCluster"
  static let mkCluster = "mkCluster"
}

// europe and africa
private let initialRegion = Region(
  center: Coordinate(
    latitude: 15.908556,
    longitude: 15.796728,
  ),
  span: MKCoordinateSpan(
    latitudeDelta: 76.225,
    longitudeDelta: 76.225,
  ),
)
