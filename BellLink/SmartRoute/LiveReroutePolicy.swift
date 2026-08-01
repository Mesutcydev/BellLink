import Foundation

enum LiveReroutePolicy {
    /// Only errors that occur before a usable answer should trigger Live Reroute.
    static func shouldReroute(error: Error) -> Bool {
        if error is CancellationError { return false }
        if error is TTFTTimeoutError { return true }
        if let llm = error as? LLMError {
            switch llm {
            case .noKey:
                return false
            case .http(let code, _):
                return code == 408 || code == 429 || (500...599).contains(code)
            case .decoding:
                return true
            }
        }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            let codes: Set<Int> = [
                NSURLErrorTimedOut,
                NSURLErrorCannotConnectToHost,
                NSURLErrorNetworkConnectionLost,
                NSURLErrorNotConnectedToInternet
            ]
            return codes.contains(ns.code)
        }
        return false
    }
}
