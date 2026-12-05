/// End index of the first complete sentence in `text`, nil while it is still incomplete. Used to start
/// speaking while the answer is still streaming.
///
/// A sentence ends at a newline (so a short name line is spoken first), or at . ! ? … followed by whitespace,
/// optionally after a closing quote or bracket. Punctuation before `minLength` characters does not cut, so
/// abbreviations ("Sr. Silva", "1. Garrafa") do not become one-word requests; "3.5" never cuts (no space).
public func sentenceBreak(in text: String, minLength: Int = 12) -> String.Index? {
    var i = text.startIndex
    var count = 0
    while i < text.endIndex {
        var next = text.index(after: i)
        let c = text[i]
        count += 1
        if c == "\n" { return next }
        if ".!?…".contains(c), count >= minLength {
            while next < text.endIndex, "\"'»”)]".contains(text[next]) { next = text.index(after: next) }
            if next < text.endIndex, text[next].isWhitespace { return next }
        }
        i = next
    }
    return nil
}
