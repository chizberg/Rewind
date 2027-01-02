//
//  WidgetView.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import SwiftUI
import WidgetKit

struct WidgetView: View {
  var entry: WidgetImageEntry
  @Environment(\.redactionReasons)
  private var redactionReasons
  @Environment(\.widgetRenderingMode)
  private var renderingMode
  @Environment(\.widgetContentMargins)
  private var contentMargins

  var body: some View {
    content
      .containerBackground(for: .widget) {
        SwiftUI.Color(uiColor: .secondarySystemBackground)
      }
      .widgetURL(deepLink)
  }

  @ViewBuilder
  private var content: some View {
    switch entry.content {
    case let .image(image):
      ImageCard(
        title: image.info.title,
        date: ImageDate(year: image.info.year, year2: image.info.year2),
        titleStyle: image.titleStyle,
        showsColors: renderingMode == .fullColor,
        shape: ContainerRelativeShape(),
      ) {
        SwiftUI.Color.clear
          .overlay {
            photo(image.image)
              .mask {
                let edge = SwiftUI.Color.black.opacity(renderingMode == .fullColor ? 1 : 0.3)
                LinearGradient(
                  stops: [
                    .init(color: edge, location: 0),
                    .init(color: .black, location: 0.5),
                    .init(color: edge, location: 1),
                  ],
                  startPoint: .top,
                  endPoint: .bottom,
                )
              }
          }
      } titleBackdrop: {
        if redactionReasons.isEmpty, renderingMode == .fullColor {
          SwiftUI.Color.clear
            .overlay(alignment: .top) {
              photo(image.image)
                .containerRelativeFrame([.horizontal, .vertical])
                .blur(radius: 20, opaque: true)
            }
            .clipped()
            .mask {
              LinearGradient(gradient: .easedFade(.black), startPoint: .top, endPoint: .bottom)
            }
        }
      }
    case let .unavailable(reason):
      VStack(spacing: 8) {
        Image(systemName: reason.symbol)
          .font(.title2)
        Text(reason.message)
          .font(.footnote.weight(.semibold))
          .multilineTextAlignment(.center)
      }
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(contentMargins)
    }
  }

  private func photo(_ image: UIImage) -> some View {
    ImageCardPhoto {
      Image(uiImage: image)
        .resizable()
        .widgetAccentedRenderingMode(.accentedDesaturated)
    }
  }

  private var deepLink: URL? {
    guard case let .image(image) = entry.content, image.info.cid > 0 else { return nil }
    return ImageDeepLink.url(cid: image.info.cid)
  }
}
