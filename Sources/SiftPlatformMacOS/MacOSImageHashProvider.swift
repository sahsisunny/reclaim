import CoreGraphics
import Darwin
import Foundation
import ImageIO
import PlatformAbstraction

/// Perceptual 64-bit difference hash (dHash) provider backed by `ImageIO` and `CoreGraphics`.
public struct MacOSImageHashProvider: PerceptualImageHashProvider, Sendable {
    public init() {}

    public func computeDHash64(at path: String) -> UInt64? {
        let normalized = (path as NSString).standardizingPath

        // Never open dataless iCloud placeholders, which would trigger an unintended download.
        var st = stat()
        guard lstat(normalized, &st) == 0,
              (st.st_mode & S_IFMT) == S_IFREG,
              (st.st_flags & UInt32(SF_DATALESS)) == 0
        else {
            return nil
        }

        let url = URL(fileURLWithPath: normalized) as CFURL
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithURL(url, sourceOptions) else {
            return nil
        }

        // Decode a small thumbnail when possible to avoid loading full multi-megapixel images.
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 64,
            kCGImageSourceShouldCacheImmediately: false
        ]
        let cgImage = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, thumbOptions as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(imageSource, 0, nil)

        guard let cgImage else {
            return nil
        }

        let width = 9
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)

        let colorSpace = CGColorSpaceCreateDeviceGray()
        let bitmapInfo = CGImageAlphaInfo.none.rawValue

        let drew = pixels.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  )
            else {
                return false
            }

            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard drew else {
            return nil
        }

        var hash: UInt64 = 0
        for row in 0..<height {
            let rowOffset = row * width
            for col in 0..<8 {
                if pixels[rowOffset + col] > pixels[rowOffset + col + 1] {
                    hash |= (UInt64(1) << (row * 8 + col))
                }
            }
        }

        return hash
    }
}
