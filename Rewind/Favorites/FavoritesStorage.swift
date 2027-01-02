//
//  FavoritesStorage.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 17.2.25..
//

import VGSL

final class FavoritesStorage {
  private let impl: Property<[Storage.Image]>
  private let widgetCopy: Property<[Network.Image]>
  private let reloadWidget: () -> Void
  private let makeLoadableImage: (String) -> LoadableUIImage
  private var modelImages: [Model.Image]

  init(
    storage: KeyValueStorage,
    widgetCopy: Property<[Network.Image]>,
    reloadWidget: @escaping () -> Void,
    makeLoadableImage: @escaping (String) -> LoadableUIImage,
  ) {
    impl = storage.makeCodableField(key: "favorites", default: [])
    self.widgetCopy = widgetCopy
    self.reloadWidget = reloadWidget
    self.makeLoadableImage = makeLoadableImage
    modelImages = impl.value.map {
      Model.Image($0, image: makeLoadableImage($0.imagePath))
    }
    updateWidgetCopy()
  }

  var property: Property<[Model.Image]> {
    Property(
      getter: { [weak self] in
        self?.modelImages ?? []
      },
      setter: { [weak self] in
        guard let self else { return }
        modelImages = $0
        impl.value = $0.map { Storage.Image($0) }
        updateWidgetCopy()
      },
    )
  }

  private func updateWidgetCopy() {
    widgetCopy.value = modelImages.map {
      Network.Image(
        cid: $0.cid,
        file: $0.imagePath,
        title: $0.title,
        dir: $0.dir?.rawValue,
        geo: $0.coordinate.map { [$0.latitude, $0.longitude] } ?? [],
        year: $0.date.year,
        year2: $0.date.year2,
      )
    }
    reloadWidget()
  }
}
