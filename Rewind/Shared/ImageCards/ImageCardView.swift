//
//  ImageCardView.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 18. 10. 2026.
//

import SwiftUI
import VGSL

struct ImageCardView: View {
  var image: Model.Image
  var backgroundColor: SwiftUI.Color

  @State
  private var titleStyle: ImageCardTitleStyle?
  @Environment(\.sheetFullscreenProgress)
  private var sheetFullscreenProgress

  var body: some View {
    ImageCard(
      title: image.title,
      date: image.date,
      titleStyle: titleStyle,
      showsColors: true,
      shape: RoundedRectangle(cornerRadius: imageCardCornerRadius),
    ) {
      background
        .aspectRatio(3 / 4, contentMode: .fit)
        .overlay {
          imageView
        }
    } titleBackdrop: {
      VariableBlurView(gradient: .easedFade(.black), maxRadius: 20)
    }
  }

  @ViewBuilder
  private var background: some View {
    if let sheetFullscreenProgress {
      ViewRepresentable {
        SheetCardBackgroundView(fullscreenProgress: sheetFullscreenProgress)
      }
    } else {
      backgroundColor
    }
  }

  private var imageView: some View {
    RewindAsyncImage(image.image, .medium) { loaded in
      ImageCardPhoto {
        Image(uiImage: loaded)
          .resizable()
      }
      .task(id: loaded) {
        let style = await ImageCardTitleStyle.measure(
          loaded,
          widthToHeight: 3 / 4,
          captionFraction: 0.3,
        )
        withAnimation {
          titleStyle = style
        }
      }
    } placeholder: {
      SwiftUI.Color.clear.overlay {
        DelayedProgressView()
      }
    }
  }
}

private final class SheetCardBackgroundView: UIView {
  private let fillView = UIView()
  private let disposePool = AutodisposePool()

  init(fullscreenProgress: ObservableVariable<CGFloat>) {
    super.init(frame: .zero)
    backgroundColor = .imageCardBackground
    fillView.backgroundColor = .secondarySystemBackground
    fillView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(fillView)
    fullscreenProgress.currentAndNewValues.addObserver { [weak self] in
      self?.fillView.alpha = $0
    }.dispose(in: disposePool)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}

extension EnvironmentValues {
  @Entry
  var sheetFullscreenProgress: ObservableVariable<CGFloat>?
}

#if DEBUG
#Preview("panorama touch test") {
  ImageCardView(
    image: modified(.mock) {
      $0.image = .panorama
    },
    backgroundColor: SwiftUI.Color(uiColor: .secondarySystemBackground),
  )
  .frame(height: 300)
  .onTapGesture {
    debugLog("foo")
  }
}
#endif

extension UIColor {
  fileprivate static let imageCardBackground = UIColor(dynamicProvider: { trait in
    switch trait.userInterfaceStyle {
    case .dark: .black.withAlphaComponent(0.3)
    case .light, .unspecified: fallthrough
    @unknown default: .white.withAlphaComponent(0.6)
    }
  })
}
