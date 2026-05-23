import Foundation

public struct PromptBuilder: Sendable {
    public init() {}

    public func build(request: TranslationRequest) throws -> String {
        let targetLanguage = LanguageMapper.normalize(request.targetLang)
        guard let targetLanguage else {
            throw APIError.badRequest("target_lang is required")
        }

        let sourceLanguage = LanguageMapper.normalize(request.sourceLang)
        let sourceClause = sourceLanguage.map { " from \($0)" } ?? ""
        var lines = [
            "Translate the following text\(sourceClause) into \(targetLanguage).",
            "Only output the translation. Do not add explanations, notes, or alternatives.",
        ]

        if let instruction = request.instruction?.trimmingCharacters(in: .whitespacesAndNewlines),
            !instruction.isEmpty
        {
            lines.append("Additional instruction: \(instruction)")
        }

        lines.append("")
        lines.append(request.text)
        return lines.joined(separator: "\n")
    }
}
