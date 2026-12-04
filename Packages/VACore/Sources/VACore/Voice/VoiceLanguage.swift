import NaturalLanguage

/// Voice/recognition language for `text`: "en-US" when English wins, otherwise "pt-PT".
/// Fallback is "pt-PT" for empty, undetermined or unsupported-language text (the user is Portuguese).
public func voiceLanguage(for text: String) -> String {
    let r = NLLanguageRecognizer()
    r.languageConstraints = [.portuguese, .english]
    r.processString(text)
    return r.dominantLanguage == .english ? "en-US" : "pt-PT"
}
