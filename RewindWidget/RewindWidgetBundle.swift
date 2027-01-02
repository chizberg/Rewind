//
//  RewindWidgetBundle.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import SwiftUI
import WidgetKit

@main
struct RewindWidgetBundle: WidgetBundle {
  var body: some Widget {
    NearbyImageWidget()
    RandomImageWidget()
    FavoriteImageWidget()
  }
}
