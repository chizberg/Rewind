//
//  WidgetLocationLoader.swift
//  RewindWidget
//
//  Created by Aleksei Sherstnev on 20. 9. 2026.
//

import CoreLocation
import Foundation
import WidgetKit

enum WidgetLocationError: Error {
  case notAuthorized
  case unavailable
}

enum WidgetLocationLoader {
  static func load() async throws -> Coordinate {
    let manager = CLLocationManager()
    guard manager.isAuthorizedForWidgetUpdates else {
      throw WidgetLocationError.notAuthorized
    }
    if let known = manager.location, -known.timestamp.timeIntervalSinceNow < maxLocationAge {
      return known.coordinate
    }
    let live = try await withThrowingTaskGroup(of: Coordinate?.self) { group in
      group.addTask { try await firstLiveLocation() }
      group.addTask {
        try await Task.sleep(for: .seconds(locationTimeout))
        return nil
      }
      defer { group.cancelAll() }
      return try await group.next() ?? nil
    }
    if let live { return live }
    guard let known = manager.location else { throw WidgetLocationError.unavailable }
    return known.coordinate
  }

  private static func firstLiveLocation() async throws -> Coordinate? {
    do {
      for try await update in CLLocationUpdate.liveUpdates() {
        if update.authorizationDenied || update.authorizationDeniedGlobally {
          throw WidgetLocationError.notAuthorized
        }
        if let location = update.location {
          return location.coordinate
        }
      }
    } catch let error as WidgetLocationError {
      throw error
    } catch {
      return nil
    }
    return nil
  }
}

private let locationTimeout: TimeInterval = 10
private let maxLocationAge: TimeInterval = 30 * 60
