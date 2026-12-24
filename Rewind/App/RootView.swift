//
//  RootView.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 02.02.2025.
//

import SwiftUI
import VGSL

struct RootView: View {
  let rawMap: UIView
  let regionImageListStore: ImageListModel.Store
  let favoritesStore: ImageListModel.Store
  let settingsStore: SettingsViewStore
  let floatingMenuStore: FloatingMenu.Store

  let appStore: AppModel.Store
  let mapStore: MapView.Map.Store
  let mapBottomInset: ObservedVariable<CGFloat>

  @Namespace
  private var rootView

  var body: some View {
    tabs
      .navigationTitle(title)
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
        if appStore.selectedTab == .map {
          MapView.Toolbar(
            regionImageListStore: regionImageListStore,
            appStore: appStore,
            mapStore: mapStore,
            namespace: rootView,
          )
        }
      }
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
          SearchView(store: identified.value)
            .zoomed(from: .searchButton, namespace: rootView)
        },
      )
      .environment(\.gradientScheme, appStore.gradientScheme)
      .environment(\.maxRange, mapStore.selectedImageKind.maxRange)
  }

  private var tabs: some View {
    TabView(selection: appStore.binding(\.selectedTab, send: { .selectTab($0) })) {
      Tab("Map", systemImage: "map", value: AppState.Tab.map) {
        MapView(
          rawMap: rawMap,
          regionImageListStore: regionImageListStore,
          floatingMenuStore: floatingMenuStore,
          appStore: appStore,
          mapStore: mapStore,
          mapBottomInset: mapBottomInset,
        )
      }
      Tab("Favorites", systemImage: "star", value: AppState.Tab.favorites) {
        ImageList(viewStore: favoritesStore)
      }
      Tab("Settings", systemImage: "gearshape", value: AppState.Tab.settings) {
        SettingsView(store: settingsStore)
      }
    }
    .environment(\.horizontalSizeClass, .compact)
  }

  private var title: Text {
    switch appStore.selectedTab {
    case .map: mapStore.toolbarKind.title
    case .favorites: Text("Favorites")
    case .settings: Text("Settings")
    }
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

private let screenRadius = DeviceModel.getCurrent().screenRadius()

extension AppState {
  fileprivate var anyOverlayPresented: Bool {
    onboardingStore != nil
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
    favoritesStore: graph.favoritesStore,
    settingsStore: graph.settingsStore.value,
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
