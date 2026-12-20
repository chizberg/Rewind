//
//  RegionImagesSidebarController.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 7. 12. 2026.
//

import UIKit
import VGSL

final class RegionImagesSidebarController: UIViewController, UIGestureRecognizerDelegate {
  private static let handleWidth: CGFloat = 20

  private let content: UIViewController
  private let hostGeometry: HostGeometry
  private let onResize: (CGFloat) -> Void
  private let onInsetsChange: (NSDirectionalEdgeInsets) -> Void
  private let columnView = UIVisualEffectView(effect: .makeGlass())
  private let pan = UIPanGestureRecognizer()
  private var width: CGFloat
  private var dragWidth: CGFloat?
  private var visibility: MapState.SidebarVisibility
  private var insets: NSDirectionalEdgeInsets?
  private let disposePool = AutodisposePool()

  init(
    content: UIViewController,
    hostGeometry: HostGeometry,
    initialWidth: CGFloat,
    visibility: ObservableVariable<MapState.SidebarVisibility>,
    onResize: @escaping (CGFloat) -> Void,
    onInsetsChange: @escaping (NSDirectionalEdgeInsets) -> Void,
  ) {
    self.content = content
    self.hostGeometry = hostGeometry
    self.onResize = onResize
    self.onInsetsChange = onInsetsChange
    width = initialWidth
    self.visibility = visibility.value
    super.init(nibName: nil, bundle: nil)
    visibility.newValues.delay(0).addObserver { [weak self] in
      self?.set(visibility: $0)
    }.dispose(in: disposePool)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    view = HitTransparentView()
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    addChild(content)
    content.view.backgroundColor = .clear
    columnView.contentView.addSubview(content.view)
    content.didMove(toParent: self)

    pan.addTarget(self, action: #selector(handlePan))
    pan.delegate = self
    columnView.addGestureRecognizer(pan)

    columnView.isHidden = visibility == .hidden
    view.addSubview(columnView)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    let height = view.bounds.height
    let sideInset = isRTL ? view.safeAreaInsets.right : view.safeAreaInsets.left
    let shownWidth = shownWidth
    let columnWidth = sideInset + shownWidth
    let isShown = visibility == .shown
    columnView.frame = mirrored(
      CGRect(x: isShown ? 0 : -columnWidth, y: 0, width: columnWidth, height: height),
      in: view.bounds.width,
    )
    content.view.frame = mirrored(
      CGRect(x: sideInset, y: 0, width: shownWidth, height: height),
      in: columnWidth,
    )
    hostGeometry.update(from: content.view)
    let insets = NSDirectionalEdgeInsets(
      top: 0,
      leading: isShown ? columnWidth : 0,
      bottom: view.safeAreaInsets.bottom,
      trailing: 0,
    )
    if insets != self.insets {
      self.insets = insets
      onInsetsChange(insets)
    }
  }

  private var isRTL: Bool {
    view.effectiveUserInterfaceLayoutDirection == .rightToLeft
  }

  private var shownWidth: CGFloat {
    max(200, min(dragWidth ?? width, 0.6 * view.bounds.width))
  }

  private func mirrored(_ rect: CGRect, in width: CGFloat) -> CGRect {
    isRTL ? modified(rect) { $0.origin.x = width - rect.maxX } : rect
  }

  private func set(visibility: MapState.SidebarVisibility) {
    guard visibility != self.visibility else { return }
    dragWidth = nil
    pan.isEnabled = false
    pan.isEnabled = true
    self.visibility = visibility
    columnView.isHidden = false
    view.setNeedsLayout()
    UIView.animate(
      springDuration: BottomSheet.settleSpring.duration,
      bounce: BottomSheet.settleSpring.bounce,
    ) {
      self.view.layoutIfNeeded()
    } completion: { [weak self] _ in
      guard let self, self.visibility == .hidden else { return }
      columnView.isHidden = true
    }
  }

  func gestureRecognizerShouldBegin(_: UIGestureRecognizer) -> Bool {
    let velocity = pan.velocity(in: view)
    let location = CGRect(origin: pan.location(in: columnView), size: .zero)
    let x = mirrored(location, in: columnView.bounds.width).minX
    return x > columnView.bounds.width - Self.handleWidth && abs(velocity.x) > abs(velocity.y)
  }

  func gestureRecognizer(
    _: UIGestureRecognizer,
    shouldBeRequiredToFailBy _: UIGestureRecognizer,
  ) -> Bool {
    true
  }

  @objc
  private func handlePan(recognizer: UIPanGestureRecognizer) {
    switch recognizer.state {
    case .began:
      dragWidth = shownWidth
    case .changed:
      guard let dragWidth else {
        assertionFailure("pan changed without a drag width")
        return
      }
      let translation = recognizer.translation(in: view).x
      recognizer.setTranslation(.zero, in: view)
      self.dragWidth = dragWidth + (isRTL ? -translation : translation)
    case .ended:
      width = shownWidth
      dragWidth = nil
      onResize(width)
    case .cancelled:
      dragWidth = nil
    default:
      return
    }
    view.setNeedsLayout()
    view.layoutIfNeeded()
  }
}
