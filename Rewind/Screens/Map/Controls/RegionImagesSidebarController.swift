//
//  RegionImagesSidebarController.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 7. 12. 2026.
//

import UIKit
import VGSL

final class RegionImagesSidebarController: UIViewController, UIGestureRecognizerDelegate {
  private enum Posture {
    case flat
    case partiallyOpen
  }

  private static let handleWidth: CGFloat = 32

  private let content: UIViewController
  private let connection: UIViewController
  private let hostGeometry: HostGeometry
  private let onResize: (CGFloat) -> Void
  private let onInsetsChange: (NSDirectionalEdgeInsets) -> Void
  private let columnView = UIVisualEffectView(effect: .makeGlass())
  private let pan = UIPanGestureRecognizer()
  private var widthFraction: CGFloat
  private var dragWidth: CGFloat?
  private var visibility: MapState.SidebarVisibility
  private var insets: NSDirectionalEdgeInsets?
  private var posture = Posture.flat
  private let disposePool = AutodisposePool()

  init(
    content: UIViewController,
    connection: UIViewController,
    hostGeometry: HostGeometry,
    initialWidthFraction: CGFloat,
    visibility: ObservableVariable<MapState.SidebarVisibility>,
    onResize: @escaping (CGFloat) -> Void,
    onInsetsChange: @escaping (NSDirectionalEdgeInsets) -> Void,
  ) {
    self.content = content
    self.connection = connection
    self.hostGeometry = hostGeometry
    self.onResize = onResize
    self.onInsetsChange = onInsetsChange
    widthFraction = initialWidthFraction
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
    addChild(connection)
    view.addSubview(connection.view)
    connection.didMove(toParent: self)

    pan.addTarget(self, action: #selector(handlePan))
    pan.delegate = self
    columnView.addGestureRecognizer(pan)

    columnView.isHidden = visibility == .hidden
    view.addSubview(columnView)
    addHingeInteraction()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    guard content.parent === self else { return }
    let height = view.bounds.height
    let leadingSafeAreaInset = leadingSafeAreaInset
    let shownWidth = foldWidth ?? shownWidth
    let columnWidth = leadingSafeAreaInset + shownWidth
    let isShown = visibility == .shown
    columnView.frame = mirrored(
      CGRect(x: isShown ? 0 : -columnWidth, y: 0, width: columnWidth, height: height),
      in: view.bounds.width,
    )
    content.view.frame = mirrored(
      CGRect(x: leadingSafeAreaInset, y: 0, width: shownWidth, height: height),
      in: columnWidth,
    )
    let connectionX = isShown ? columnWidth : leadingSafeAreaInset
    let connectionWidth = view.bounds.width - connectionX - trailingSafeAreaInset
    connection.view.frame = mirrored(
      CGRect(
        origin: CGPoint(x: connectionX, y: view.safeAreaInsets.top),
        size: connection.view.sizeThatFits(CGSize(
          width: connectionWidth,
          height: .greatestFiniteMagnitude
        )),
      ),
      in: view.bounds.width,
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

  override func preferredContentSizeDidChange(
    forChildContentContainer container: any UIContentContainer
  ) {
    super.preferredContentSizeDidChange(forChildContentContainer: container)
    view.setNeedsLayout()
  }

  private var isRTL: Bool {
    view.effectiveUserInterfaceLayoutDirection == .rightToLeft
  }

  private var leadingSafeAreaInset: CGFloat {
    isRTL ? view.safeAreaInsets.right : view.safeAreaInsets.left
  }

  private var trailingSafeAreaInset: CGFloat {
    isRTL ? view.safeAreaInsets.left : view.safeAreaInsets.right
  }

  private var shownWidth: CGFloat {
    (dragWidth ?? widthFraction * view.bounds.width).clamp(200...max(200, 0.6 * view.bounds.width))
  }

  private var foldWidth: CGFloat? {
    guard posture == .partiallyOpen, let foldMiddle else { return nil }
    return foldMiddle - leadingSafeAreaInset
  }

  private var foldMiddle: CGFloat? {
    #if canImport(UIKit, _version: 9127.0.85)
    guard #available(iOS 27.1, *),
          let fold = view.reservedRegions(kind: .division)
            .first(where: { $0.frame.height > $0.frame.width })
    else { return nil }
    return isRTL ? view.bounds.width - fold.frame.midX : fold.frame.midX
    #else
    return nil
    #endif
  }

  private func addHingeInteraction() {
    #if canImport(UIKit, _version: 9127.0.85)
    guard #available(iOS 27.1, *) else { return }
    view.addInteraction(UIHingeInteraction { [weak self] _, update in
      guard let self else { return }
      let posture: Posture = update.hinge?.status == .partiallyOpen ? .partiallyOpen : .flat
      guard posture != self.posture else { return }
      self.posture = posture
      view.setNeedsLayout()
      UIView.animate(
        springDuration: BottomSheet.settleSpring.duration,
        bounce: BottomSheet.settleSpring.bounce,
      ) {
        self.view.layoutIfNeeded()
      }
    })
    #endif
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
    return foldWidth == nil
      && x > columnView.bounds.width - Self.handleWidth
      && abs(velocity.x) > abs(velocity.y)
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
      widthFraction = shownWidth / view.bounds.width
      dragWidth = nil
      onResize(widthFraction)
    case .cancelled:
      dragWidth = nil
    default:
      return
    }
    view.setNeedsLayout()
    view.layoutIfNeeded()
  }
}
