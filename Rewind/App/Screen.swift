//
//  Screen.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 20. 9. 2026..
//

import SwiftUI

struct Screen: Hashable {
  typealias ID = UUID

  enum Value {
    case image(ImageDetailsModel.Store)
    case list(ImageListModel.Store)
    case comparison(ComparisonViewDeps)
    case fullscreenPreview(FullscreenPreviewStore)
    case colorizationPicker(ColorizationPickerScreenStore)
  }

  let value: Value
  let id: ID

  init(_ value: Value, id: ID = UUID()) {
    self.value = value
    self.id = id
  }

  static func ==(lhs: Screen, rhs: Screen) -> Bool {
    lhs.id == rhs.id
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(id)
  }

  @ViewBuilder
  func view() -> some View {
    switch value {
    case let .image(store):
      ImageDetailsView(viewStore: store)
    case let .list(store):
      ImageListScreen(viewStore: store)
    case let .comparison(deps):
      ComparisonScreen(deps: deps)
    case let .fullscreenPreview(store):
      FullscreenPreview(store: store)
    case let .colorizationPicker(store):
      ColorizationPickerScreen(store: store)
        .navigationTitle("Colorization Model")
        .navigationBarTitleDisplayMode(.inline)
    }
  }

  var transitionSource: TransitionSource? {
    switch value {
    case let .image(store): store.source
    case let .list(store): store.source
    case let .comparison(deps): deps.store.source
    case let .fullscreenPreview(store): store.source
    case .colorizationPicker: nil
    }
  }

  var statusBarHidden: Bool {
    switch value {
    case .image, .list, .colorizationPicker: false
    case .comparison: true
    case let .fullscreenPreview(store): store.controlsHidden
    }
  }
}
