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
  var mapStore: RootView.Map.Store
  var namespace: Namespace.ID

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
        namespace: namespace,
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
        return RegionImagesSidebarController(
          content: list,
          hostGeometry: sidebarGeometry,
          initialWidth: mapStore.sidebar.width,
          visibility: mapStore.state.ov.map(\.sidebar.visibility).skipRepeats(),
          onResize: { mapStore(.sidebarResized($0)) },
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
  var mapStore: RootView.Map.Store
  var container: Container
  var fullscreenProgress: ObservableVariable<CGFloat>?
  var isSheetAtTop: ObservedVariable<Bool>
  var zoomSourceViews: ZoomSourceViews?
  var namespace: Namespace.ID

  var body: some View {
    ImageList(
      viewStore: store,
      padding: 13,
      placeholders: placeholders,
      placeholderChange: mapStore.emptyResultCount,
      hint: emptyHint,
    )
    .environment(\.sheetFullscreenProgress, fullscreenProgress)
    .delayedModifier(
      value: isSheetAtTop.wrappedValue,
      delay: isSheetAtTop.wrappedValue ? 0.5 : 0,
    ) { view, isSheetAtTop in
      view.scrollIndicators(isSheetAtTop ? .automatic : .hidden)
    }
    .overlay(alignment: verticalBarEdge == .leading ? .topLeading : .topTrailing) {
      ZStack {
        if mapStore.toolbarKind == .map {
          favoritesAndSettings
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
      .ignoresSafeArea(edges: verticalBarEdge.map { Edge.Set($0) } ?? [])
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
        .frame(width: 46, height: 46)
        .transition(.blurReplace)
    }
  }

  private var favoritesAndSettings: some View {
    let isVertical = verticalBarEdge != nil
    let size = CGSize(width: 52, height: 46)
    let buttonSize = isVertical ? size.swapped() : size
    return AxisStack(axis: isVertical ? .vertical : .horizontal, spacing: 0) {
      Button {
        appStore(.imageList(.presentFavorites(source: .imageList(.favoritesButton))))
      } label: {
        Label("Favorites", systemImage: "star")
          .labelStyle(.iconOnly)
          .frame(size: buttonSize)
      }
      .accessibilityShowsLargeContentViewer()
      .zoomTransitionSource(.imageList(.favoritesButton))

      Button {
        appStore(.settings(.present))
      } label: {
        Label("Settings", systemImage: "gearshape")
          .labelStyle(.iconOnly)
          .frame(size: buttonSize)
      }
      .accessibilityShowsLargeContentViewer()
      .zoomTransitionSource(.settingsButton, namespace: namespace)
    }
    .imageScale(.large)
    .modify { view in
      if #available(iOS 26, *) {
        view.fontWeight(.medium)
      } else {
        view
      }
    }
    .dynamicTypeSize(.large)
    .foregroundStyle(.primary)
    .padding(isVertical ? .vertical : .horizontal, 2)
    .blurBackground(in: Capsule())
  }

  private var verticalBarEdge: Edge? {
    hostGeometry.verticalBarEdge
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

#if DEBUG
#Preview {
  @Previewable @State var graph = AppGraph()
  @Previewable @Namespace var namespace

  RegionPreviews(
    store: graph.regionImageListStore,
    appStore: graph.appStore,
    mapStore: graph.rootViewMapStore,
    namespace: namespace,
  )
  .environment(
    \.hostGeometry,
    HostGeometry(size: CGSize(width: 402, height: 874), safeAreaInsets: .zero)
  )
}
#endif
