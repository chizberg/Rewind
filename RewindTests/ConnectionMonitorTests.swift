//
//  ConnectionMonitorTests.swift
//  RewindTests
//

import Foundation
@testable import Rewind
import Testing
import VGSL

@MainActor
struct ConnectionMonitorTests {
  @Test(arguments: [
    ProbeCase(
      apple: .noResponse,
      cloudflare: .noResponse,
      image: .ok,
      api: .ok,
      expected: nil,
    ),
    ProbeCase(
      apple: .noResponse,
      cloudflare: .noResponse,
      image: .noResponse,
      api: .noResponse,
      expected: .noInternet,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .ok,
      image: .ok,
      api: .noResponse,
      expected: .pastvuDown,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .ok,
      image: .ok,
      api: .serverError,
      expected: .pastvuDown,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .ok,
      image: .serverError,
      api: .ok,
      expected: .pastvuDown,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .noResponse,
      image: .noResponse,
      api: .serverError,
      expected: .pastvuDown,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .ok,
      image: .noResponse,
      api: .ok,
      expected: .pastvuBlocked,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .noResponse,
      image: .noResponse,
      api: .ok,
      expected: .pastvuBlocked,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .noResponse,
      image: .noResponse,
      api: .noResponse,
      expected: .pastvuBlocked,
    ),
    ProbeCase(
      apple: .ok,
      cloudflare: .ok,
      image: .noResponse,
      api: .noResponse,
      expected: .pastvuDown,
    ),
  ])
  func classifiesProbes(_ probeCase: ProbeCase) {
    let problem = ConnectionProblem.classify(
      apple: probeCase.apple,
      cloudflare: probeCase.cloudflare,
      image: probeCase.image,
      api: probeCase.api,
    )
    #expect(problem == probeCase.expected)
  }

  @Test func burstOfFailuresRunsOneCheck() async {
    let checks = Checks()
    let problem = Property<ConnectionProblem?>(initialValue: nil)
    let monitor = ConnectionMonitor(check: checks.run, problem: problem)

    for _ in 0..<5 {
      monitor.requestFailed()
    }
    #expect(await eventually { checks.pending.count == 1 })
    checks.finish(at: 0, with: .pastvuDown)
    #expect(await eventually { problem.value == .pastvuDown })

    monitor.requestFailed()
    #expect(await eventually { checks.started == 2 })
  }

  @Test func successRechecksOnlyWhileBroken() async {
    let checks = Checks()
    let problem = Property<ConnectionProblem?>(initialValue: nil)
    let monitor = ConnectionMonitor(check: checks.run, problem: problem)

    monitor.requestSucceeded()
    await sleep(.milliseconds(50))
    #expect(checks.started == 0)

    problem.value = .pastvuBlocked
    monitor.requestSucceeded()
    #expect(await eventually { checks.started == 1 })
    #expect(problem.value == .pastvuBlocked)
    checks.finish(at: 0, with: .pastvuBlocked)
    await sleep(.milliseconds(50))
    #expect(problem.value == .pastvuBlocked)
  }

  @Test func networkChangeReplacesRunningCheck() async {
    let checks = Checks()
    let problem = Property<ConnectionProblem?>(initialValue: nil)
    let monitor = ConnectionMonitor(check: checks.run, problem: problem)

    monitor.requestFailed()
    #expect(await eventually { checks.started == 1 })
    monitor.networkChanged()
    #expect(await eventually { checks.started == 2 })

    checks.finish(at: 0, with: .noInternet)
    await sleep(.milliseconds(50))
    #expect(problem.value == nil)

    checks.finish(at: 1, with: .pastvuDown)
    #expect(await eventually { problem.value == .pastvuDown })
  }
}

@MainActor
private final class Checks {
  var started = 0
  var pending: [CheckedContinuation<ConnectionProblem?, Never>?] = []

  func run() async -> ConnectionProblem? {
    started += 1
    return await withCheckedContinuation { pending.append($0) }
  }

  func finish(at index: Int, with problem: ConnectionProblem?) {
    pending[index]?.resume(returning: problem)
    pending[index] = nil
  }
}

struct ProbeCase: Sendable {
  var apple: ProbeOutcome
  var cloudflare: ProbeOutcome
  var image: ProbeOutcome
  var api: ProbeOutcome
  var expected: ConnectionProblem?
}
