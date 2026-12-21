//
//  BottomSheet.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 18. 10. 2026.
//

import SwiftUI
import VGSL

final class BottomSheet: UIViewController, UIGestureRecognizerDelegate {
  static let normalHeight: CGFloat = 235.5
  static let settleSpring = Spring(duration: 0.5)

  struct State: Equatable {
    enum Detent: CaseIterable {
      case minimized
      case normal
      case fullscreen
    }

    var visibleHeight: CGFloat
    var detent: Detent
    var fullscreenProgress: CGFloat
    var velocity: CGFloat
    var bottomInset: CGFloat

    fileprivate var offset: CGFloat
  }

  @ObservableProperty
  private var state: State
  private let content: UIViewController
  private let sheetView = UIView()

  private let pan = UIPanGestureRecognizer()
  private let touchDown = UILongPressGestureRecognizer()
  private weak var scrollView: UIScrollView?
  private var contentOffsetObservation: NSKeyValueObservation?
  private let disposePool = AutodisposePool()

  private var isContentOffsetLocked = false
  private var isScrollingToTop = false
  private var pendingDetent: State.Detent?

  init(
    detent: ObservableVariable<State.Detent>,
    height: CGFloat,
    content: (ObservableVariable<State>) -> UIViewController,
  ) {
    let state = ObservableProperty(initialValue: State(
      sheetHeight: height,
      bottomInset: 0,
      offset: detent.value.offset(sheetHeight: height),
      detent: detent.value,
      velocity: 0,
    ))
    _state = state
    self.content = content(state.projectedValue.skipRepeats())
    super.init(nibName: nil, bundle: nil)
    detent.newValues.delay(0).addObserver { [weak self] in
      self?.set(detent: $0, animated: true)
    }.dispose(in: disposePool)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    view = PassthroughView(sheetView: sheetView)
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.addSubview(sheetView)

    addChild(content)
    content.view.frame = sheetView.bounds
    content.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    sheetView.addSubview(content.view)
    content.didMove(toParent: self)

    pan.addTarget(self, action: #selector(handlePan))
    pan.delegate = self
    view.addGestureRecognizer(pan)

    touchDown.addTarget(self, action: #selector(handleTouchDown))
    touchDown.minimumPressDuration = 0
    touchDown.cancelsTouchesInView = false
    touchDown.delegate = self
    view.addGestureRecognizer(touchDown)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    if sheetView.bounds.size != view.bounds.size
      || state.bottomInset != view.safeAreaInsets.bottom {
      sheetView.bounds.size = view.bounds.size
      sheetView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
      move(to: state.detent, velocity: 0)
    }
  }

  func set(detent: State.Detent, animated: Bool) {
    guard detent != state.detent else { return }
    guard touchDown.state != .began, touchDown.state != .changed else {
      pendingDetent = detent
      return
    }
    if animated {
      settle(to: detent, velocity: 0)
    } else {
      move(to: detent, velocity: 0)
    }
  }

  func gestureRecognizer(
    _: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer,
  ) -> Bool {
    if scrollView == nil,
       let scrollView = other.view as? UIScrollView,
       other === scrollView.panGestureRecognizer,
       scrollView.isVerticallyScrollable || scrollView.alwaysBounceVertical {
      track(scrollView: scrollView)
    }
    return true
  }

  func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
    if recognizer === pan {
      let translation = pan.translation(in: view)
      return abs(translation.y).isApproximatelyGreaterOrEqualThan(abs(translation.x))
    }
    return true
  }

  @objc
  private func handleTouchDown(recognizer: UILongPressGestureRecognizer) {
    switch recognizer.state {
    case .began:
      if let presentation = sheetView.layer.presentation() {
        apply(offset: presentation.affineTransform().ty, detent: state.detent, velocity: 0)
      }
      sheetView.layer.removeAllAnimations()
      if isContentOffsetLocked {
        scrollContentToTop(animated: false)
      }
    case .ended, .cancelled:
      if pan.state == .possible || pan.state == .failed {
        settle(to: pendingDetent ?? state.detent, velocity: 0)
      }
    default:
      break
    }
  }

  @objc
  private func handlePan(recognizer: UIPanGestureRecognizer) {
    switch recognizer.state {
    case .began, .changed:
      let translation = recognizer.translation(in: view).y
      recognizer.setTranslation(.zero, in: view)
      guard shouldMoveSheet(translation: translation) else {
        isContentOffsetLocked = false
        return
      }
      let draggedOffset = state.offset + translation
      apply(
        offset: draggedOffset.clamp(offset(for: .fullscreen)...offset(for: .minimized)),
        detent: state.detent,
        velocity: 0,
      )
    case .ended, .cancelled:
      let velocity = recognizer.velocity(in: view).y
      let detent = pendingDetent
        ?? (scrollView != nil && isSheetAtTop ? .fullscreen : detent(releasedWith: velocity))
      settle(to: detent, velocity: velocity)
    default:
      break
    }
  }

  private func shouldMoveSheet(translation: CGFloat) -> Bool {
    guard let scrollView, scrollView.isTracking, isSheetAtTop else { return true }
    let isContentAtTop = scrollView.contentOffset.y
      .isApproximatelyLessOrEqualThan(-scrollView.adjustedContentInset.top)
    return translation.isApproximatelyGreaterThan(0) && isContentAtTop
  }

  private func track(scrollView: UIScrollView) {
    self.scrollView = scrollView
    contentOffsetObservation = scrollView.observe(
      \.contentOffset,
      options: .old,
    ) { [weak self] scrollView, change in
      MainActor.assumeIsolated {
        guard let self, self.isContentOffsetLocked else { return }
        let y = scrollView.contentOffset.y
        let topY = -scrollView.adjustedContentInset.top
        if self.isScrollingToTop, !scrollView.isTracking, y > topY, y <= change.oldValue?.y ?? y {
          return
        }
        self.isScrollingToTop = false
        guard y.isApproximatelyNotEqualTo(
          topY,
          withAccuracy: 1 / scrollView.traitCollection.displayScale,
        ) else { return }
        scrollView.contentOffset.y = topY
      }
    }
    isContentOffsetLocked = false
    if !isSheetAtTop {
      lockContentOffset()
    }
  }

  private func lockContentOffset() {
    guard !isContentOffsetLocked else { return }
    isContentOffsetLocked = true
    scrollContentToTop(animated: true)
  }

  private func scrollContentToTop(animated: Bool) {
    guard let scrollView else { return }
    isScrollingToTop = animated
    UIView.performWithoutAnimation {
      scrollView.setContentOffset(
        CGPoint(x: scrollView.contentOffset.x, y: -scrollView.adjustedContentInset.top),
        animated: animated,
      )
    }
  }

  private func settle(to detent: State.Detent, velocity: CGFloat) {
    pendingDetent = nil
    let distance = offset(for: detent) - state.offset
    let initialVelocity = abs(distance) > 1 ? (velocity / distance).clamp(-30...30) : 0
    UIView.animate(
      springDuration: Self.settleSpring.duration,
      bounce: Self.settleSpring.bounce,
      initialSpringVelocity: initialVelocity,
      options: .allowUserInteraction,
    ) { [self] in
      move(to: detent, velocity: initialVelocity)
    } completion: { [self] finished in
      guard finished, isSheetAtTop, isContentOffsetLocked, let scrollView else { return }
      scrollView.setContentOffset(scrollView.contentOffset, animated: false)
      isContentOffsetLocked = false
    }
  }

  private func move(to detent: State.Detent, velocity: CGFloat) {
    apply(offset: offset(for: detent), detent: detent, velocity: velocity)
  }

  private func apply(offset: CGFloat, detent: State.Detent, velocity: CGFloat) {
    sheetView.transform = CGAffineTransform(translationX: 0, y: offset)
    state = State(
      sheetHeight: detentHeight,
      bottomInset: view.safeAreaInsets.bottom,
      offset: offset,
      detent: detent,
      velocity: velocity,
    )
    if !isSheetAtTop {
      lockContentOffset()
    }
  }

  private func offset(for detent: State.Detent) -> CGFloat {
    detent.offset(sheetHeight: detentHeight)
  }

  private var detentHeight: CGFloat {
    sheetView.bounds.height - view.safeAreaInsets.bottom
  }

  private func detent(releasedWith velocity: CGFloat) -> State.Detent {
    let detents = State.Detent.allCases
    if velocity > 500 {
      return detents.last { offset(for: $0) > state.offset } ?? .minimized
    }
    if velocity < -500 {
      return detents.first { offset(for: $0) < state.offset } ?? .fullscreen
    }
    return detents.min {
      abs(offset(for: $0) - state.offset) < abs(offset(for: $1) - state.offset)
    } ?? state.detent
  }

  private var isSheetAtTop: Bool {
    state.offset.isApproximatelyEqualTo(offset(for: .fullscreen))
  }
}

extension BottomSheet.State {
  init(
    sheetHeight: CGFloat,
    bottomInset: CGFloat,
    offset: CGFloat,
    detent: Detent,
    velocity: CGFloat,
  ) {
    let normalOffset = Detent.normal.offset(sheetHeight: sheetHeight)
    self.init(
      visibleHeight: sheetHeight - offset,
      detent: detent,
      fullscreenProgress: (1 - offset / normalOffset).clamp(0...1),
      velocity: velocity,
      bottomInset: bottomInset,
      offset: offset,
    )
  }
}

extension BottomSheet.State.Detent {
  fileprivate func offset(sheetHeight: CGFloat) -> CGFloat {
    switch self {
    case .minimized: sheetHeight - 58
    case .normal: sheetHeight - BottomSheet.normalHeight
    case .fullscreen: 0
    }
  }
}

private final class PassthroughView: UIView {
  private let sheetView: UIView

  init(sheetView: UIView) {
    self.sheetView = sheetView
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let modelY = sheetView.transform.ty
    let presentedY = sheetView.layer.presentation()?.affineTransform().ty ?? modelY
    let pointInModelSpace = CGPoint(x: point.x, y: point.y + modelY - presentedY)
    return sheetView.hitTest(convert(pointInModelSpace, to: sheetView), with: event)
  }
}

#if DEBUG
#Preview {
  @Previewable @State
  var detent = BottomSheet.State.Detent.normal

  ZStack(alignment: .top) {
    Color.blue.ignoresSafeArea()

    GeometryReader { geometry in
      ViewControllerRepresentable {
        BottomSheet(detent: .constant(.normal), height: geometry.size.height) { _ in
          UIHostingController(rootView: ScrollView {
            LazyVStack {
              ForEach(0..<50) { i in
                Text("Row \(i)")
                  .frame(maxWidth: .infinity, minHeight: 44)
              }
            }
          })
        }
      } updater: { vc in
        vc.set(detent: detent, animated: true)
      }
    }
    .ignoresSafeArea()

    Picker("Detent", selection: $detent) {
      ForEach(BottomSheet.State.Detent.allCases, id: \.self) { detent in
        Text(String(describing: detent))
      }
    }
    .pickerStyle(.segmented)
    .padding()
  }
}
#endif
