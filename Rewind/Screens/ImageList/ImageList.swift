//
//  ImageList.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 19.2.25..
//

import SwiftUI
import VGSL

struct ImageList: View {
  var viewStore: ImageListModel.Store
  var padding: CGFloat = 16
  var placeholders = EmptyListPlaceholder.general
  var placeholderChange = 0
  var hint: LocalizedStringResource?
  var scrollResetKey: AnyHashable?

  @State
  private var scrollPosition = ScrollPosition()
  @State
  private var placeholder: EmptyListPlaceholder?
  @Environment(\.hostGeometry)
  private var hostGeometry

  var body: some View {
    content
      .animation(.default, value: viewStore.images)
      .onAppear {
        if placeholder == nil {
          placeholder = placeholders.randomElement()
        }
      }
      .onChange(of: placeholderChange) {
        withAnimation {
          placeholder = placeholders.filter { $0.emoji != placeholder?.emoji }.randomElement()
        }
      }
  }

  @ViewBuilder
  private var content: some View {
    if !viewStore.images.isEmpty {
      ScrollView {
        let columnCount = columnCount
        let columns = (0..<columnCount).map { column in
          stride(from: column, to: viewStore.images.count, by: columnCount)
            .map { viewStore.images[$0] }
        }
        HStack(alignment: .top, spacing: spacing) {
          ForEach(columns.indices, id: \.self) { column in
            LazyVStack(spacing: spacing) {
              ForEach(columns[column]) { cell(image: $0) }
            }
            .padding(.top, columnCount > 1 && (columnCount - column) % 2 == 1 ? columnShift : 0)
            .frame(maxWidth: .infinity, alignment: .top)
          }
        }
        .padding(padding)
      }
      .scrollPosition($scrollPosition)
      .onChange(of: viewStore.sorting, scrollToTop)
      .onChange(of: scrollResetKey, scrollToTop)
    } else {
      ScrollView {
        HStack(spacing: 0) {
          Spacer(minLength: 0)
          VStack(spacing: 8) {
            if let placeholder {
              VStack(spacing: 8) {
                Text(verbatim: placeholder.emoji).font(.system(size: 56))
                Text(placeholder.title).font(.title2.weight(.semibold))
              }
              .id(placeholder.emoji)
              .transition(.blurReplace)
            }
            if let hint {
              Text(hint)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .transition(.opacity)
            }
          }
          .multilineTextAlignment(.center)
          .padding(.horizontal, 32)
          .animation(.default, value: hint?.key)
          .frame(height: BottomSheet.normalHeight)
          Spacer(minLength: 0)
        }
      }
    }
  }

  private func scrollToTop() {
    withAnimation {
      scrollPosition.scrollTo(edge: .top)
    }
  }

  private var columnCount: Int {
    guard let hostGeometry else {
      assertionFailure("ImageList is shown outside of a screen")
      return 2
    }
    let width = hostGeometry.size.width - hostGeometry.safeAreaInsets.horizontal.sum
      - padding * 2
    return max(1, Int(((width + spacing) / (maxCardWidth + spacing)).rounded(.up)))
  }

  private func cell(image: Model.Image) -> some View {
    Button {
      viewStore(.presentImage(image))
    } label: {
      ImageCardView(
        image: image,
        backgroundColor: SwiftUI.Color(uiColor: .secondarySystemBackground)
      )
    }
    .foregroundStyle(.primary)
    .zoomTransitionSource(.image(.listRow(viewStore.kind, image.cid)))
    .scrollTransition(.interactive) { content, phase in
      content.scaleEffect(1 - 0.1 * abs(phase.value))
    }
    .transition(.scale)
  }
}

struct ImageListScreen: View {
  var viewStore: ImageListModel.Store

  var body: some View {
    ImageList(viewStore: viewStore)
      .navigationTitle(viewStore.title)
      .toolbar { toolbar }
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    if let sorting = viewStore.sorting {
      ToolbarItem(placement: .topBarTrailing) {
        SortingMenu(viewStore: viewStore, sorting: sorting)
      }
    }
  }
}

struct SortingMenu: View {
  var viewStore: ImageListModel.Store
  var sorting: ImageSorting

  var body: some View {
    Menu(content: {
      Picker(
        "Sorting",
        selection: Binding(
          get: { sorting },
          set: { viewStore(.setSorting($0)) },
        ),
        content: {
          ForEach(ImageSorting.allCases) {
            Label($0.title, systemImage: $0.iconName)
          }
        },
      )
    }, label: {
      Image(systemName: "arrow.up.arrow.down")
    })
  }
}

private let columnShift: CGFloat = 60
private let spacing: CGFloat = 10
private let maxCardWidth: CGFloat = 250

struct ToolbarBackButton: View {
  @Environment(\.dismiss)
  private var dismiss

  var body: some View {
    Button {
      dismiss()
    } label: {
      Label("Back", systemImage: "chevron.left")
    }
  }
}

extension ImageSorting: Identifiable {
  var id: ImageSorting { self }

  fileprivate var title: LocalizedStringKey {
    switch self {
    case .dateAscending: "Date Ascending"
    case .dateDescending: "Date Descending"
    case .shuffle: "Shuffle"
    }
  }

  fileprivate var iconName: String {
    switch self {
    case .dateAscending: "arrow.up"
    case .dateDescending: "arrow.down"
    case .shuffle: "shuffle"
    }
  }
}

#if DEBUG
private let imageDetailsFactoryMock: ImageDetailsFactory = { _, source in
  let screenID = Screen.ID()
  let model = makeImageDetailsModel(
    modelImage: .mock,
    remote: Remote { _ in .mock },
    cachedDetails: nil,
    source: source,
    favoritesModel: .mock,
    showOnMap: { _ in },
    canOpenURL: { _ in false },
    urlOpener: { _ in },
    streetViewAvailability: .mock(.unavailable),
    translate: .mock("translated text"),
    colorizationModel: .constant(nil),
    extractModelImage: { _ in .mock },
    makeColorizationPicker: { _ in .mock(.mock) },
    pushScreen: { _ in },
    imageDetailsFactory: { _, _ in fatalError() },
    isLastScreen: .constant(true),
  )
  return Screen(.image(model.viewStore), id: screenID)
}

#Preview {
  @Previewable @State
  var store = makeImageListModel(
    title: "Images",
    kind: .cluster,
    source: .mock,
    images: (0..<10).map { idx in
      modified(.mock) {
        let year = Int.random(in: 1826...1995)
        let year2 = year + Int.random(in: 0...5)
        $0.date = ImageDate(
          year: year,
          year2: year2,
        )
        $0.cid = idx
      }
    },
    listUpdates: .empty,
    imageDetailsFactory: imageDetailsFactoryMock,
    sorting: .constant(.dateAscending),
    pushScreen: { _ in },
    isLastScreen: .constant(true),
  ).viewStore

  ImageList(viewStore: store)
    .environment(
      \.hostGeometry,
      HostGeometry(size: CGSize(width: 400, height: 800), safeAreaInsets: .zero)
    )
}

#Preview("empty") {
  @Previewable @State
  var store = makeImageListModel(
    title: "Images",
    kind: .cluster,
    source: .mock,
    images: [],
    listUpdates: .empty,
    imageDetailsFactory: imageDetailsFactoryMock,
    sorting: .constant(.dateAscending),
    pushScreen: { _ in },
    isLastScreen: .constant(true),
  ).viewStore

  ImageList(viewStore: store)
    .environment(
      \.hostGeometry,
      HostGeometry(size: CGSize(width: 400, height: 800), safeAreaInsets: .zero)
    )
}
#endif
