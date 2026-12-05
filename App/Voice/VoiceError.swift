import Foundation

enum VoiceError: LocalizedError, Equatable {
    case speechDenied, speechRestricted, microphoneDenied, recognizerUnavailable, inputUnavailable

    var errorDescription: String? {
        switch self {
        case .speechDenied: "O reconhecimento de voz está desativado. Ativa-o em Definições > Privacidade."
        case .speechRestricted: "O reconhecimento de voz não é permitido neste dispositivo."
        case .microphoneDenied: "O acesso ao microfone está desativado. Ativa-o em Definições > Privacidade."
        case .recognizerUnavailable: "O reconhecimento de voz não está disponível de momento para este idioma."
        case .inputUnavailable: "Não foi possível aceder à entrada de áudio do microfone."
        }
    }
}
