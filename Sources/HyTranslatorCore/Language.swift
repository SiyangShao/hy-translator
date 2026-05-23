import Foundation

public enum LanguageMapper {
    private static let aliases: [String: String] = [
        "ar": "Arabic",
        "arabic": "Arabic",
        "zh": "Chinese",
        "zh-cn": "Chinese",
        "zh-hans": "Chinese",
        "chinese": "Chinese",
        "cn": "Chinese",
        "中文": "Chinese",
        "en": "English",
        "english": "English",
        "eng": "English",
        "fr": "French",
        "french": "French",
        "de": "German",
        "german": "German",
        "ja": "Japanese",
        "jp": "Japanese",
        "japanese": "Japanese",
        "ko": "Korean",
        "kr": "Korean",
        "korean": "Korean",
        "es": "Spanish",
        "spanish": "Spanish",
        "ru": "Russian",
        "russian": "Russian",
        "pt": "Portuguese",
        "portuguese": "Portuguese",
        "it": "Italian",
        "italian": "Italian",
        "vi": "Vietnamese",
        "vietnamese": "Vietnamese",
        "th": "Thai",
        "thai": "Thai",
        "id": "Indonesian",
        "indonesian": "Indonesian",
        "ms": "Malay",
        "malay": "Malay",
        "tr": "Turkish",
        "turkish": "Turkish",
        "hi": "Hindi",
        "hindi": "Hindi",
    ]

    public static func normalize(_ input: String?) -> String? {
        guard let input else { return nil }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let key = trimmed.lowercased()
        if let mapped = aliases[key] {
            return mapped
        }

        if trimmed.allSatisfy({ $0.isLetter || $0 == " " || $0 == "-" }) {
            return trimmed
                .split(separator: " ")
                .map { word in word.prefix(1).uppercased() + word.dropFirst().lowercased() }
                .joined(separator: " ")
        }

        return trimmed
    }
}
