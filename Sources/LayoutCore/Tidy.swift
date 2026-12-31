import Foundation

/// Whether a tidied dictation only took words out. A language model does the tidying and could answer, reword or
/// invent, so anything that adds or moves a word, drops a "not", or loses most of the text is turned away.
public func onlyRemovesWords(from original: String, to tidied: String) -> Bool {
    let before = plainWords(original), after = plainWords(tidied)
    guard !after.isEmpty, after.count * 2 >= before.count else { return false }
    var rest = before[...]
    for word in after {
        guard let found = rest.firstIndex(of: word) else { return false }
        rest = rest[(found + 1)...]
    }
    func negatives(_ words: [String]) -> Set<String> {
        Set(words.filter { ["not", "never", "cannot", "without"].contains($0) || $0.hasSuffix("nt") })
    }
    return negatives(before) == negatives(after)
}

/// Lowercase words without punctuation, so "Don’t," and "dont" are the same.
private func plainWords(_ text: String) -> [String] {
    text.lowercased().filter { $0 != "'" && $0 != "’" }
        .split { !$0.isLetter && !$0.isNumber }.map(String.init)
}

/// TinyASR ends with "..." when it thinks the speaker wasn't done, but letting go of the key says they were. It also
/// often ends Tamil with a stray quote mark.
public func cleanEnding(_ text: String) -> String {
    let text = text.hasSuffix(".'") ? String(text.dropLast()) : text
    guard text.hasSuffix("...") || text.hasSuffix("…") else { return text }
    return String(text.reversed().drop { $0 == "." || $0 == "…" }.reversed())
}

/// Splits text into pieces that fit in one key event, without cutting a character such as an emoji in two.
public func typingPieces(_ text: String, size: Int = 20) -> [String] {
    var pieces: [String] = [], piece = ""
    for character in text {
        if !piece.isEmpty, piece.utf16.count + character.utf16.count > size {
            pieces.append(piece)
            piece = ""
        }
        piece.append(character)
    }
    return piece.isEmpty ? pieces : pieces + [piece]
}
