import AppKit
import Foundation
import ImageIO

/// Loads the Blender-rendered piece sprites (Assets/Pieces/<set>/<color><kind>.png).
@MainActor
public final class PieceSprites {
    public static let shared = PieceSprites()

    public struct Meta {
        public var anchorX: CGFloat = 0.5      // base centre, fraction of width
        public var anchorY: CGFloat = 0.78     // base centre, fraction of height from top
        public var unitsPerImageHeight: CGFloat = 1.95
        public var aspect: CGFloat = 512.0 / 768.0
    }

    public private(set) var meta = Meta()
    private var images: [String: CGImage] = [:]
    private var icons: [String: NSImage] = [:]
    private let root: URL?

    private init() {
        root = PieceSprites.locateRoot()
        if let root, let data = try? Data(contentsOf: root.appendingPathComponent("manifest.json")),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let ax = json["anchorX"] as? Double { meta.anchorX = CGFloat(ax) }
            if let ay = json["anchorY"] as? Double { meta.anchorY = CGFloat(ay) }
            if let u = json["unitsPerImageHeight"] as? Double { meta.unitsPerImageHeight = CGFloat(u) }
            if let w = json["pxWidth"] as? Double, let h = json["pxHeight"] as? Double, h > 0 { meta.aspect = CGFloat(w / h) }
        }
    }

    public var isAvailable: Bool { root != nil }

    private static func locateRoot() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL { candidates.append(res.appendingPathComponent("Pieces")) }
        // Dev builds (`swift run`): walk up from the executable and from the source file to find Assets/Pieces.
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<6 {
            candidates.append(dir.appendingPathComponent("Assets/Pieces"))
            dir = dir.deletingLastPathComponent()
        }
        var src = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<5 {
            candidates.append(src.appendingPathComponent("Assets/Pieces"))
            src = src.deletingLastPathComponent()
        }
        return candidates.first { fm.fileExists(atPath: $0.appendingPathComponent("chrome/wk.png").path) }
    }

    private func key(_ piece: ChessPiece, _ set: PieceSet) -> String {
        "\(set.rawValue)/\(piece.color.rawValue)\(piece.kind.rawValue)"
    }

    public func image(for piece: ChessPiece, set: PieceSet) -> CGImage? {
        let k = key(piece, set)
        if let img = images[k] { return img }
        guard let root else { return nil }
        let url = root.appendingPathComponent("\(k).png")
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let raw = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            // Fall back to the chrome set if a set is missing.
            return set == .chrome ? nil : image(for: piece, set: .chrome)
        }
        let img = PieceSprites.featherEdges(raw) ?? raw
        images[k] = img
        return img
    }

    /// The baked shadow-catcher shadow is clipped by the render frame; fade the sprite's
    /// outer edges so no hard shadow seams show on the board.
    private static func featherEdges(_ img: CGImage) -> CGImage? {
        let w = img.width, h = img.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.draw(img, in: rect)
        guard let mask = edgeMask(width: w, height: h) else { return ctx.makeImage() }
        ctx.setBlendMode(.destinationIn)
        ctx.draw(mask, in: rect)
        return ctx.makeImage()
    }

    private static func edgeMask(width w: Int, height h: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        func smooth(_ x: Double) -> Double { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }
        for y in 0..<h {
            // Memory row 0 is the top of the image.
            let fy = Double(y) / Double(h)
            let vy = smooth(fy / 0.06) * smooth((1 - fy) / 0.10)
            for x in 0..<w {
                let fx = Double(x) / Double(w)
                let a = vy * smooth(fx / 0.16) * smooth((1 - fx) / 0.16)
                let v = UInt8(max(0, min(255, a * 255)))
                let i = (y * w + x) * 4
                ptr[i] = v; ptr[i + 1] = v; ptr[i + 2] = v; ptr[i + 3] = v
            }
        }
        return ctx.makeImage()
    }

    /// Tight-cropped icon (shadow excluded) for HUD use: captured pieces, promotion picker.
    public func icon(for piece: ChessPiece, set: PieceSet) -> NSImage? {
        let k = key(piece, set)
        if let ic = icons[k] { return ic }
        guard let img = image(for: piece, set: set), let crop = PieceSprites.opaqueBounds(img) else { return nil }
        guard let cropped = img.cropping(to: crop) else { return nil }
        let ns = NSImage(cgImage: cropped, size: NSSize(width: crop.width, height: crop.height))
        icons[k] = ns
        return ns
    }

    private static func opaqueBounds(_ img: CGImage) -> CGRect? {
        let w = img.width, h = img.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue),
              let _ = Optional(ctx) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h)
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            let row = ptr + y * w
            for x in 0..<w where row[x] > 200 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // Bitmap context rows run top-to-bottom in memory, matching CGImage cropping coordinates.
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1).insetBy(dx: -2, dy: -2)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
    }
}
