//
//  ConnectionMonitor.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 26. 12. 2026.
//

import Foundation
import SwiftUI
import VGSL

enum ConnectionProblem {
  case noInternet
  case pastvuBlocked
  case pastvuDown
}

enum ProbeOutcome {
  case ok
  case serverError
  case noResponse
}

@MainActor
final class ConnectionMonitor {
  private let check: () async -> ConnectionProblem?
  private let problem: Property<ConnectionProblem?>
  private var runningCheck: Task<Void, Never>?

  init(
    check: @escaping () async -> ConnectionProblem?,
    problem: Property<ConnectionProblem?>,
  ) {
    self.check = check
    self.problem = problem
  }

  func requestSucceeded() {
    guard problem.value != nil else { return }
    recheck()
  }

  func requestFailed() {
    recheck()
  }

  func recheck() {
    guard runningCheck == nil else { return }
    startCheck()
  }

  func networkChanged() {
    runningCheck?.cancel()
    startCheck()
  }

  private func startCheck() {
    runningCheck = Task {
      let result = await check()
      guard !Task.isCancelled else { return }
      problem.value = result
      runningCheck = nil
    }
  }
}

extension ConnectionProblem {
  static func classify(
    apple: ProbeOutcome,
    cloudflare: ProbeOutcome,
    image: ProbeOutcome,
    api: ProbeOutcome,
  ) -> ConnectionProblem? {
    switch (image: image, api: api) {
    case (image: .ok, api: .ok): nil
    case _ where apple != .ok: .noInternet
    case (image: .serverError, api: _), (image: _, api: .serverError): .pastvuDown
    case (image: .ok, api: .noResponse): .pastvuDown
    case (image: .noResponse, api: .ok): .pastvuBlocked
    case (image: .noResponse, api: .noResponse): cloudflare == .ok ? .pastvuDown : .pastvuBlocked
    }
  }

  static func probe() async -> ConnectionProblem? {
    async let apple = outcome(
      of: request("https://captive.apple.com/hotspot-detect.html", timeout: 5),
      isValid: { String(bytes: $0, encoding: .utf8)?.contains("Success") == true },
    )
    // Cloudflare serves this page itself, without PastVu's server,
    // so an answer means the network reaches Cloudflare.
    async let cloudflare = outcome(of: request("https://img.pastvu.com/cdn-cgi/trace", timeout: 5))
    // Russian providers cut Cloudflare connections after about 16 KB, so 64 KB reveals the cut.
    // If the photo is deleted, a 404 still counts as an answer; only this cut goes undetected.
    async let image = outcome(
      of: modified(request("https://img.pastvu.com/d/k/m/2/km2csixiqqo2wbcpz2.jpg", timeout: 10)) {
        $0.setValue("bytes=0-65535", forHTTPHeaderField: "Range")
      },
    )
    async let api = outcome(
      of: request(
        "https://api.pastvu.com/api2?method=photo.giveForPage&params=%7B%22cid%22:1%7D",
        timeout: 10,
      ),
    )
    return await classify(apple: apple, cloudflare: cloudflare, image: image, api: api)
  }

  var title: LocalizedStringResource {
    switch self {
    case .noInternet: "No internet connection"
    case .pastvuBlocked: "PastVu is unreachable from your network"
    case .pastvuDown: "PastVu isn't responding"
    }
  }

  var shortTitle: LocalizedStringResource {
    switch self {
    case .noInternet: "No internet"
    case .pastvuBlocked: "PastVu unreachable"
    case .pastvuDown: "PastVu not responding"
    }
  }

  var color: SwiftUI.Color {
    switch self {
    case .noInternet: .gray
    case .pastvuBlocked: .orange
    case .pastvuDown: .red
    }
  }

  var message: LocalizedStringResource {
    switch self {
    case .noInternet: "Photos will load once you're back online"
    case .pastvuBlocked:
      "Your provider seems to be restricting access. Try turning on a VPN or switching its server."
    case .pastvuDown: "The problem is on PastVu's side, your connection is fine"
    }
  }

  private static func request(_ string: String, timeout: TimeInterval) -> URLRequest {
    modified(URLRequest(url: URL(string: string)!)) {
      $0.timeoutInterval = timeout
    }
  }

  private static func outcome(
    of request: URLRequest,
    isValid: (Data) -> Bool = { _ in true },
  ) async -> ProbeOutcome {
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    guard let (data, response) = try? await session.data(for: request) else {
      return .noResponse
    }
    if let httpResponse = response as? HTTPURLResponse,
       (500..<600).contains(httpResponse.statusCode) {
      return .serverError
    }
    return isValid(data) ? .ok : .noResponse
  }
}

extension Remote {
  func monitored(by monitor: ConnectionMonitor) -> Remote<Args, Response> {
    onSuccess {
      Task { @MainActor in monitor.requestSucceeded() }
    }.onError {
      Task { @MainActor in monitor.requestFailed() }
    }
  }
}
