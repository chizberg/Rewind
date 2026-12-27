//
//  RegionPreviews.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 7. 12. 2026.
//

import SwiftUI
import VGSL

struct RegionPreviews: View {
  var store: ImageListModel.Store
  var appStore: AppModel.Store
  var mapStore: MapView.Map.Store

  @Environment(\.hostGeometry)
  private var hostGeometry
  @Environment(\.zoomSourceViews)
  private var zoomSourceViews

  var body: some View {
    if let hostGeometry {
      ViewControllerRepresentable {
        makeController(hostGeometry: hostGeometry)
      }
      .ignoresSafeArea()
    }
  }

  private func makeController(hostGeometry: HostGeometry) -> RegionPreviewsController {
    func makeList(in container: RegionImageList.Container) -> RegionImageList {
      let fullscreenProgress: ObservableVariable<CGFloat>? = switch container {
      case let .sheet(state, _): state.map(\.fullscreenProgress).skipRepeats()
      case .sidebar: nil
      }
      return RegionImageList(
        store: store,
        appStore: appStore,
        mapStore: mapStore,
        container: container,
        fullscreenProgress: fullscreenProgress,
        isSheetAtTop: (fullscreenProgress?.map { $0 == 1 }.skipRepeats() ?? .constant(true))
          .asObservedVariable(),
        zoomSourceViews: zoomSourceViews,
      )
    }
    let sidebarGeometry = HostGeometry(size: .zero, safeAreaInsets: .zero)
    let list = UIHostingController(rootView: makeList(in: .sidebar(sidebarGeometry)))
    return RegionPreviewsController(
      list: list,
      isSidebar: mapStore.state.ov.map { $0.previewsLayout == .sidebar }.skipRepeats(),
      makeSheet: {
        BottomSheet(
          detent: mapStore.state.ov
            .compactMap(valueIfNil: .normal) { $0.previewsLayout.sheet?.detent }.skipRepeats(),
          height: hostGeometry.size.height,
        ) { state in
          list.rootView = makeList(in: .sheet(state, hostGeometry))
          let wrapper = RegionImagesSheetController(content: list, state: state)
          state.newValues.addObserver { state in
            let animation = Animation.interpolatingSpring(
              BottomSheet.settleSpring,
              initialVelocity: state.velocity,
            )
            withAnimation(UIView.inheritedAnimationDuration > 0 ? animation : nil) {
              mapStore(.sheetStateChanged(state))
            }
          }.dispose(in: wrapper.disposePool)
          return wrapper
        }
      },
      makeSidebar: {
        list.rootView = makeList(in: .sidebar(sidebarGeometry))
        let connection = UIHostingController(rootView: ConnectionOverlay(
          appStore: appStore,
          isShown: true
        ))
        connection.sizingOptions = .preferredContentSize
        connection.safeAreaRegions = []
        connection.view.backgroundColor = .clear
        return RegionImagesSidebarController(
          content: list,
          connection: connection,
          hostGeometry: sidebarGeometry,
          initialWidthFraction: mapStore.sidebar.widthFraction,
          visibility: mapStore.state.ov.map(\.sidebar.visibility).skipRepeats(),
          onResize: { mapStore(.sidebarResized(widthFraction: $0)) },
          onInsetsChange: { mapStore(.sidebarInsetsChanged($0)) },
        )
      },
    )
  }
}

// A separate view so the stores are read in body and stay live inside the hosting controller
private struct RegionImageList: View {
  enum Container {
    case sheet(ObservableVariable<BottomSheet.State>, HostGeometry)
    case sidebar(HostGeometry)
  }

  var store: ImageListModel.Store
  var appStore: AppModel.Store
  var mapStore: MapView.Map.Store
  var container: Container
  var fullscreenProgress: ObservableVariable<CGFloat>?
  var isSheetAtTop: ObservedVariable<Bool>
  var zoomSourceViews: ZoomSourceViews?

  var body: some View {
    ImageList(
      viewStore: store,
      padding: 13,
      placeholders: placeholders,
      placeholderChange: mapStore.emptyResultCount,
      hint: emptyHint,
      scrollResetKey: ScrollResetKey(imageIDs: Set(store.images.map(\.cid)), isSidebar: isSidebar),
    )
    .onScrollGeometryChange(for: MapState.Previews.ListPosition.self) { geometry in
      geometry.contentOffset.y
        .isApproximatelyGreaterThan(-geometry.contentInsets.top, withAccuracy: 1) ? .scrolled : .top
    } action: { _, position in
      mapStore(.listPositionChanged(position))
    }
    .environment(\.sheetFullscreenProgress, fullscreenProgress)
    .delayedModifier(
      value: isSheetAtTop.wrappedValue,
      delay: isSheetAtTop.wrappedValue ? 0.5 : 0,
    ) { view, isSheetAtTop in
      view.scrollIndicators(isSheetAtTop ? .automatic : .hidden)
    }
    .overlay(alignment: verticalBarEdge == .leading ? .topLeading : .topTrailing) {
      ZStack {
        if mapStore.toolbarKind == .map, let sorting = store.sorting {
          SortingMenu(viewStore: store, sorting: sorting)
            .imageScale(.large)
            .foregroundStyle(.primary)
            .frame(width: buttonSize, height: buttonSize)
            .blurBackground(in: Circle())
            .overlay(alignment: verticalBarEdge == .leading ? .topTrailing : .topLeading) {
              loadingIndicator
                .alignmentGuide(.leading) { $0.width + 8 }
                .alignmentGuide(.trailing) { _ in -8 }
            }
            .animation(.default, value: mapStore.isLoading)
            .padding(15)
            .transition(.blurReplace)
        }
      }
      .animation(.default, value: mapStore.toolbarKind)
    }
    .overlay {
      if mapStore.previewsLayout.sheet?.detent == .minimized {
        Color.clear
          .contentShape(Rectangle())
          .ignoresSafeArea()
          .onTapGesture {
            mapStore(.setSheetDetent(.normal))
          }
      }
    }
    .environment(\.gradientScheme, appStore.gradientScheme)
    .environment(\.maxRange, mapStore.selectedImageKind.maxRange)
    .environment(\.zoomSourceViews, zoomSourceViews)
    .environment(\.hostGeometry, hostGeometry)
  }

  @ViewBuilder
  private var loadingIndicator: some View {
    if mapStore.isLoading {
      ProgressView()
        .frame(width: buttonSize, height: buttonSize)
        .transition(.blurReplace)
    }
  }

  private var verticalBarEdge: Edge? {
    hostGeometry.verticalBarEdge
  }

  private var isSidebar: Bool {
    if case .sidebar = container { true } else { false }
  }

  private var hostGeometry: HostGeometry {
    switch container {
    case let .sheet(_, hostGeometry), let .sidebar(hostGeometry): hostGeometry
    }
  }

  private var placeholders: [EmptyListPlaceholder] {
    mapStore.isYearRangeModified ? EmptyListPlaceholder.map : EmptyListPlaceholder.general
  }

  private var emptyHint: LocalizedStringResource? {
    if mapStore.isYearRangeModified {
      return "Try widening the years"
    }
    if mapStore.selectedImageKind == .painting {
      return "Try switching to photos"
    }
    if !mapStore.isMapZoomedOut {
      return "Try moving the map or zooming out"
    }
    return nil
  }
}

private let buttonSize: CGFloat = 46

#if DEBUG
#Preview {
  @Previewable @State var graph = AppGraph()

  RegionPreviews(
    store: graph.regionImageListStore,
    appStore: graph.appStore,
    mapStore: graph.mapViewStore,
  )
  .environment(
    \.hostGeometry,
    HostGeometry(size: CGSize(width: 402, height: 874), safeAreaInsets: .zero)
  )
}
#endif

extension RegionImageList {
  private struct ScrollResetKey: Hashable {
    var imageIDs: Set<Int>
    var isSidebar: Bool
  }
}
