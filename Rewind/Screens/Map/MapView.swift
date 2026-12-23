//
//  MapView.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 02.02.2025.
//

import MapKit
import SwiftUI
import VGSL

struct MapView: View {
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
      case sidebarResized(widthFraction: CGFloat)
      case listPositionChanged(MapState.Previews.ListPosition)
    }

    typealias Store = ViewStore<State, Action>
  }

  let rawMap: UIView
  let regionImageListStore: ImageListModel.Store
  let floatingMenuStore: FloatingMenu.Store

  let appStore: AppModel.Store
  let mapStore: Map.Store
  let mapBottomInset: ObservedVariable<CGFloat>

  var body: some View {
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
            layout: mapStore.previewsLayout,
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
      )
    }
    .animation(.default, value: mapStore.toolbarKind)
  }

  var floatingMenu: FloatingMenu {
    FloatingMenu(
      store: floatingMenuStore
    )
  }
}

extension MapView {
  struct Toolbar: ToolbarContent {
    let regionImageListStore: ImageListModel.Store
    let appStore: AppModel.Store
    let mapStore: Map.Store
    let namespace: Namespace.ID

    var body: some ToolbarContent {
      toolbarItems.verticalPreferred()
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
      case let .sidebar(visibility):
        ToolbarItemGroup(placement: .topBarLeading) {
          Toggle(isOn: Binding(
            get: { visibility == .shown },
            set: { isShown in
              withAnimation {
                mapStore(.setSidebarVisibility(isShown ? .shown : .hidden))
              }
            },
          )) {
            Label("Sidebar", systemImage: "sidebar.leading")
          }
          .toggleStyle(.button)

          Button {
            appStore(.imageList(.present(
              regionImageListStore.images,
              kind: .regionFullscreenSnapshot,
              source: nil,
              title: "On the map",
            )))
          } label: {
            Label("On the map", systemImage: "square.grid.3x3")
          }
        }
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
        .zoomTransitionSource(.searchButton, namespace: namespace)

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
  }
}

func makeMapStore(
  mapStore: MapViewModel.Store
) -> MapView.Map.Store {
  mapStore.bimap(
    state: { mapState in
      MapView.Map.State(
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
      case let .sidebarResized(widthFraction):
        .sidebarResized(widthFraction: widthFraction)
      case let .listPositionChanged(position):
        .listPositionChanged(position)
      }
    }
  ).skipRepeats()
}

private struct FloatingMenuOverlay: View {
  var menu: FloatingMenu
  var bottomInset: ObservedVariable<CGFloat>
  var layout: MapState.Previews.Layout

  @Environment(\.hostGeometry)
  private var hostGeometry

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      menu
    }
    .padding(padding)
    .transaction(value: bottomInset.wrappedValue) {
      if $0.animation == nil { $0.disablesAnimations = true }
    }
    .ignoresSafeArea(edges: .bottom)
  }
}

extension FloatingMenuOverlay {
  private static let margin: CGFloat = 25
  private static let verticalBarMargin: CGFloat = 24

  private var padding: SwiftUI.EdgeInsets {
    let barEdge = layout == .sidebar ? hostGeometry?.verticalBarEdge : nil
    return switch barEdge {
    case .leading:
      EdgeInsets(top: 0, leading: 0, bottom: Self.verticalBarMargin, trailing: Self.margin)
    case .trailing:
      EdgeInsets(top: 0, leading: Self.margin, bottom: Self.verticalBarMargin, trailing: 0)
    case .top, .bottom, nil:
      EdgeInsets(
        top: 0,
        leading: Self.margin,
        bottom: bottomInset.wrappedValue + 10,
        trailing: Self.margin
      )
    }
  }
}

extension MapState.ToolbarKind {
  var title: Text {
    switch self {
    case .map: Text("Rewind")
    case .fullscreenSheet, .sidebar: Text(verbatim: "")
    }
  }
}

#if DEBUG
#Preview {
  @Previewable @State var graph = AppGraph()

  MapView(
    rawMap: graph.map.value.view,
    regionImageListStore: graph.regionImageListStore,
    floatingMenuStore: graph.floatingMenuStore,
    appStore: graph.appStore,
    mapStore: graph.mapViewStore,
    mapBottomInset: graph.mapBottomInset,
  )
  .environment(
    \.hostGeometry,
    HostGeometry(size: CGSize(width: 402, height: 874), safeAreaInsets: .zero)
  )
}
#endif
