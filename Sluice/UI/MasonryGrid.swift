import SwiftUI

struct MasonryGrid<Content: View>: View {
    let items: [GifItem]
    let columns: Int
    let gutter: CGFloat
    @ViewBuilder let content: (GifItem) -> Content

    private var buckets: [[GifItem]] {
        var result = Array(repeating: [GifItem](), count: max(1, columns))
        var heights = Array(repeating: 0.0, count: result.count)
        for item in items {
            let target = heights.enumerated().min { $0.element < $1.element }?.offset ?? 0
            result[target].append(item)
            heights[target] += 1.0 / max(item.aspect, 0.3)
        }
        return result
    }

    var body: some View {
        HStack(alignment: .top, spacing: gutter) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { _, column in
                LazyVStack(spacing: gutter) {
                    ForEach(column) { item in content(item) }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
