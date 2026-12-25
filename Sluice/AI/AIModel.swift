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
            id: "hermes7-unc",
            name: "hermes 2 uncensored 7b",
            detail: "best quality · uncensored · ~5gb ram",
            fileName: "hermes2-uncensored-7b-Q4_K_M.gguf",
            url: URL(string: "https://huggingface.co/TheBloke/Nous-Hermes-2-Mistral-7B-DPO-GGUF/resolve/main/nous-hermes-2-mistral-7b-dpo.Q4_K_M.gguf")!,
            bytes: 4_370_000_000
        ),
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
        )
    ]
}
