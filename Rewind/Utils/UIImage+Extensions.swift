//
//  UIImage+Extensions.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 1. 1. 2027.
//

import UIKit

extension UIImage {
  func downscaled(maxPixelArea: CGFloat) -> UIImage {
    let area = size.width * size.height * scale * scale
    let factor = min(1, (maxPixelArea / area).squareRoot())
    let target = CGSize(
      width: (size.width * factor).rounded(.down),
      height: (size.height * factor).rounded(.down),
    )
    return preparingThumbnail(of: target) ?? self
  }
}
