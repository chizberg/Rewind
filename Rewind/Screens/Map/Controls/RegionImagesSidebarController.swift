//
//  RegionImagesSidebarController.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 7. 12. 2026.
//

import UIKit

final class RegionImagesSidebarController: UIViewController {
  static let width: CGFloat = 400

  private let content: UIViewController
  private let onInsetsChange: (NSDirectionalEdgeInsets) -> Void
  private var insets: NSDirectionalEdgeInsets?

  init(
    content: UIViewController,
    onInsetsChange: @escaping (NSDirectionalEdgeInsets) -> Void,
  ) {
    self.content = content
    self.onInsetsChange = onInsetsChange
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let glassView = UIVisualEffectView(effect: .makeGlass())
    glassView.frame = view.bounds
    glassView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(glassView)

    addChild(content)
    content.view.backgroundColor = .clear
    view.addSubview(content.view)
    content.didMove(toParent: self)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
    content.view.frame = CGRect(
      x: isRTL ? 0 : view.bounds.width - Self.width,
      y: 0,
      width: Self.width,
      height: view.bounds.height,
    )
    let insets = NSDirectionalEdgeInsets(
      top: 0,
      leading: view.bounds.width,
      bottom: view.safeAreaInsets.bottom,
      trailing: 0,
    )
    if insets != self.insets {
      self.insets = insets
      onInsetsChange(insets)
    }
  }
}
