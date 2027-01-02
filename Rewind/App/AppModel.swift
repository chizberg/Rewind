//
//  AppModel.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 17.2.25.
//

import Foundation
import SwiftUI
import VGSL

typealias AppModel = Reducer<AppState, AppAction>

struct AppState {
  enum Tab: Hashable {
    case map
    case favorites
    case settings
  }

  var selectedTab: Tab
  var onboardingStore: Identified<OnboardingViewModel.Store>?
  var searchStore: Identified<SearchViewStore>?
  var alertModel: Identified<AlertParams>?
  var gradientScheme: GradientScheme
  var connectionProblem: ConnectionProblem?

  var navigationPath: [Screen]
}

enum AppAction {
  enum ImageDetails {
    case present(Model.Image, source: TransitionSource)
  }

  enum ImageList {
    case present(
      [Model.Image],
      kind: ImageListKind,
      source: TransitionSource?,
      title: LocalizedStringKey,
    )
  }

  enum Onboarding {
    case dismiss
  }

  enum Search {
    case present
    case dismiss
  }

  enum Alert {
    case present(AlertParams?)
    case dismiss
  }

  enum Navigation {
    case stackChanged([Screen])
    case popToRoot
  }

  enum Internal {
    case navigatedToRoot
  }

  case imageDetails(ImageDetails)
  case imageList(ImageList)
  case selectTab(AppState.Tab)
  case showOnMap(Coordinate)
  case openImage(cid: Int)
  case onboarding(Onboarding)
  case search(Search)
  case alert(Alert)
  case setGradientScheme(GradientScheme)
  case setConnectionProblem(ConnectionProblem?)
  case connectionTapped
  case navigation(Navigation)
  case `internal`(Internal)
}

typealias UrlOpener = (URL?) -> Void
typealias ImageDetailsFactory = (Model.Image, TransitionSource?) -> Screen

func makeAppModel(
  imageDetailsFactory: @escaping ImageDetailsFactory,
  searchModelFactory: @escaping () -> SearchModel,
  performMapAction: @escaping (MapAction.External) -> Void,
  onboardingViewModel: OnboardingViewModel?,
  settings: Property<SettingsState>,
  requestAppStoreReview: @escaping () -> Void,
  checkConnection: @escaping () -> Void,
  pushScreen: @escaping (Screen) -> Void,
  popToRoot: @escaping () -> Void,
  openedScreens: Variable<[Screen]>,
  loadImage: @escaping (Int) async throws -> Model.Image,
) -> AppModel {
  AppModel(initial: .makeInitial(
    onboardingViewModel: onboardingViewModel,
    settingsState: settings.value,
  )) { state, action, effect, asyncEffect in
    switch action {
    case let .imageDetails(detailsAction):
      guard openedScreens.value.isEmpty else { return }
      switch detailsAction {
      case let .present(image, source):
        let screen = imageDetailsFactory(image, source)
        effect { pushScreen(screen) }
      }
    case let .imageList(listAction):
      guard openedScreens.value.isEmpty else { return }
      switch listAction {
      case let .present(images, kind, source, title):
        let screen = makeImageListScreen(
          title: title,
          kind: kind,
          source: source,
          images: images,
          listUpdates: .empty,
          imageDetailsFactory: imageDetailsFactory,
          sorting: settings.sorting,
          pushScreen: pushScreen,
          openedScreens: openedScreens,
        )
        effect { pushScreen(screen) }
      }
    case let .selectTab(tab):
      state.selectedTab = tab
    case let .showOnMap(coordinate):
      state.selectedTab = .map
      effect {
        popToRoot()
        performMapAction(.focusOn(coordinate, zoom: 17))
      }
    case let .openImage(cid):
      if case let .image(store) = openedScreens.value.last?.value, store.image.cid == cid {
        asyncEffect(.cancel(id: openImageEffectID))
        return
      }
      let topScreenID = openedScreens.value.last?.id
      let focusesMap = openedScreens.value.isEmpty && state.selectedTab == .map
      asyncEffect(.perform(id: openImageEffectID) { anotherAction in
        do {
          let image = try await loadImage(cid)
          guard !Task.isCancelled, openedScreens.value.last?.id == topScreenID else { return }
          if focusesMap, let coordinate = image.coordinate {
            performMapAction(.focusOn(coordinate, zoom: 17))
          }
          await anotherAction(.search(.dismiss))
          pushScreen(imageDetailsFactory(image, nil))
        } catch {
          guard !Task.isCancelled, openedScreens.value.last?.id == topScreenID else { return }
          await anotherAction(.alert(.present(.nonCancelledError(
            title: "Unable to load image data", error: error,
          ))))
        }
      })
    case let .onboarding(onboardingAction):
      switch onboardingAction {
      case .dismiss:
        state.onboardingStore = nil
      }
    case let .search(searchAction):
      switch searchAction {
      case .present:
        state.searchStore = Identified(
          value: searchModelFactory().viewStore.bimap(
            state: { $0 },
            action: { .external($0) },
          ),
        )
      case .dismiss:
        state.searchStore = nil
      }
    case let .alert(alertAction):
      switch alertAction {
      case let .present(alertModel):
        guard let alertModel else { return }
        state.alertModel = Identified(value: alertModel)
      case .dismiss:
        state.alertModel = nil
      }
    case let .setGradientScheme(gradientScheme):
      state.gradientScheme = gradientScheme
    case let .setConnectionProblem(problem):
      state.connectionProblem = problem
    case .connectionTapped:
      guard let problem = state.connectionProblem else { return }
      state.alertModel = Identified(value: AlertParams(
        title: problem.title,
        message: problem.message,
        actions: [
          AlertParams.AlertAction(title: "Check again", handler: checkConnection),
          AlertParams.AlertAction(title: "OK"),
        ],
      ))
    case let .navigation(navigation):
      switch navigation {
      case let .stackChanged(path):
        if !state.navigationPath.isEmpty, path.isEmpty {
          asyncEffect(.anotherAction(.internal(.navigatedToRoot)))
        }

        state.navigationPath = path
      case .popToRoot:
        effect { popToRoot() }
      }
    case let .internal(`internal`):
      switch `internal` {
      case .navigatedToRoot:
        effect {
          performMapAction(.previewClosed)
          requestAppStoreReview()
        }
      }
    }
  }
}

private let openImageEffectID = "openImage"

extension AlertParams {
  static func nonCancelledError(
    title: LocalizedStringResource,
    error: Error,
  ) -> AlertParams? {
    guard !(error is CancellationError) else { return nil }
    return .error(title: title, error: error)
  }

  static func error(
    title: LocalizedStringResource,
    error: Error,
  ) -> AlertParams {
    let errorDescription = String(describing: error)
    return AlertParams(
      title: title,
      message: LocalizedStringResource(stringLiteral: errorDescription),
      actions: [
        AlertAction(
          title: "Copy to clipboard",
          handler: {
            UIPasteboard.general.string = errorDescription
          },
        ),
        AlertAction(
          title: "OK",
        ),
      ],
    )
  }

  static func info(
    title: LocalizedStringResource,
    message: LocalizedStringResource,
  ) -> AlertParams {
    AlertParams(
      title: title,
      message: message,
      actions: [
        AlertAction(
          title: "OK",
        ),
      ],
    )
  }
}

extension AppState {
  fileprivate static func makeInitial(
    onboardingViewModel: OnboardingViewModel?,
    settingsState: SettingsState,
  ) -> AppState {
    AppState(
      selectedTab: .map,
      onboardingStore: onboardingViewModel.map {
        Identified(value: $0.viewStore)
      },
      searchStore: nil,
      alertModel: nil,
      gradientScheme: settingsState.gradientScheme,
      connectionProblem: nil,
      navigationPath: [],
    )
  }
}

#if DEBUG
extension AppModel {
  static let mock = AppModel(
    initial: .makeInitial(
      onboardingViewModel: nil,
      settingsState: .default,
    ),
    reduce: { _, _, _, _ in }, // 🩼 - should make a full-working AppModel mock
  )
}
#endif
