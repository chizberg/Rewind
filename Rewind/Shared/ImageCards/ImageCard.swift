//
//  ImageCard.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 7. 11. 2026.
//

import SwiftUI

struct ImageCard<Photo: View, TitleBackdrop: View, CardShape: InsettableShape>: View {
  let title: String
  let date: ImageDate
  let titleStyle: ImageCardTitleStyle?
  let showsColors: Bool
  let shape: CardShape
  @ViewBuilder
  let photo: Photo
  @ViewBuilder
  let titleBackdrop: TitleBackdrop

  var body: some View {
    photo
      .overlay(alignment: .topLeading) {
        titleView
      }
      .overlay(alignment: .bottomLeading) {
        dateView
          .font(.footnote)
          .padding(imageCardCornerRadius - ImageDateView.cardRadius)
      }
      .clipShape(shape)
      .contentShape(Rectangle())
      .overlay {
        shape
          .strokeBorder(.white.opacity(0.2), lineWidth: 1)
      }
  }

  private var titleView: some View {
    Text(title)
      .multilineTextAlignment(.leading)
      .lineLimit(3)
      .font(.system(.body, design: .serif).bold())
      .foregroundStyle(titleStyle?.titleColor ?? .primary)
      .padding(imageCardCornerRadius - 10)
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .background {
        titleBackdrop
        LinearGradient(
          gradient: .easedFade(Color.black.opacity(titleDimming)),
          startPoint: .top,
          endPoint: .bottom
        )
      }
  }

  private var titleDimming: Double {
    showsColors ? titleStyle?.dimming ?? 0 : 0
  }

  @ViewBuilder
  private var dateView: some View {
    if showsColors {
      ImageDateView(date: date)
    } else {
      Text(date.description)
        .bold()
        .padding(7)
        .overlay {
          RoundedRectangle(cornerRadius: ImageDateView.cardRadius)
            .strokeBorder(lineWidth: 1)
        }
    }
  }
}

struct ImageCardPhoto<Photo: View>: View {
  @ViewBuilder
  let resizablePhoto: Photo

  var body: some View {
    resizablePhoto
      .scaledToFill()
      // to hide the unreadable gray line at the bottom
      .scaleEffect(1.08, anchor: .top)
  }
}

extension SwiftUI.Gradient {
  static func easedFade(_ color: SwiftUI.Color) -> SwiftUI.Gradient {
    SwiftUI.Gradient(stops: (0...16).map { index in
      let progress = Double(index) / 16
      return SwiftUI.Gradient.Stop(
        color: color.opacity(1 - UnitCurve.easeInOut.value(at: progress)),
        location: progress,
      )
    })
  }
}

let imageCardCornerRadius = 25.0
