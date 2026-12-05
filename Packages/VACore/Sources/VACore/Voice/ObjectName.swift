import Foundation

/// A tap asks the model for the object's name on the first line and a description after it.
/// Returns that name (nil until the first line is complete, or when line 1 is clearly not a name) and the
/// rest of the answer as the body.
public func splitObjectName(_ answer: String) -> (name: String?, body: String) {
    let s = answer.drop { $0.isWhitespace } // the model sometimes starts with a blank line
    guard let nl = s.firstIndex(of: "\n") else { return (nil, "") }
    let name = s[..<nl].trimmingCharacters(in: CharacterSet(charactersIn: "*#_`.:").union(.whitespaces))
    let body = s[s.index(after: nl)...].trimmingCharacters(in: .whitespacesAndNewlines)
    // A whole sentence on line 1 means the model ignored the format: no name, it is not a label.
    guard !name.isEmpty, name.count <= 40, name.split(separator: " ").count <= 5 else { return (nil, body) }
    return (name, body)
}
