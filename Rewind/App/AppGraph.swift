//
//  AppGraph.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 16.2.25..
//

import Foundation
import Network
import SwiftUI
import UIKit
import VGSL
import WidgetKit

@MainActor
final class AppGraph {
  let floatingMenuStore: FloatingMenu.Store
  let mapViewStore: MapView.Map.Store
  let mapBottomInset: ObservedVariable<CGFloat>
  let regionImageListStore: ImageListModel.Store
  let favoritesStore: ImageListModel.Store
  let settingsStore: Lazy<SettingsViewStore>
  let appStore: AppModel.Store
  let navigator: Navigator

  let map: Lazy<RewindMap>
  let urlOpener: UrlOpener

  private let mapModel: MapModel
  private let disposePool = AutodisposePool()
  private let favoritesStorage: FavoritesStorage
  private let connectionMonitor: ConnectionMonitor
  private let pathMonitor = NWPathMonitor()
  private var memoryWarningObserver: NSObjectProtocol?

  init() {
    weak var mapModelRef: MapModel?
    weak var appModelRef: AppModel?
    let connectionMonitor = ConnectionMonitor(
      check: ConnectionProblem.probe,
      problem: Property(
        getter: { appModelRef?.state.connectionProblem },
        setter: { appModelRef?(.setConnectionProblem($0)) },
      ),
    )
    let requestPerformer = RequestPerformer(
      urlRequestPerformer: URLSession.shared.data,
    )
    let imageLoader = ImageLoader(
      requestPerformer: requestPerformer,
      connectionMonitor: connectionMonitor,
    )
    let imageDetailsLoader = ImageDetailsLoader(requestPerformer: requestPerformer)
    let annotationStore = AnnotationStore()
    let storage: KeyValueStorage = UserDefaults.standard
    let favoritesStorage = FavoritesStorage(
      storage: storage,
      widgetCopy: UserDefaults(suiteName: FavoritesWidgetCopy.suiteName)?
        .makeCodableField(key: FavoritesWidgetCopy.key, default: []) ?? Property(initialValue: []),
      reloadWidget: { WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.favoriteImage) },
      makeLoadableImage: imageLoader.makeImage,
    )
    let favoritesModel = makeFavoritesModel(
      storage: favoritesStorage.property,
    )
    let locationModel = makeLocationModel()
    let remotes = RewindRemotes(
      requestPerformer: requestPerformer,
      imageLoader: imageLoader,
      imageDetailsLoader: imageDetailsLoader,
      connectionMonitor: connectionMonitor,
    )
    let settings = makeSettings(storage: storage)

    let filters = ObservableVariableConnection(
      initialValue: ImageRequestFilters.default
    )
    let map: Lazy<RewindMap> = Lazy(onMainThreadGetter: {
      RewindMapImpl(
        settings: settings.asObservableVariable(),
        filters: filters.target
      )
    })

    weak var navigatorRef: Navigator?
    let urlOpener: UrlOpener = { $0.map { UIApplication.shared.open($0) } }
    self.urlOpener = urlOpener
    let pushScreen: (Screen) -> Void = {
      navigatorRef?.push($0)
    }
    let openedScreens = Variable {
      navigatorRef?.screens.value ?? []
    }
    let horizontalSizeClass = ObservableProperty<UIUserInterfaceSizeClass>(
      initialValue: .unspecified
    )
    mapModel = makeMapModel(
      map: map,
      annotationsRemote: remotes.annotations,
      applyMapType: { map.value.apply(mapType: $0) },
      performAppAction: { appModelRef?($0) },
      locationModel: locationModel,
      urlOpener: urlOpener,
      settings: settings.asVariable(),
      annotationStore: annotationStore,
      sorting: settings.asVariable().map(\.sorting),
      horizontalSizeClass: horizontalSizeClass.asObservableVariable(),
    )
    mapModelRef = mapModel
    let mapStore = mapModel.viewStore.bimap(
      state: { $0 },
      action: { .external(.ui($0)) },
    )
    mapViewStore = makeMapStore(mapStore: mapStore)
    mapBottomInset = mapModel.$state.previews.mapInsets.bottom.skipRepeats().asObservedVariable()
    let colorizationModelStore = ColorizationModelStore(
      downloadPerformer: DownloadPerformer(session: .shared),
      manifest: remotes.colorizationManifest,
    )
    let makeColorizationPicker = { colorization in
      makeColorizationPickerScreenStore(
        modelStore: colorizationModelStore,
        pickedModel: settings.colorizationModel.asProperty(),
        manifest: remotes.colorizationManifest,
        colorize: colorization
      )
    }
    func makeImageDetailsScreen(
      image: Model.Image,
      source: TransitionSource?,
    ) -> Screen {
      let screenID = Screen.ID()
      let model = makeImageDetailsModel(
        modelImage: image,
        remote: remotes.imageDetails,
        cachedDetails: imageDetailsLoader.cached(cid: image.cid),
        source: source,
        favoritesModel: favoritesModel,
        showOnMap: { appModelRef?(.showOnMap($0)) },
        canOpenURL: { UIApplication.shared.canOpenURL($0) },
        urlOpener: urlOpener,
        streetViewAvailability: remotes.streetViewAvailability,
        translate: remotes.translate,
        colorizationModel: Variable {
          settings.value.colorizationModel.flatMap { colorizationModelStore.localModel(id: $0) }
        },
        extractModelImage: { [imageLoader] details in
          Model.Image(details, image: imageLoader.makeImage(path: details.file))
        },
        makeColorizationPicker: {
          makeColorizationPicker($0)
        },
        pushScreen: pushScreen,
        imageDetailsFactory: makeImageDetailsScreen,
        isLastScreen: openedScreens.map { $0.last?.id == screenID },
      )
      return Screen(.image(model.viewStore), id: screenID)
    }
    regionImageListStore = makeImageListModel(
      title: "On the map",
      kind: .region,
      source: .imageList(.viewAsListButton),
      images: mapModel.state.currentRegionImages,
      listUpdates: mapModel.$state.currentRegionImages.skipRepeats().newValues,
      imageDetailsFactory: makeImageDetailsScreen,
      sorting: settings.asProperty().sorting,
      pushScreen: pushScreen,
      isLastScreen: openedScreens.map(\.isEmpty),
    ).viewStore
    favoritesStore = makeImageListModel(
      title: "Favorites",
      kind: .favorites,
      source: nil,
      images: favoritesModel.state.reversed(),
      listUpdates: favoritesModel.$state.newValues.map { Array($0.reversed()) },
      imageDetailsFactory: makeImageDetailsScreen,
      sorting: nil,
      pushScreen: pushScreen,
      isLastScreen: openedScreens.map(\.isEmpty),
    ).viewStore
    settingsStore = Lazy(onMainThreadGetter: {
      makeSettingsViewStore(
        settings: settings,
        urlOpener: urlOpener,
        makeColorizationPicker: { makeColorizationPicker(nil) },
        pushScreen: pushScreen,
        isLastScreen: openedScreens.map(\.isEmpty),
      )
    })
    let searchModelFactory = {
      makeSearchModel(onLocationFound: { location in
        appModelRef?(.search(.dismiss))
        mapModelRef?(.external(.focusOn(location.coordinate, zoom: 15)))
      })
    }
    let onboardingViewModel = makeOnboardingViewModel(
      keyValueStorage: storage,
      onFinish: {
        mapModelRef?(.external(.ui(.mapViewLoaded))) // 🩼
        appModelRef?(.onboarding(.dismiss))
      },
    )
    let storeReview = AppStoreReview(storage: storage)
    let appModel = makeAppModel(
      imageDetailsFactory: makeImageDetailsScreen,
      searchModelFactory: searchModelFactory,
      performMapAction: { mapModelRef?(.external($0)) },
      onboardingViewModel: onboardingViewModel,
      settings: settings.asProperty(),
      requestAppStoreReview: { storeReview.request() },
      checkConnection: { connectionMonitor.recheck() },
      pushScreen: pushScreen,
      popToRoot: { navigatorRef?.popToRoot() },
      openedScreens: openedScreens,
      loadImage: { [imageLoader] cid in
        let details = try await remotes.imageDetails.load(cid)
        return Model.Image(details, image: imageLoader.makeImage(path: details.file))
      },
    )
    appModelRef = appModel
    appStore = appModel.viewStore
    navigator = Navigator(
      uiKitSources: { source in
        switch source {
        case let .image(.annotation(cid)): map.value.annotationView(cid: cid)
        case let .imageList(.localCluster(id)): map.value.annotationView(localClusterID: id)
        case let .imageList(.clusterAnnotation(cid)): map.value.annotationView(clusterWith: cid)
        default: nil
        }
      },
      content: { [appStore, mapViewStore] screen in
        screen.view()
          .environment(\.gradientScheme, appStore.gradientScheme)
          .environment(\.maxRange, mapViewStore.selectedImageKind.maxRange)
          .environment(\.openURL, OpenURLAction {
            urlOpener($0)
            return .handled
          })
      },
    )
    navigatorRef = navigator
    horizontalSizeClass.value = navigator.navigationController.traitCollection.horizontalSizeClass
    navigator.navigationController.registerForTraitChanges(
      [UITraitHorizontalSizeClass.self]
    ) { (controller: UINavigationController, _) in
      horizontalSizeClass.value = controller.traitCollection.horizontalSizeClass
    }
    floatingMenuStore = makeFloatingMenuStore(
      mapStore: mapStore
    )
    self.map = map
    self.favoritesStorage = favoritesStorage
    self.connectionMonitor = connectionMonitor

    map.future.asSignal().flatMap(\.events).addObserver {
      mapModelRef?(.external(.map($0)))
    }.dispose(in: disposePool)
    locationModel.$state.currentAndNewValues.addObserver {
      mapModelRef?(.external(.newLocationState($0)))
    }.dispose(in: disposePool)
    locationModel.$state.isAccessGranted.skipRepeats().newValues.addObserver { _ in
      WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.nearbyImage)
    }.dispose(in: disposePool)
    settings.sorting.asObservableVariable().onChange { _ in
      mapModelRef?(.internal(.updateRegionImages(afterLoad: false)))
    }.dispose(in: disposePool)
    settings.gradientScheme.asObservableVariable().onChange {
      appModelRef?(.setGradientScheme($0))
    }.dispose(in: disposePool)
    map.future.asSignal().flatMap { [mapModel] _ in
      mapModel.$state.previews.mapInsets.skipRepeats().currentAndNewValues
    }.addObserver {
      map.value.update(insets: $0)
    }.dispose(in: disposePool)
    filters.current = mapModel.$state.filters.skipRepeats()
    navigator.screens.newValues.addObserver {
      appModelRef?(.navigation(.stackChanged($0)))
    }.dispose(in: disposePool)
    appModel.$state.connectionProblem.skipRepeats().newValues.addObserver { problem in
      guard problem == nil, let mapModel = mapModelRef else { return }
      mapModel(.internal(.regionChanged(mapModel.state.region)))
    }.dispose(in: disposePool)

    // React to memory warnings by clearing cached images, image details and the colorization model
    memoryWarningObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didReceiveMemoryWarningNotification,
      object: nil,
      queue: .main,
    ) { [imageLoader, imageDetailsLoader, colorizationModelStore] _ in
      Task {
        await imageLoader.clearCache()
        await imageDetailsLoader.clearCache()
        await colorizationModelStore.clearCache()
      }
    }
    storeReview.appLaunched()
    pathMonitor.pathUpdateHandler = { _ in
      MainActor.assumeIsolated { connectionMonitor.networkChanged() }
    }
    pathMonitor.start(queue: .main)

    assert(
      map.currentValue == nil,
      "the map is loaded too early, this can result in a runtime crash"
    )
  }

  func open(url: URL) {
    guard let cid = ImageDeepLink.cid(from: url) else { return }
    appStore(.openImage(cid: cid))
  }

  deinit {
    if let observer = memoryWarningObserver {
      NotificationCenter.default.removeObserver(observer)
    }
  }
}
