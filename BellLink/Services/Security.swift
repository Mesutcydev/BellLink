import Foundation

/// Redact secret-shaped substrings before persisting chats or copying to pasteboard.
enum SecretRedactor {
    private static let patterns: [(NSRegularExpression, String)] = {
        let raw: [(String, String)] = [
            (#"(?i)\b(ghp_|github_pat_|gho_|ghu_|ghs_|ghr_)[A-Za-z0-9_]{20,}"#, "[redacted-github-token]"),
            (#"(?i)\bsk-[A-Za-z0-9_-]{20,}"#, "[redacted-api-key]"),
            (#"(?i)\bxox[baprs]-[A-Za-z0-9-]{10,}"#, "[redacted-slack-token]"),
            (#"(?i)\bAKIA[0-9A-Z]{16}\b"#, "[redacted-aws-key]"),
            (#"(?i)-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----"#, "[redacted-private-key]"),
            (#"(?i)https?://[^\s]*hooks\.(slack|discord)\.com/[^\s]+"#, "[redacted-webhook]"),
            (#"(?i)(api[_-]?key|token|secret|password|authorization)\s*[:=]\s*['\"]?[^\s'\"\\]{8,}"#, "$1=[redacted]"),
            (#"(?i)\bAIza[0-9A-Za-z_-]{20,}"#, "[redacted-google-key]"),
            (#"(?i)\bxai-[A-Za-z0-9_-]{20,}"#, "[redacted-xai-key]"),
        ]
        return raw.compactMap { pattern, replacement in
            guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
            return (re, replacement)
        }
    }()

    static func redact(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = text
        for (re, replacement) in patterns {
            let range = NSRange(result.startIndex..., in: result)
            result = re.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: replacement)
        }
        return result
    }

    static func looksLikeSecret(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if redact(trimmed) != trimmed { return true }
        let lower = trimmed.lowercased()
        let needles = ["sk-", "ghp_", "github_pat_", "xoxb-", "akia", "bearer ", "-----begin", "aiza", "xai-"]
        if needles.contains(where: { lower.contains($0) }) { return true }
        if trimmed.count >= 32, !trimmed.contains(where: { $0.isWhitespace }) {
            if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") || trimmed.hasPrefix("www.") {
                return false
            }
            if trimmed.contains("/") { return false }
            let alnum = trimmed.unicodeScalars.allSatisfy {
                CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" || $0 == "." || $0 == "+" || $0 == "="
            }
            return alnum
        }
        return false
    }
}

enum AttachmentSecurity {
    static let maxBytes = 12 * 1024 * 1024
    static let maxCount = 8
    static let maxTotalBytes = 32 * 1024 * 1024

    static func isAllowedMIME(_ mime: String, filename: String) -> Bool {
        let lower = mime.lowercased()
        let ext = (filename as NSString).pathExtension.lowercased()
        let blockedExt: Set<String> = [
            "exe", "dll", "bat", "cmd", "sh", "ps1", "jar", "apk", "dmg", "pkg",
            "zip", "rar", "7z", "tar", "gz", "bz2", "xz",
            "mp4", "mov", "avi", "mkv", "webm", "mp3", "wav", "flac"
        ]
        if blockedExt.contains(ext) { return false }
        if lower.hasPrefix("image/") { return true }
        if lower.hasPrefix("text/") { return true }
        let allowed: Set<String> = [
            "application/json", "application/javascript", "application/xml",
            "application/pdf", "application/octet-stream",
            "font/woff", "font/woff2", "font/ttf", "font/otf"
        ]
        if allowed.contains(lower) { return true }
        let allowedExt: Set<String> = [
            "html", "htm", "css", "js", "mjs", "ts", "tsx", "swift", "py",
            "json", "svg", "txt", "md", "xml", "yml", "yaml", "toml",
            "png", "jpg", "jpeg", "gif", "webp", "avif", "bmp", "ico", "heic",
            "woff", "woff2", "ttf", "otf", "pdf", "csv"
        ]
        return allowedExt.contains(ext)
    }
}
