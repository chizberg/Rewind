//
//  RewindApp.swift
//  Rewind
//
//  Created by Alexey Sherstnev on 02.02.2025.
//

import SwiftUI

struct RewindApp: App {
  let graph: AppGraph

  init() {
    graph = AppGraph()
  }

  var body: some Scene {
    WindowGroup {
      ViewControllerRepresentable(factory: {
        graph.navigator.setRoot(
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
          .environment(\.openURL, OpenURLAction {
            graph.urlOpener($0)
            return .handled
          })
        )
        return graph.navigator.navigationController
      })
      .ignoresSafeArea()
      .onOpenURL { graph.open(url: $0) }
      .statusBarHidden(
        graph.appStore.navigationPath.last?.statusBarHidden ?? false
      )
    }
  }
}
