import Foundation

actor AIEngine {
    static let shared = AIEngine()

    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var template: UnsafePointer<CChar>?
    private var loadedPath: String?

    var isReady: Bool { model != nil && context != nil }

    func load(path: String) throws {
        guard loadedPath != path else { return }
        unload()

        llama_backend_init()

        var mparams = llama_model_default_params()
        mparams.n_gpu_layers = 99
        guard let m = llama_model_load_from_file(path, mparams) else {
            throw NSError(domain: "sluice.ai", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Could not load model file."])
        }

        var cparams = llama_context_default_params()
        cparams.n_ctx = 2048
        cparams.n_batch = 512
        cparams.n_threads = Int32(max(2, ProcessInfo.processInfo.activeProcessorCount - 2))
        cparams.n_threads_batch = cparams.n_threads

        guard let c = llama_init_from_model(m, cparams) else {
            llama_model_free(m)
            throw NSError(domain: "sluice.ai", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Could not create context."])
        }

        model = m
        context = c
        template = llama_model_chat_template(m, nil)
        loadedPath = path
    }

    func unload() {
        if let c = context { llama_free(c) }
        if let m = model { llama_model_free(m) }
        context = nil
        model = nil
        template = nil
        loadedPath = nil
    }

    func generate(system: String, user: String, maxTokens: Int = 220) -> String {
        guard let model, let context else { return "" }

        let messages = [("system", system), ("user", user)]
        let prompt = applyTemplate(messages) ?? "\(system)\n\n\(user)\n\n"

        var tokens = [llama_token](repeating: 0, count: 4096)
        let count = llama_tokenize(model, prompt, Int32(prompt.utf8.count), &tokens, 4096, true, true)
        guard count > 0 else { return "" }
        tokens = Array(tokens.prefix(Int(count)))

        var batch = llama_batch_get_one(&tokens, Int32(tokens.count))
        guard llama_decode(context, batch) == 0 else { return "" }

        let sparams = llama_sampler_chain_default_params()
        guard let sampler = llama_sampler_chain_init(sparams) else { return "" }
        llama_sampler_chain_add(sampler, llama_sampler_init_greedy())
        defer { llama_sampler_free(sampler) }

        var output = ""
        var buffer = [CChar](repeating: 0, count: 256)

        for _ in 0..<maxTokens {
            let token = llama_sampler_sample(sampler, context, -1)
            if llama_vocab_is_eog(llama_model_get_vocab(model), token) { break }
            llama_sampler_accept(sampler, token)

            let written = llama_token_to_piece(model, token, &buffer, 256, 0, true)
            if written > 0 {
                output += String(cString: buffer)
            }

            var next = token
            batch = llama_batch_get_one(&next, 1)
            if llama_decode(context, batch) != 0 { break }
        }
        return output
    }

    private func applyTemplate(_ messages: [(String, String)]) -> String? {
        guard let model, let template else { return nil }

        var pointers: [UnsafeMutablePointer<CChar>] = []
        defer { pointers.forEach { free($0) } }

        var chat: [llama_chat_message] = []
        for message in messages {
            guard let role = strdup(message.0), let content = strdup(message.1) else { return nil }
            pointers.append(role)
            pointers.append(content)
            chat.append(llama_chat_message(role: role, content: content))
        }

        var size = 8192
        var buffer = [CChar](repeating: 0, count: size)
        let result = llama_chat_apply_template(template, &chat, chat.count, true, &buffer, Int32(size))
        guard result > 0 else { return nil }
        if result > size {
            size = Int(result)
            buffer = [CChar](repeating: 0, count: size)
            guard llama_chat_apply_template(template, &chat, chat.count, true, &buffer, Int32(size)) > 0
            else { return nil }
        }
        return String(cString: buffer)
    }
}
