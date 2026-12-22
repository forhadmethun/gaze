import Foundation

/// Decides when to fetch quotes and what to keep. The network call is passed in; breaks only read `quotes`.
@MainActor public final class QuoteFetcher {
    private let store: OnlineQuotesStore
    private let now: () -> Date
    private let onError: (String) -> Void
    private let load: @Sendable () async throws -> Data
    private var saved: OnlineQuotes
    /// Goes up when the user switches off, so an answer that arrives later is recognised as unwanted.
    private var generation = 0
    private(set) var task: Task<Void, Never>?
    /// So switching off deletes once, even a file that could not be read, and not every second.
    private var forgotten = false

    public init(store: OnlineQuotesStore, now: @escaping () -> Date = Date.init, onError: @escaping (String) -> Void = { _ in },
                load: @escaping @Sendable () async throws -> Data) {
        self.store = store; self.now = now; self.onError = onError; self.load = load
        saved = store.load()
    }

    public var quotes: [Encouragement] { saved.quotes }

    /// Called every second: does nothing unless a fetch is due or the user just switched off.
    /// Hiding the line only stops fetching; the saved quotes go when online quotes are switched off.
    public func tick(_ content: ContentSettings) {
        guard content.fetchQuotesOnline else { return forget() }
        forgotten = false
        guard content.wantsOnlineQuotes else { return cancel() }
        guard task == nil, saved.isDue(now: now()) else { return }
        let started = generation
        task = Task { [load] in
            let answer: Result<Data, Error>
            do { answer = .success(try await load()) } catch { answer = .failure(error) }
            guard started == generation else { return }
            task = nil
            finish(answer)
        }
    }

    private func finish(_ answer: Result<Data, Error>) {
        switch answer {
        case .success(let data):
            if let new = OnlineQuotes.parse(data) { saved.add(new, now: now()) } else {
                saved.failed(now: now()); onError("the answer held no usable quotes")
            }
        case .failure(let error):
            saved.failed(now: now()); onError(error.localizedDescription)
        }
        do { try store.save(saved) } catch { onError("save failed: \(error.localizedDescription)") }
    }

    private func cancel() {
        guard task != nil else { return }
        generation += 1
        task?.cancel(); task = nil
    }

    private func forget() {
        guard !forgotten else { return }
        forgotten = true
        cancel()
        saved = OnlineQuotes()
        do { try store.delete() } catch { onError("delete failed: \(error.localizedDescription)") }
    }
}
