import SwiftUI
import UIKit
import ImageIO

// ImageIO decodes supported still and animated formats (GIF, APNG and WebP
// where the OS decoder is available) without converting or recompressing files.
struct AnimatedGIFView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        context.coordinator.load(url, into: view)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        context.coordinator.load(url, into: view)
    }

    final class Coordinator {
        private var requestedURL: URL?
        private var task: URLSessionDataTask?

        func load(_ url: URL, into imageView: UIImageView) {
            guard requestedURL != url else { return }
            requestedURL = url
            task?.cancel()
            imageView.stopAnimating()
            imageView.animationImages = nil
            task = URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data,
                      let source = CGImageSourceCreateWithData(data as CFData, nil) else { return }
                let count = CGImageSourceGetCount(source)
                guard count > 0 else { return }
                if count == 1 {
                    guard let frame = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
                    DispatchQueue.main.async { imageView.image = UIImage(cgImage: frame) }
                    return
                }

                let frameLimit = min(count, 360)
                var frames: [UIImage] = []
                var totalDuration: TimeInterval = 0
                for index in 0..<frameLimit {
                    guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
                    let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                    let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                    let png = properties?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
                    let webp = properties?[kCGImagePropertyWebPDictionary] as? [CFString: Any]
                    let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
                        ?? (gif?[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue
                        ?? (png?[kCGImagePropertyAPNGUnclampedDelayTime] as? NSNumber)?.doubleValue
                        ?? (png?[kCGImagePropertyAPNGDelayTime] as? NSNumber)?.doubleValue
                        ?? (webp?[kCGImagePropertyWebPDelayTime] as? NSNumber)?.doubleValue
                        ?? 0.1
                    let frameDelay = max(0.02, min(delay, 2.0))
                    totalDuration += frameDelay
                    frames.append(UIImage(cgImage: cgImage, scale: UIScreen.main.scale, orientation: .up))
                }
                guard !frames.isEmpty else { return }
                DispatchQueue.main.async {
                    imageView.animationImages = frames
                    imageView.animationDuration = totalDuration
                    imageView.animationRepeatCount = 0
                    imageView.startAnimating()
                }
            }
            task?.resume()
        }
    }
}
