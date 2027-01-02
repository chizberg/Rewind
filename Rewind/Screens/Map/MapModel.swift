//
//  MapModel.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 03.02.2025.
//

import MapKit
import VGSL

typealias MapModel = Reducer<MapState, MapAction>
typealias MapViewModel = Reducer<MapState, MapAction.External.UI>

struct MapState {
  typealias ClusteredImages = [ClusteringCell: Either<Set<Model.Image>, Model.LocalCluster>]

  struct ControlsState {
    var isTimePickerVisible: Bool
  }

  enum SidebarVisibility {
    case shown
    case hidden
  }

  enum ToolbarKind: Equatable {
    case map
    case fullscreenSheet
    case sidebar(SidebarVisibility)
  }

  struct Previews: Equatable {
    struct Sheet: Equatable {
      var detent: BottomSheet.State.Detent
      var showsToolbar: Bool
      var minimization: MinimizationState
    }

    enum Layout: Equatable {
      case sheet(Sheet)
      case sidebar
    }

    struct Sidebar: Equatable {
      var widthFraction: CGFloat
      var visibility: SidebarVisibility
    }

    enum ListPosition {
      case top
      case scrolled
    }

    var layout: Layout
    var mapInsets: NSDirectionalEdgeInsets
    var sidebar: Sidebar
    var listPosition: ListPosition
  }

  var mapType: MapType
  var region: Region
  var deferredRegion: Region?
  var isRegionFocused: Bool
  var filters: ImageRequestFilters
  var currentRegionImages: [Model.Image]
  var locationState: LocationState
  var isLoading: Bool
  var lastLoadedParams: AnnotationLoadingParams?
  var emptyResultCount: Int

  var clusters: Set<Model.Cluster>
  var clusteredImages: ClusteredImages

  var controls: ControlsState
  var previews: Previews

  var toolbarKind: ToolbarKind {
    switch previews.layout {
    case let .sheet(sheet): sheet.showsToolbar ? .fullscreenSheet : .map
    case .sidebar: .sidebar(previews.sidebar.visibility)
    }
  }
}

enum MapAction {
  enum External {
    enum Map {
      case regionChanged(Region)
      case annotationSelected(MKAnnotation?)
      case annotationDeselected(MKAnnotation?)
      case userDragged(CGPoint, CGRect)
    }

    enum UI {
      enum Controls {
        case setTimePickerVisible(Bool)
      }

      case mapViewLoaded
      case locationButtonTapped
      case filtersChanged(ImageRequestFilters)
      case mapTypeSelected(MapType)
      enum Sheet {
        case stateChanged(BottomSheet.State)
        case setDetent(BottomSheet.State.Detent)
      }

      case sidebarInsetsChanged(NSDirectionalEdgeInsets)
      case setSidebarVisibility(MapState.SidebarVisibility)
      case sidebarResized(widthFraction: CGFloat)
      case listPositionChanged(MapState.Previews.ListPosition)

      case controls(Controls)
      case sheet(Sheet)
    }

    case map(Map)
    case ui(UI)
    case previewClosed
    case focusOn(Coordinate, zoom: Int)
    case newLocationState(LocationState)
    case horizontalSizeClassChanged(UIUserInterfaceSizeClass)
  }

  enum Internal {
    case regionChanged(Region)
    case loadAnnotations
    case loadingFailed(Error)
    case loaded(AnnotationLoadingParams, [Model.Image], [Model.Cluster])
    case updateRegionImages(afterLoad: Bool)
    case unfoldSheetBack
    case clearAnnotations
  }

  case external(External)
  case `internal`(Internal)
}

func makeMapModel(
  map: Lazy<RewindMap>,
  annotationsRemote: Remote<AnnotationLoadingParams, ([Model.Image], [Model.Cluster])>,
  applyMapType: @escaping (MapType) -> Void,
  performAppAction: @escaping (AppAction) -> Void,
  locationModel: LocationModel,
  urlOpener: @escaping UrlOpener,
  settings: Variable<SettingsState>,
  annotationStore: AnnotationStore,
  sorting: Variable<ImageSorting>,
  horizontalSizeClass: ObservableVariable<UIUserInterfaceSizeClass>,
) -> MapModel {
  MapModel(
    initial: .makeInitial(locationState: locationModel.state),
    reduce: { state, action, effect, asyncEffect in
      func applyDeferredRegion() {
        guard let region = state.deferredRegion else { return }
        state.deferredRegion = nil
        asyncEffect(.anotherAction(.internal(.regionChanged(region))))
      }
      func deferLoading() {
        guard state.isLoading else { return }
        state.isLoading = false
        state.deferredRegion = state.region
        asyncEffect(.cancel(id: EffectID.loadAnnotations))
        asyncEffect(.cancel(debouncedAction: .updateRegionImages))
      }
      switch action {
      case let .external(externalAction):
        switch externalAction {
        case let .map(mapAction):
          switch mapAction {
          case let .regionChanged(region):
            asyncEffect(.debounced(
              id: .regionChanged,
              anotherAction: .internal(.regionChanged(region)),
            ))
          case let .annotationSelected(mkAnn):
            var listToPresent: [Model.Image] = []
            var listSource: TransitionSource.ImageList?
            if let imageAnn = mkAnn as? Annotation<Model.Image> {
              effect { performAppAction(.imageDetails(.present(
                imageAnn.value,
                source: .image(.annotation(imageAnn.value.cid))
              ))) }
            } else if let clusterAnn = mkAnn as? Annotation<Model.Cluster> {
              let cluster = clusterAnn.value
              if settings.value.openClusterPreviews {
                effect { performAppAction(.imageDetails(.present(
                  cluster.preview,
                  source: .image(.annotation(cluster.preview.cid))
                ))) }
              } else {
                effect { [region = state.region] in
                  map.value.set(
                    region: modified(region) {
                      $0.center = cluster.coordinate
                      $0.span = MKCoordinateSpan(
                        latitudeDelta: region.span.latitudeDelta / 2,
                        longitudeDelta: region.span.longitudeDelta / 2,
                      )
                    },
                    animated: true,
                  )
                }
              }
            } else if let localClusterAnn = mkAnn as? Annotation<Model.LocalCluster> {
              listToPresent = localClusterAnn.value.images
              listSource = .localCluster(localClusterAnn.value.id)
            } else if let mkCluster = mkAnn as? MKClusterAnnotation {
              listToPresent = mkCluster.memberAnnotations.compactMap { ann in
                if let imageAnn = ann as? Annotation<Model.Image> {
                  return imageAnn.value
                }
                return nil
              }
              listSource = listToPresent.first.map { .clusterAnnotation($0.cid) }
            }
            if !listToPresent.isEmpty, let listSource {
              effect { performAppAction(
                .imageList(
                  .present(
                    listToPresent,
                    kind: .cluster,
                    source: .imageList(listSource),
                    title: "Cluster"
                  ),
                ),
              ) }
            }
          case .annotationDeselected:
            break
          case let .userDragged(touchPosition, mapFrame):
            guard case var .sheet(sheet) = state.previews.layout else { return }
            guard !sheet.minimization.isMinimizedByUser else {
              asyncEffect(.cancel(debouncedAction: .unfoldSheetBack))
              return
            }
            if touchPosition.y > mapFrame.height - BottomSheet.normalHeight {
              sheet.minimization = .minimized(byUser: false)
              sheet.detent = .minimized
              state.previews.layout = .sheet(sheet)
              asyncEffect(.debounced(
                id: .unfoldSheetBack,
                anotherAction: .internal(.unfoldSheetBack),
              ))
            }
          }
        case let .ui(ui):
          switch ui {
          case .mapViewLoaded:
            effect {
              locationModel(.requestAccess)
              locationModel(.tryStartUpdatingLocation)
            }
          case let .filtersChanged(filters):
            let newImageKind = filters.imageKind
            let imageKindChanged = state.filters.imageKind != newImageKind
            state.filters = modified(filters) {
              if imageKindChanged {
                $0.yearRange = newImageKind.maxRange
              }
            }
            asyncEffect(.debounced(id: .filtersChanged) { anotherAction in
              await anotherAction(.internal(.clearAnnotations))
              await anotherAction(.internal(.loadAnnotations))
            })
          case let .mapTypeSelected(mapType):
            state.mapType = mapType
            effect { applyMapType(mapType) }
          case let .controls(controls):
            switch controls {
            case let .setTimePickerVisible(isVisible):
              state.controls.isTimePickerVisible = isVisible
            }
          case let .sheet(.stateChanged(reported)):
            guard case var .sheet(sheet) = state.previews.layout else {
              assertionFailure("sheet state reported without a sheet")
              return
            }
            if reported.detent != .fullscreen {
              applyDeferredRegion()
            }
            if sheet.detent != reported.detent {
              sheet.setDetent(reported.detent)
            }
            sheet.showsToolbar = reported.showsSheetToolbar
            state.previews.layout = .sheet(sheet)
            state.previews.mapInsets.bottom = min(reported.visibleHeight, BottomSheet.normalHeight)
              + reported.bottomInset
          case let .sheet(.setDetent(detent)):
            guard case var .sheet(sheet) = state.previews.layout else {
              assertionFailure("sheet detent set without a sheet")
              return
            }
            sheet.setDetent(detent)
            state.previews.layout = .sheet(sheet)
          case let .sidebarInsetsChanged(insets):
            guard state.previews.layout == .sidebar else { return }
            state.previews.mapInsets = insets
          case let .setSidebarVisibility(visibility):
            guard state.previews.layout == .sidebar else {
              assertionFailure("sidebar visibility set without a sidebar")
              return
            }
            state.previews.sidebar.visibility = visibility
          case let .sidebarResized(widthFraction: widthFraction):
            guard state.previews.layout == .sidebar else {
              assertionFailure("sidebar resized without a sidebar")
              return
            }
            state.previews.sidebar.widthFraction = widthFraction
          case let .listPositionChanged(position):
            state.previews.listPosition = position
          case .locationButtonTapped:
            let locationZoom = 17
            let mapSize = map.value.size
            if let location = state.locationState.location {
              effect { [region = state.region] in
                map.value.set(
                  region: modified(region) {
                    $0.center = location.coordinate

                    // region.zoom = max(region.zoom, locationZoom)
                    if zoom(region: map.value.fullWidthRegion, mapSize: mapSize) < locationZoom {
                      let delta = delta(zoom: locationZoom, mapSize: mapSize)
                      $0.span = MKCoordinateSpan(
                        latitudeDelta: delta, longitudeDelta: delta,
                      )
                    }
                  },
                  animated: true,
                )
              }
            } else if state.locationState.isAccessGranted == false {
              effect {
                performAppAction(.alert(.present(.locationAccessDenied {
                  if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    urlOpener(settingsURL)
                  }
                })))
              }
            } else {
              effect { performAppAction(.alert(.present(.unableToDetermineLocation))) }
            }
          }
        case .previewClosed:
          effect { map.value.deselectAnnotations() }
        case let .focusOn(coordinate, zoom):
          state.isRegionFocused = true
          if case var .sheet(sheet) = state.previews.layout, sheet.detent == .fullscreen {
            sheet.setDetent(.minimized)
            state.previews.layout = .sheet(sheet)
          }
          effect { map.value.set(
            region: Region(center: coordinate, zoom: zoom, mapSize: map.value.size),
            animated: true,
          ) }
        case let .newLocationState(locationState):
          if let location = locationState.location, state.locationState.location == nil,
             !state.isRegionFocused {
            effect { map.value.set(
              region: Region(center: location.coordinate, zoom: 15, mapSize: map.value.size),
              animated: false,
            ) }
          }
          state.locationState = modified(locationState) {
            $0.location = $0.location ?? state.locationState.location
          }
        case let .horizontalSizeClassChanged(sizeClass):
          switch (state.previews.layout, sizeClass == .regular) {
          case (.sheet, true):
            state.previews.layout = .sidebar
            state.previews.mapInsets = .zero
            applyDeferredRegion()
          case (.sidebar, false):
            let listPosition = state.previews.sidebar.visibility == .shown
              ? state.previews.listPosition : .top
            let sheet = MapState.Previews.Sheet(listPosition: listPosition)
            state.previews.layout = .sheet(sheet)
            if sheet.detent == .fullscreen {
              deferLoading()
            }
            state.previews.mapInsets = MapState.Previews.initialSheet.mapInsets
          default:
            break
          }
        }
      case let .internal(internalAction):
        switch internalAction {
        case let .regionChanged(region):
          guard state.previews.layout.sheet?.detent != .fullscreen else {
            state.deferredRegion = region
            return
          }
          state.region = region
          asyncEffect(.anotherAction(.internal(.loadAnnotations)))
          asyncEffect(.debounced(
            id: .updateRegionImages,
            anotherAction: .internal(.updateRegionImages(afterLoad: false)),
          ))
        case .loadAnnotations:
          state.isLoading = true
          let params = AnnotationLoadingParams(
            region: state.region,
            zoom: zoom(region: map.value.fullWidthRegion, mapSize: map.value.size),
            filters: state.filters,
          )
          debugLog("map load: zoom \(params.zoom)")
          asyncEffect(.perform(id: EffectID.loadAnnotations) { anotherAction in
            do {
              let (images, clusters) = try await annotationsRemote.load(params)
              try Task.checkCancellation()
              await anotherAction(.internal(.loaded(params, images, clusters)))
            } catch {
              await anotherAction(.internal(.loadingFailed(error)))
            }
          })
        case let .loadingFailed(error):
          state.isLoading = false
          guard !error.isExplainedByConnectionIndicator else { return }
          effect {
            performAppAction(.alert(.present(.nonCancelledError(
              title: "Unable to load map annotations",
              error: error,
            ))))
          }
        case let .loaded(params, images, clusters):
          let map = map.value
          let (toAdd, toRemove) = makeDiffAfterReceived(
            images: images,
            clusters: clusters,
            params: params,
            mapSize: map.size,
            state: &state,
          )
          debugLog("""
          map loaded: zoom \(params.zoom) (last \(state.lastLoadedParams?.zoom ?? -1)), \
          \(images.count) images, \(clusters.count) clusters, +\(toAdd.count) -\(toRemove.count), \
          state now \(state.clusters.count + state.clusteredImages.values.reduce(0) {
            $0 + ($1.left?.count ?? 1)
          }) annotations
          """)
          state.isLoading = false
          state.lastLoadedParams = params

          asyncEffect(.perform { anotherAction in
            var annsToAdd: [MKAnnotation] = []
            for key in toAdd {
              let ann = await annotationStore.create(key: key)
              annsToAdd.append(ann as MKAnnotation)
            }

            var annsToRemove: [MKAnnotation] = []
            for key in toRemove {
              if let ann = await annotationStore.existing(key: key) {
                annsToRemove.append(ann as MKAnnotation)
              }
            }
            debugLog(
              "map apply: \(annsToRemove.count) of \(toRemove.count) to remove found in store"
            )

            await map.remove(annotations: annsToRemove)
            map.add(annotations: annsToAdd)
            await annotationStore.refresh()
            await anotherAction(.internal(.updateRegionImages(afterLoad: true)))
          })
        case let .updateRegionImages(afterLoad):
          guard !state.isLoading else { return }
          let annotations = map.value.visibleAnnotations.flatMap {
            if let cluster = $0 as? MKClusterAnnotation {
              return cluster.memberAnnotations
            }
            return [$0]
          }
          let modelValues = annotations.flatMap { (ann: MKAnnotation) -> [Model.Image] in
            if let imageAnn = ann as? Annotation<Model.Image> {
              return [imageAnn.value]
            } else if let clusterAnn = ann as? Annotation<Model.Cluster> {
              return [clusterAnn.value.preview]
            } else if let localClusterAnn = ann as? Annotation<Model.LocalCluster> {
              return localClusterAnn.value.images
            } else if ann is MKUserLocation {
              return []
            } else {
              assertionFailure("unexpected annotation type")
              return []
            }
          }
          state.currentRegionImages = Array(Set(modelValues)).sorted(by: sorting.value)
          if afterLoad, state.currentRegionImages.isEmpty {
            state.emptyResultCount += 1
          }
        case .unfoldSheetBack:
          guard case var .sheet(sheet) = state.previews.layout,
                sheet.minimization == .minimized(byUser: false) else { return }
          sheet.minimization = .normal
          sheet.detent = .normal
          state.previews.layout = .sheet(sheet)
        case .clearAnnotations:
          state.clusters = []
          state.clusteredImages = [:]
          asyncEffect(.perform { anotherAction in
            await annotationStore.clear()
            await map.value.clear()
            await anotherAction(.internal(.updateRegionImages(afterLoad: false)))
          })
        }
      }
    },
  ).adding(signal: horizontalSizeClass.currentAndNewValues) {
    .external(.horizontalSizeClassChanged($0))
  }
}

extension MapState {
  fileprivate static func makeInitial(
    locationState: LocationState,
  ) -> MapState {
    MapState(
      mapType: .scheme,
      region: .zero,
      deferredRegion: nil,
      isRegionFocused: false,
      filters: .default,
      currentRegionImages: [],
      locationState: locationState,
      isLoading: false,
      lastLoadedParams: nil,
      emptyResultCount: 0,
      clusters: [],
      clusteredImages: [:],
      controls: ControlsState(isTimePickerVisible: false),
      previews: .initialSheet,
    )
  }
}

enum MinimizationState: Equatable {
  case normal
  case minimized(byUser: Bool = false) // can be minimized automatically or by user

  var isMinimizedByUser: Bool {
    if case .minimized(byUser: true) = self { true } else { false }
  }
}

extension MapState.Previews {
  static let initialSheet = Self(
    layout: .sheet(Sheet(listPosition: .top)),
    mapInsets: .init(top: 0, leading: 0, bottom: BottomSheet.normalHeight, trailing: 0),
    sidebar: Sidebar(widthFraction: 0.35, visibility: .shown),
    listPosition: .top,
  )
}

extension MapState.Previews.Layout {
  var sheet: MapState.Previews.Sheet? {
    if case let .sheet(sheet) = self { sheet } else { nil }
  }
}

extension MapState.Previews.Sheet {
  fileprivate init(listPosition: MapState.Previews.ListPosition) {
    let detent: BottomSheet.State.Detent = switch listPosition {
    case .top: .normal
    case .scrolled: .fullscreen
    }
    self.init(detent: detent, showsToolbar: detent == .fullscreen, minimization: .normal)
  }

  fileprivate mutating func setDetent(_ detent: BottomSheet.State.Detent) {
    self.detent = detent
    minimization = detent == .minimized ? .minimized(byUser: true) : .normal
  }
}

extension BottomSheet.State {
  var showsSheetToolbar: Bool {
    fullscreenProgress.isApproximatelyGreaterThan(0, withAccuracy: 0.01)
  }
}

private enum EffectID {
  static let loadAnnotations = "load_annotations"
}

extension AlertParams {
  fileprivate static func locationAccessDenied(
    openSettings: @escaping Action,
  ) -> AlertParams {
    AlertParams(
      title: "The app has no access to your location",
      message: "You can change it in Settings.\nGo to Apps -> Rewind -> Location -> While Using the App",
      actions: [
        .init(title: "Go to Settings", handler: openSettings),
        .init(title: "OK"),
      ],
    )
  }

  fileprivate static var unableToDetermineLocation: AlertParams {
    AlertParams(
      title: "Unable to Determine Location",
      message: "Please try again later",
      actions: [
        .init(title: "OK"),
      ],
    )
  }
}

extension Error {
  fileprivate var isExplainedByConnectionIndicator: Bool {
    guard case let .connectionFailure(underlying) = self as? NetworkError else { return false }
    return switch underlying {
    case is URLError: true
    case let NetworkError.invalidCode(code): code >= 500
    default: false
    }
  }
}
