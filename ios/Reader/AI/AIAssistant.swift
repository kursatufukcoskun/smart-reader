import Foundation
import SwiftUI

struct AIRequest {
    var title: String
    var system: String
    var user: String
    var config: LLMConfig
    var maxTokens: Int = 2048
    var cacheKey: String?
    var vocab: VocabDraft?
    var imageBase64: String?
    var imageMime: String = "image/png"
}

struct AIFollowUp: Identifiable {
    let id = UUID()
    let isUser: Bool
    var text: String
}

/// Okuyucunun altından açılan yanıt panelini ve takip sohbetini yönetir (streaming).
@MainActor
final class AIAssistant: ObservableObject {
    @Published var isPresented = false {
        didSet { if !isPresented { cancel() } }
    }
    @Published var title = ""
    @Published var text = ""
    @Published var followUps: [AIFollowUp] = []
    @Published var isStreaming = false
    @Published var error: String?
    /// Son isteğin kelime defteri bilgisi (yalnızca kısa seçimlerde dolu)
    @Published var vocabDraft: VocabDraft?

    private var task: Task<Void, Never>?
    private var lastRequest: AIRequest?

    var canFollowUp: Bool { lastRequest != nil && !text.isEmpty && error == nil }

    func start(_ req: AIRequest) {
        task?.cancel()
        lastRequest = req
        vocabDraft = req.vocab
        title = req.title
        text = ""
        followUps = []
        error = nil
        isPresented = true

        if let key = req.cacheKey, let cached = ResponseCache.shared.get(key) {
            text = cached
            isStreaming = false
            return
        }

        isStreaming = true
        task = Task { [weak self] in
            var acc = ""
            do {
                for try await chunk in LLMClient.stream(req.config, system: req.system, user: req.user, maxTokens: req.maxTokens, imageBase64: req.imageBase64, imageMime: req.imageMime) {
                    acc += chunk
                    self?.text = acc
                }
                if let key = req.cacheKey, !acc.isEmpty { ResponseCache.shared.set(key, acc) }
            } catch {
                if !Task.isCancelled { self?.error = error.localizedDescription }
            }
            if !Task.isCancelled { self?.isStreaming = false }
        }
    }

    /// Mevcut açıklama/izleme bağlamında takip sorusu sorar (çok turlu sohbet).
    func askFollowUp(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isStreaming, let req = lastRequest, !text.isEmpty else { return }

        error = nil
        followUps.append(AIFollowUp(isUser: true, text: trimmed))
        var turns: [ChatTurn] = [
            ChatTurn(role: .user, text: req.user),
            ChatTurn(role: .assistant, text: text),
        ]
        for m in followUps where !m.text.isEmpty {
            turns.append(ChatTurn(role: m.isUser ? .user : .assistant, text: m.text))
        }
        followUps.append(AIFollowUp(isUser: false, text: ""))
        let replyIdx = followUps.count - 1

        isStreaming = true
        task = Task { [weak self] in
            var acc = ""
            do {
                for try await chunk in LLMClient.streamChat(req.config, system: Prompts.technicalSystem, context: "", turns: turns, maxTokens: req.maxTokens) {
                    acc += chunk
                    if let self, replyIdx < self.followUps.count {
                        self.followUps[replyIdx].text = acc
                    }
                }
            } catch {
                if !Task.isCancelled {
                    self?.error = error.localizedDescription
                    if let self, replyIdx < self.followUps.count, self.followUps[replyIdx].text.isEmpty {
                        self.followUps.remove(at: replyIdx)
                    }
                }
            }
            if !Task.isCancelled { self?.isStreaming = false }
        }
    }

    /// İstek göndermeden paneli bir hata mesajıyla açar.
    func fail(title: String, message: String) {
        cancel()
        lastRequest = nil
        vocabDraft = nil
        self.title = title
        text = ""
        followUps = []
        error = message
        isPresented = true
    }

    func retry() {
        if let r = lastRequest { start(r) }
    }

    func cancel() {
        task?.cancel()
        task = nil
        isStreaming = false
    }
}
