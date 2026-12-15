import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import WidgetKit

/// Creates a frosted backdrop for the widgets from the current desktop picture.
///
/// In the Default widget style macOS draws an opaque plate behind every widget, so a
/// widget can't show the real desktop through itself. Pulse imitates glass instead: it
/// blurs the area of the wallpaper where desktop widgets normally sit (the left side) and
/// saves a small image the widget draws as its background. The file stays on this Mac.
enum WallpaperBackdrop {
    private static var lastSignature: String?

    /// Regenerates the backdrop if the wallpaper changed. Returns true if a new image was written.
    @discardableResult
    static func refreshIfNeeded() -> Bool {
        guard let screen = NSScreen.main,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return false }
        let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
            .timeIntervalSince1970 ?? 0
        let signature = "\(url.path)|\(mtime)|\(screen.frame.size)"
        if signature == lastSignature, FileManager.default.fileExists(atPath: SharedStore.backdropURL.path) {
            return false
        }
        lastSignature = signature

        guard let cg = loadCGImage(url) else {
            // Video or unsupported wallpaper: fall back to the plain tinted background.
            try? FileManager.default.removeItem(at: SharedStore.backdropURL)
            WidgetCenter.shared.reloadAllTimelines()
            return false
        }
        guard let blurred = frostedImage(from: cg), write(blurred, to: SharedStore.backdropURL) else { return false }
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    private static func loadCGImage(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 1200,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// Left 45% × top 80% of the wallpaper, downscaled and heavily blurred.
    private static func frostedImage(from cg: CGImage) -> CGImage? {
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        // CGImage cropping uses a top-left origin.
        guard let cropped = cg.cropping(to: CGRect(x: 0, y: 0, width: w * 0.45, height: h * 0.80).integral) else { return nil }
        var img = CIImage(cgImage: cropped)
        let targetWidth: CGFloat = 360
        let scale = targetWidth / img.extent.width
        img = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let extent = img.extent
        let blurred = img.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 22])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35])
            .cropped(to: extent)
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(blurred, from: extent)
    }

    private static func write(_ image: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}
