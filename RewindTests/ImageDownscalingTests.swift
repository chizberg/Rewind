//
//  ImageDownscalingTests.swift
//  RewindTests
//

@testable import Rewind
import Testing
import UIKit

struct ImageDownscalingTests {
  @Test func largeImageFitsAreaAndKeepsProportions() throws {
    let image = makeImage(width: 1039, height: 716, scale: 1)

    let downscaled = image.downscaled(maxPixelArea: 300_000)

    let cgImage = try #require(downscaled.cgImage)
    #expect(cgImage.width * cgImage.height <= 300_000)
    #expect(cgImage.width * cgImage.height > 290_000)
    #expect(abs(Double(cgImage.width) / Double(cgImage.height) - 1039.0 / 716.0) < 0.01)
  }

  @Test func imageWithinAreaKeepsItsSize() throws {
    let image = makeImage(width: 400, height: 300, scale: 1)

    let cgImage = try #require(image.downscaled(maxPixelArea: 120_000).cgImage)
    #expect(cgImage.width == 400)
    #expect(cgImage.height == 300)
  }

  @Test func zeroAreaDoesNotCrash() {
    let image = makeImage(width: 400, height: 300, scale: 1)

    _ = image.downscaled(maxPixelArea: 0)
  }

  @Test func retinaImageCountsPixels() throws {
    let image = makeImage(width: 600, height: 400, scale: 2)

    let downscaled = image.downscaled(maxPixelArea: 240_000)

    let cgImage = try #require(downscaled.cgImage)
    #expect(cgImage.width * cgImage.height <= 240_000)
    #expect(cgImage.width * cgImage.height > 230_000)
  }
}

private func makeImage(width: CGFloat, height: CGFloat, scale: CGFloat) -> UIImage {
  let format = UIGraphicsImageRendererFormat()
  format.scale = scale
  format.opaque = true
  return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image {
    UIColor.gray.setFill()
    $0.fill(CGRect(x: 0, y: 0, width: width, height: height))
  }
}
