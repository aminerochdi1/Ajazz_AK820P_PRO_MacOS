import AppKit
import ImageIO

/// Image or GIF converted to the keyboard's screen format:
/// [0] frame count, [1+i] delay ms/2, frames at offset 256 as 128x128 RGB565 little-endian,
/// padded with 0xFF to a multiple of 4096.
struct ScreenImage {
    let blob: [UInt8]
    let chunks: Int
    let frames: [NSImage]      // rendered 128x128 frames, exactly as sent (for the animated preview)
    let delaysMS: [Int]        // per-frame delay as the keyboard will play it

    var frameCount: Int { frames.count }
    var preview: NSImage? { frames.first }
    var totalDurationMS: Int { delaysMS.reduce(0, +) }

    /// Limits from the AJAZZ driver (rgb-keyboard.xml and its GIF editor).
    static let minSide = 128
    static let minDelayMS = 30
    static let maxDelayMS = 500
    static let requirements = "PNG, JPG or GIF, at least 128 x 128, up to 140 frames, 30-500 ms per frame."

    /// Load and validate a file. Files outside the keyboard's limits are rejected, not altered.
    static func load(_ url: URL) throws -> ScreenImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) as String?,
              ["com.compuserve.gif", "public.png", "public.jpeg"].contains(type) else {
            throw KeyboardError.failed("Rejected: not a PNG, JPG or GIF file.")
        }
        let count = CGImageSourceGetCount(source)
        var problems: [String] = []
        if count == 0 { problems.append("no frames") }
        if count > AK.screenMaxFrames { problems.append("\(count) frames (max \(AK.screenMaxFrames))") }

        var images: [CGImage] = []
        var delays: [Int] = []
        var badDelays = 0
        var smallest = Int.max
        for i in 0..<min(count, AK.screenMaxFrames) {
            guard let image = CGImageSourceCreateImageAtIndex(source, i, nil) else {
                problems.append("frame \(i + 1) cannot be decoded")
                break
            }
            smallest = min(smallest, image.width, image.height)
            images.append(image)
            if count > 1 {
                let d = rawDelayMS(source, i)
                if d < minDelayMS || d > maxDelayMS { badDelays += 1 }
                delays.append(d)
            } else {
                delays.append(500)
            }
        }
        if smallest != Int.max && smallest < minSide {
            problems.append("\(smallest) px side (min \(minSide) x \(minSide))")
        }
        if badDelays > 0 {
            problems.append("\(badDelays) frame(s) with a delay outside \(minDelayMS)-\(maxDelayMS) ms")
        }
        guard problems.isEmpty else {
            throw KeyboardError.failed("Rejected: " + problems.joined(separator: ", ") + ".")
        }
        return try make(from: images, delaysMS: delays)
    }

    static func make(from images: [CGImage], delaysMS: [Int]) throws -> ScreenImage {
        guard !images.isEmpty else { throw KeyboardError.failed("No frames found in the image") }
        let side = AK.screenSide
        let frameBytes = side * side * 2
        let used = Array(images.prefix(AK.screenMaxFrames))
        var pixelFrames: [[UInt8]] = []
        var rendered: [NSImage] = []
        for image in used {
            let (pixels, cg) = render(image)
            pixelFrames.append(pixels)
            if let cg { rendered.append(NSImage(cgImage: cg, size: NSSize(width: side, height: side))) }
        }
        // Keyboard stores delay / 2 in one byte, so 2...510 ms; mirror that rounding for the preview.
        let delays = used.indices.map { i -> Int in
            let d = i < delaysMS.count ? delaysMS[i] : 100
            return max(1, min(255, d / 2)) * 2
        }

        let total = AK.screenHeader + pixelFrames.count * frameBytes
        let chunks = (total + AK.screenChunk - 1) / AK.screenChunk
        var blob = [UInt8](repeating: 0xFF, count: chunks * AK.screenChunk)
        blob[0] = UInt8(pixelFrames.count)
        for (i, d) in delays.enumerated() { blob[1 + i] = UInt8(d / 2) }
        for (i, f) in pixelFrames.enumerated() {
            let offset = AK.screenHeader + i * frameBytes
            blob.replaceSubrange(offset..<(offset + frameBytes), with: f)
        }
        return ScreenImage(blob: blob, chunks: chunks, frames: rendered, delaysMS: delays)
    }

    /// The delay stored in the file, unclamped (0 when the GIF sets none).
    private static func rawDelayMS(_ source: CGImageSource, _ index: Int) -> Int {
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let seconds = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
            ?? 0
        return Int((seconds * 1000).rounded())
    }

    /// Aspect-fill into 128x128 on black, return RGB565 LE bytes and the rendered frame.
    private static func render(_ image: CGImage) -> ([UInt8], CGImage?) {
        let side = AK.screenSide
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        var rendered: CGImage?
        rgba.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            ctx.interpolationQuality = .high
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let scale = max(CGFloat(side) / w, CGFloat(side) / h)
            let rect = CGRect(x: (CGFloat(side) - w * scale) / 2, y: (CGFloat(side) - h * scale) / 2,
                              width: w * scale, height: h * scale)
            ctx.draw(image, in: rect)
            rendered = ctx.makeImage()
        }
        var out = [UInt8](repeating: 0, count: side * side * 2)
        for i in 0..<(side * side) {
            let r = UInt16(rgba[4 * i]), g = UInt16(rgba[4 * i + 1]), b = UInt16(rgba[4 * i + 2])
            let v = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)
            out[2 * i] = UInt8(v & 0xFF)
            out[2 * i + 1] = UInt8(v >> 8)
        }
        return (out, rendered)
    }
}
