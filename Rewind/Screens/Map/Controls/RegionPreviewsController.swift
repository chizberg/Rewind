//
//  RegionPreviewsController.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 6. 12. 2026.
//

import UIKit
import VGSL

final class RegionPreviewsController: UIViewController {
  private let list: UIViewController
  private let makeSheet: () -> UIViewController
  private let makeSidebar: () -> UIViewController
  private var container: UIViewController?
  private let disposePool = AutodisposePool()

  init(
    list: UIViewController,
    isSidebar: ObservableVariable<Bool>,
    makeSheet: @escaping () -> UIViewController,
    makeSidebar: @escaping () -> UIViewController,
  ) {
    self.list = list
    self.makeSheet = makeSheet
    self.makeSidebar = makeSidebar
    super.init(nibName: nil, bundle: nil)
    isSidebar.currentAndNewValues.addObserver { [weak self] in
      self?.show(sidebar: $0)
    }.dispose(in: disposePool)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    view = HitTransparentView()
  }

  private func show(sidebar: Bool) {
    detach(list)
    list.view.transform = .identity
    list.view.alpha = 1
    list.additionalSafeAreaInsets = .zero
    if let container {
      detach(container)
    }
    let container = sidebar ? makeSidebar() : makeSheet()
    self.container = container
    addChild(container)
    container.view.frame = view.bounds
    container.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(container.view)
    container.didMove(toParent: self)
  }

  private func detach(_ child: UIViewController) {
    child.willMove(toParent: nil)
    child.view.removeFromSuperview()
    child.removeFromParent()
  }
}

final class HitTransparentView: UIView {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let view = super.hitTest(point, with: event)
    return view === self ? nil : view
  }
}
