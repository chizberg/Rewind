//
//  RewindAsyncImageTests.swift
//  RewindTests
//
//  Created by Aleksei Sherstnev on 23. 12. 2026.
//

import os
@testable import Rewind
import SwiftUI
import Testing
import UIKit

@MainActor
struct RewindAsyncImageTests {
  @Test func loadsWithAtLeastMediumPriority() async throws {
    let recorded = OSAllocatedUnfairLock<TaskPriority?>(initialState: nil)
    let image = LoadableUIImage { _ in
      recorded.withLock { $0 = Task.currentPriority }
      return UIImage()
    }
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(
      rootView: RewindAsyncImage(image, .medium) { Image(uiImage: $0) } placeholder: { Color.clear }
    )
    window.isHidden = false
    defer { window.isHidden = true }

    #expect(await eventually { recorded.withLock { $0 } != nil })
    let priority = try #require(recorded.withLock { $0 })
    #expect(priority >= .medium)
  }
}
