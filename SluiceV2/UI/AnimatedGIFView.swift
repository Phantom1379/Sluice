import SwiftUI
import UIKit
import ImageIO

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

        func load(_ url: URL, into imageView: UIImageView) {
            guard requestedURL != url else { return }
            requestedURL = url
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data,
                      let source = CGImageSourceCreateWithData(data as CFData, nil) else { return }
                let count = CGImageSourceGetCount(source)
                guard count > 1 else {
                    if let frame = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                        DispatchQueue.main.async { imageView.image = UIImage(cgImage: frame) }
                    }
                    return
                }

                var frames: [UIImage] = []
                var totalDuration: TimeInterval = 0
                for index in 0..<count {
                    guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
                    let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                    let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                    let unclamped = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber
                    let clamped = gif?[kCGImagePropertyGIFDelayTime] as? NSNumber
                    let delay = max(0.035, unclamped?.doubleValue ?? clamped?.doubleValue ?? 0.1)
                    totalDuration += delay
                    frames.append(UIImage(cgImage: cgImage))
                }
                guard !frames.isEmpty else { return }
                DispatchQueue.main.async {
                    imageView.animationImages = frames
                    imageView.animationDuration = totalDuration
                    imageView.animationRepeatCount = 0
                    imageView.startAnimating()
                }
            }.resume()
        }
    }
}
