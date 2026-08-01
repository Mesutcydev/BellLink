import SwiftUI

struct LegalDocumentSheet: View {
    let document: LegalDocument
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LegalDocumentReader(document: document)
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(document.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

struct LegalDocumentReader: View {
    let document: LegalDocument
    var didReachEnd: () -> Void = {}
    @State private var viewportHeight: CGFloat = 0
    @State private var reportedEnd = false

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                LegalMarkdownContent(markdown: document.body)
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.md)
                    .frame(maxWidth: .infinity)

                Color.clear
                    .frame(height: 1)
                    .background {
                        GeometryReader { marker in
                            Color.clear.preference(
                                key: LegalEndPositionKey.self,
                                value: marker.frame(in: .named("legalReader")).minY
                            )
                        }
                    }
            }
            .coordinateSpace(name: "legalReader")
            .onAppear { viewportHeight = viewport.size.height }
            .onChange(of: viewport.size.height) { _, height in viewportHeight = height }
            .onPreferenceChange(LegalEndPositionKey.self) { endY in
                guard !reportedEnd, endY > 0, endY <= viewportHeight + Theme.Spacing.md else { return }
                reportedEnd = true
                didReachEnd()
            }
        }
        .scrollIndicators(.visible)
    }
}

private struct LegalEndPositionKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

private struct LegalMarkdownContent: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            ForEach(stableDisplayValues(blocks)) { item in
                switch item.value {
                case .heading(let level, let text):
                    Text(inlineMarkdown(text))
                        .font(headingFont(level))
                        .padding(.top, level == 1 ? Theme.Spacing.xs : Theme.Spacing.sm)
                case .paragraph(let text):
                    Text(inlineMarkdown(text))
                        .font(.body)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                        Text("•").foregroundStyle(.secondary)
                        Text(inlineMarkdown(text)).font(.body)
                    }
                    .padding(.leading, Theme.Spacing.xs)
                case .code(let text):
                    Text(text)
                        .font(.system(.callout, design: .monospaced))
                        .padding(Theme.Spacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.secondaryCanvas, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                }
            }
        }
        .foregroundStyle(.primary)
        .textSelection(.enabled)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title2.weight(.bold)
        case 2: .title3.weight(.semibold)
        default: .headline
        }
    }

    private func inlineMarkdown(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }

    private enum Block: Hashable {
        case heading(Int, String)
        case paragraph(String)
        case bullet(String)
        case code(String)
    }

    private var blocks: [Block] {
        var output: [Block] = []
        var paragraph: [String] = []
        var code: [String] = []
        var isCode = false

        func flushParagraph() {
            let text = paragraph.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { output.append(.paragraph(text)) }
            paragraph.removeAll()
        }

        for line in markdown.components(separatedBy: .newlines) {
            if line.hasPrefix("```") {
                if isCode {
                    output.append(.code(code.joined(separator: "\n")))
                    code.removeAll()
                } else {
                    flushParagraph()
                }
                isCode.toggle()
            } else if isCode {
                code.append(line)
            } else if line.hasPrefix("#") {
                flushParagraph()
                let level = min(line.prefix(while: { $0 == "#" }).count, 3)
                output.append(.heading(level, line.dropFirst(level).trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flushParagraph()
                output.append(.bullet(String(line.dropFirst(2))))
            } else if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                flushParagraph()
            } else if line.hasPrefix("|") {
                // Legal tables remain readable without exposing Markdown delimiters.
                let cells = line.split(separator: "|").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                if !cells.allSatisfy({ $0.allSatisfy { $0 == "-" || $0 == ":" } }) {
                    flushParagraph()
                    output.append(.paragraph(cells.joined(separator: " — ")))
                }
            } else {
                paragraph.append(line)
            }
        }
        if !code.isEmpty { output.append(.code(code.joined(separator: "\n"))) }
        flushParagraph()
        return output
    }
}

#Preview("Legal · Dark") {
    LegalDocumentSheet(document: .privacy)
        .preferredColorScheme(.dark)
}
