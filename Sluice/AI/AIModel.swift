import Foundation

struct AIModel: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let fileName: String
    let url: URL
    let bytes: Int64

    var sizeLabel: String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static let catalog: [AIModel] = [
        AIModel(
            id: "qwen05-abl",
            name: "qwen 0.5b abliterated",
            detail: "fast · low ram · recommended",
            fileName: "qwen05-abl-v3-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/mradermacher/Qwen2.5-0.5B-Instruct-abliterated-v3-GGUF/resolve/main/Qwen2.5-0.5B-Instruct-abliterated-v3.Q4_K_M.gguf")!,
            bytes: 500_000_000
        ),
        AIModel(
            id: "qwen15-abl",
            name: "qwen 1.5b abliterated",
            detail: "better labels · ~2gb ram",
            fileName: "qwen15-abl-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/mradermacher/Qwen2.5-1.5B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-1.5B-Instruct-abliterated.Q4_K_M.gguf")!,
            bytes: 1_100_000_000
        ),
        AIModel(
            id: "qwen7-abl",
            name: "qwen 7b abliterated",
            detail: "best quality · uncensored · ~5gb ram",
            fileName: "qwen7b-abl-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/mradermacher/Qwen2.5-7B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-7B-Instruct-abliterated.Q4_K_M.gguf")!,
            bytes: 4_683_074_560
        )
    ]
}
