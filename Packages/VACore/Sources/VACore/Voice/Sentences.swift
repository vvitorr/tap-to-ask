/// End index of the first complete sentence in `text`, nil while it is still incomplete.
/// A sentence ends at a newline, or at . ! ? … followed by whitespace (so "3.5" and a trailing "." that may
/// continue are not cut). Used to start speaking while the answer is still streaming.
public func sentenceBreak(in text: String) -> String.Index? {
    var i = text.startIndex
    while i < text.endIndex {
        let next = text.index(after: i)
        let c = text[i]
        if c == "\n" { return next }
        if ".!?…".contains(c), next < text.endIndex, text[next].isWhitespace { return next }
        i = next
    }
    return nil
}
