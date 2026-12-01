import Foundation
import Testing
@testable import Mousecape

/// Waiting and asking again when opendesktop.org is busy (HTTP 429), without the network:
/// the requests are made up.
struct DownloaderTests {
    private func response(_ status: Int, retryAfter: String? = nil) -> URLResponse {
        HTTPURLResponse(url: URL(string: "https://example.com")!, statusCode: status, httpVersion: nil,
                        headerFields: retryAfter.map { ["Retry-After": $0] })!
    }

    @Test func asksAgainWhileBusy() async throws {
        var answers = [429, 503, 200]
        var discarded = 0
        let (value, answer) = try await Downloader.retryingWhenBusy(delays: [.zero, .zero, .zero], {
            (answers.count, response(answers.removeFirst()))
        }, discard: { _ in discarded += 1 })
        #expect((answer as? HTTPURLResponse)?.statusCode == 200)
        #expect(value == 1)
        #expect(discarded == 2)             // the two busy answers' leftovers
    }

    @Test func givesUpAfterTheLastTry() async throws {
        var requests = 0
        let (_, answer) = try await Downloader.retryingWhenBusy(delays: [.zero, .zero], {
            requests += 1
            return ((), response(429, retryAfter: "0"))
        })
        #expect(requests == 3)
        #expect((answer as? HTTPURLResponse)?.statusCode == 429)
    }

    @Test func otherErrorsAreNotRepeated() async throws {
        var requests = 0
        _ = try await Downloader.retryingWhenBusy(delays: [.zero, .zero], { requests += 1; return ((), response(404)) })
        #expect(requests == 1)
    }

    @Test func readsRetryAfter() {
        let now = Date(timeIntervalSince1970: 1_000_000_000)          // Sun, 09 Sep 2001 01:46:40 GMT
        #expect(Downloader.retryAfter("7") == .seconds(7))
        #expect(Downloader.retryAfter("Sun, 09 Sep 2001 01:46:50 GMT", now: now) == .seconds(10))
        #expect(Downloader.retryAfter("Sun, 09 Sep 2001 01:46:30 GMT", now: now) == .zero)   // already past
        #expect(Downloader.retryAfter("soon") == nil)
        #expect(Downloader.retryAfter(nil) == nil)
    }
}
