//
//  RootView.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 02.02.2025.
//

import MapKit
import SwiftUI
import VGSL

struct RootView: View {
  enum Map {
    struct State: Equatable {
      var selectedImageKind: ImageRequestFilters.ImageKind
      var locationAccessGranted: Bool
      var toolbarKind: MapState.ToolbarKind
      var previewsLayout: MapState.Previews.Layout
      var sidebar: MapState.Previews.Sidebar
      var isLoading: Bool
      var isYearRangeModified: Bool
      var isMapZoomedOut: Bool
      var emptyResultCount: Int
    }

    enum Action {
      case mapViewLoaded
      case locationButtonTapped
      case sheetStateChanged(BottomSheet.State)
      case setSheetDetent(BottomSheet.State.Detent)
      case sidebarInsetsChanged(NSDirectionalEdgeInsets)
      case setSidebarVisibility(MapState.SidebarVisibility)
      case sidebarResized(CGFloat)
    }

    typealias Store = ViewStore<State, Action>
  }

  let rawMap: UIView
  let regionImageListStore: ImageListModel.Store
  let floatingMenuStore: FloatingMenu.Store

  let appStore: AppModel.Store
  let mapStore: Map.Store
  let mapBottomInset: ObservedVariable<CGFloat>

  @Namespace
  private var rootView
  @Environment(\.hostGeometry)
  private var hostGeometry

  var body: some View {
    content
      .environment(\.gradientScheme, appStore.gradientScheme)
      .environment(\.maxRange, mapStore.selectedImageKind.maxRange)
  }

  private var content: some View {
    ZStack(alignment: .bottom) {
      ViewRepresentable {
        rawMap
      }
      .ignoresSafeArea()
      .task {
        if appStore.onboardingStore == nil {
          mapStore(.mapViewLoaded)
        }
      }

      Group {
        if mapStore.toolbarKind != .fullscreenSheet {
          FloatingMenuOverlay(
            menu: floatingMenu,
            bottomInset: mapBottomInset,
            verticalBarEdge: hostGeometry?.verticalBarEdge,
          )
        }
      }
      .modify { view in
        if #available(iOS 26, *) {
          GlassEffectContainer { view }
        } else {
          ZStack { view }
        }
      }

      RegionPreviews(
        store: regionImageListStore,
        appStore: appStore,
        mapStore: mapStore,
        namespace: rootView,
      )
    }
    .navigationTitle(mapStore.toolbarKind.title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbarRole(.editor)
    .modify { view in
      if #available(iOS 26, *) {
        view
      } else {
        view.toolbarBackground(.visible, for: .navigationBar)
      }
    }
    .toolbar {
      toolbarItems.verticalPreferred()
    }
    .animation(.default, value: mapStore.toolbarKind)
    .delayedModifier(
      value: appStore.anyOverlayPresented,
      delay: appStore.anyOverlayPresented ? 0 : 1,
    ) { view, hasOverlays in
      view.mask {
        makeMask(hasOverlays: hasOverlays)
          .ignoresSafeArea()
      }
    }
    .alert(appStore.binding(\.alertModel, send: { _ in .alert(.dismiss) }))
    .fullScreenCover(
      item: appStore.binding(\.onboardingStore, send: { _ in .onboarding(.dismiss) }),
      content: { identified in
        OnboardingView(store: identified.value)
      },
    )
    .sheet(
      item: appStore.binding(\.searchStore, send: { _ in .search(.dismiss) }),
      content: { identified in
        let viewStore = identified.value
        SearchView(store: viewStore)
          .zoomed(from: .searchButton, namespace: rootView)
      },
    )
    .sheet(
      item: appStore.binding(\.settingsStore, send: { _ in .settings(.dismiss) }),
      content: { identified in
        SettingsView(store: identified.value)
          .zoomed(from: .settingsButton, namespace: rootView)
      },
    )
  }

  @ToolbarContentBuilder
  private var toolbarItems: some ToolbarContent {
    switch mapStore.toolbarKind {
    case .map:
      searchAndLocation
    case .fullscreenSheet:
      ToolbarItem(placement: .topBarLeading) {
        Button {
          mapStore(.setSheetDetent(.normal))
        } label: {
          Label("Back", systemImage: "chevron.left")
        }
      }
      loadingItem(placement: .topBarTrailing, keepsPlace: false)
      sortingItem(placement: .topBarTrailing)
      fixedSpacer(placement: .topBarTrailing)
      favoritesAndSettings(placement: .topBarTrailing)
    case let .sidebar(visibility):
      ToolbarItemGroup(placement: .topBarLeading) {
        Toggle(isOn: Binding(
          get: { visibility == .shown },
          set: { mapStore(.setSidebarVisibility($0 ? .shown : .hidden)) },
        )) {
          Label("Sidebar", systemImage: "sidebar.leading")
        }
        .toggleStyle(.button)

        Button {
          appStore(.imageList(.present(
            regionImageListStore.images,
            source: nil,
            title: "On the map",
          )))
        } label: {
          Label("On the map", systemImage: "square.grid.3x3")
        }
      }
      favoritesAndSettings(placement: .topBarLeading)
      if visibility == .shown {
        fixedSpacer(placement: .topBarLeading)
        sortingItem(placement: .topBarLeading)
      }
      loadingItem(placement: .topBarLeading, keepsPlace: true)
      searchAndLocation
    }
  }

  private var searchAndLocation: some ToolbarContent {
    ToolbarItemGroup(placement: .topBarTrailing) {
      Button {
        appStore(.search(.present))
      } label: {
        Label("Search", systemImage: "magnifyingglass")
      }
      .zoomTransitionSource(.searchButton, namespace: rootView)

      Button {
        mapStore(.locationButtonTapped)
      } label: {
        Label(
          "My location",
          systemImage: mapStore.locationAccessGranted ? "location" : "location.slash",
        )
      }
    }
  }

  @ToolbarContentBuilder
  private func loadingItem(
    placement: ToolbarItemPlacement,
    keepsPlace: Bool,
  ) -> some ToolbarContent {
    if keepsPlace || mapStore.isLoading {
      ToolbarItem(placement: placement) {
        ProgressView()
          .opacity(mapStore.isLoading ? 1 : 0)
          .accessibilityHidden(!mapStore.isLoading)
      }
      .modify {
        if #available(iOS 26, *) {
          $0.sharedBackgroundVisibility(.hidden)
        } else {
          $0
        }
      }
    }
  }

  @ToolbarContentBuilder
  private func sortingItem(placement: ToolbarItemPlacement) -> some ToolbarContent {
    if let sorting = regionImageListStore.sorting {
      ToolbarItem(placement: placement) {
        SortingMenu(viewStore: regionImageListStore, sorting: sorting)
      }
    }
  }

  @ToolbarContentBuilder
  private func fixedSpacer(placement: ToolbarItemPlacement) -> some ToolbarContent {
    if #available(iOS 26, *) {
      ToolbarSpacer(.fixed, placement: placement)
    }
  }

  private func favoritesAndSettings(placement: ToolbarItemPlacement) -> some ToolbarContent {
    ToolbarItemGroup(placement: placement) {
      Button {
        appStore(.imageList(.presentFavorites(source: .imageList(.favoritesButton))))
      } label: {
        Label("Favorites", systemImage: "star")
          .modify { label in
            if #available(iOS 26, *) {
              label
            } else {
              label.foregroundStyle(.tint)
            }
          }
      }

      Button {
        appStore(.settings(.present))
      } label: {
        Label("Settings", systemImage: "gearshape")
      }
      .zoomTransitionSource(.settingsButton, namespace: rootView)
    }
  }

  var floatingMenu: FloatingMenu {
    FloatingMenu(
      store: floatingMenuStore
    )
  }

  @ViewBuilder
  private func makeMask(hasOverlays: Bool) -> some View {
    if hasOverlays {
      if #available(iOS 26.0, *) {
        ConcentricRectangle()
      } else {
        RoundedRectangle(cornerRadius: hasOverlays ? screenRadius : 0)
      }
    } else {
      SwiftUI.Color.white
    }
  }
}

func makeRootMapStore(
  mapStore: MapViewModel.Store
) -> RootView.Map.Store {
  mapStore.bimap(
    state: { mapState in
      RootView.Map.State(
        selectedImageKind: mapState.filters.imageKind,
        locationAccessGranted: mapState.locationState.isAccessGranted,
        toolbarKind: mapState.toolbarKind,
        previewsLayout: mapState.previews.layout,
        sidebar: mapState.previews.sidebar,
        isLoading: mapState.isLoading,
        isYearRangeModified: mapState.filters.isRangeModified,
        isMapZoomedOut: mapState.region.span.latitudeDelta > 60,
        emptyResultCount: mapState.emptyResultCount,
      )
    },
    action: { action in
      switch action {
      case .mapViewLoaded:
        .mapViewLoaded
      case .locationButtonTapped:
        .locationButtonTapped
      case let .sheetStateChanged(state):
        .sheet(.stateChanged(state))
      case let .setSheetDetent(detent):
        .sheet(.setDetent(detent))
      case let .sidebarInsetsChanged(insets):
        .sidebarInsetsChanged(insets)
      case let .setSidebarVisibility(visibility):
        .setSidebarVisibility(visibility)
      case let .sidebarResized(width):
        .sidebarResized(width)
      }
    }
  ).skipRepeats()
}

private struct FloatingMenuOverlay: View {
  var menu: FloatingMenu
  var bottomInset: ObservedVariable<CGFloat>
  var verticalBarEdge: Edge?

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      menu
    }
    .padding(.horizontal, 25)
    .padding(.bottom, bottomInset.wrappedValue + 10)
    .transaction(value: bottomInset.wrappedValue) {
      if $0.animation == nil { $0.disablesAnimations = true }
    }
    .ignoresSafeArea(edges: Edge.Set.bottom.union(verticalBarEdge.map { Edge.Set($0) } ?? []))
  }
}

extension MapState.ToolbarKind {
  fileprivate var title: Text {
    switch self {
    case .map: Text("Rewind")
    case .fullscreenSheet, .sidebar: Text(verbatim: "")
    }
  }
}

private let screenRadius = DeviceModel.getCurrent().screenRadius()

extension AppState {
  fileprivate var anyOverlayPresented: Bool {
    onboardingStore != nil
      || settingsStore != nil
      || searchStore != nil
      || navigationPath.count > 0
  }
}

#if DEBUG
#Preview {
  @Previewable @State var graph = AppGraph()

  RootView(
    rawMap: graph.map.value.view,
    regionImageListStore: graph.regionImageListStore,
    floatingMenuStore: graph.floatingMenuStore,
    appStore: graph.appStore,
    mapStore: graph.rootViewMapStore,
    mapBottomInset: graph.mapBottomInset,
  )
  .environment(
    \.hostGeometry,
    HostGeometry(size: CGSize(width: 402, height: 874), safeAreaInsets: .zero)
  )
}
#endif
