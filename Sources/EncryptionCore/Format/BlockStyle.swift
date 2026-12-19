import Foundation

/// How an encrypted text block is written down.
///
/// Every style carries the same `.pxenc` container bytes, so all are exactly as hard to break:
/// the protection is the password (and keyfile), never the style. A style only changes how the
/// block *looks*: `block` says plainly that it is encrypted, the others disguise it as ordinary
/// words, a row of emoji or Persian letters, so a message does not draw attention and survives
/// apps that mangle symbols. The constant "PXENC" magic is left out of disguised styles, so they
/// do not all start alike; it is put back, and the clear header validated, when reading.
public enum BlockStyle: String, CaseIterable, Sendable {
    case block
    case words
    case emoji
    case persian

    /// Writes `container` (a whole `.pxenc` file) in this style.
    public func encode(_ container: Data) -> String {
        switch self {
        case .block: return TextArmor.wrap(container)
        case .words: return Self.encodeWords(Self.withoutMagic(container))
        case .emoji: return Self.encodeEmoji(Self.withoutMagic(container))
        case .persian: return Self.encodePersian(Self.withoutMagic(container))
        }
    }

    /// The container in `text`, in whichever style it was written; `nil` when there is none.
    /// A disguised style must make up the whole text (surrounding spaces and line breaks
    /// aside) and decode to a valid header, so ordinary words, emoji or Persian sentences are
    /// never mistaken for a block.
    public static func container(in text: String) -> Data? {
        decoded(text)?.container
    }

    /// The style `text` is written in, if it holds a block.
    public static func style(of text: String) -> BlockStyle? {
        decoded(text)?.style
    }

    private static func decoded(_ text: String) -> (style: BlockStyle, container: Data)? {
        if TextArmor.containsBlock(text) {
            return (try? TextArmor.unwrap(text)).map { (.block, $0) }
        }
        let disguises: [(BlockStyle, (String) -> Data?)] = [(.emoji, decodeEmoji), (.persian, decodePersian), (.words, decodeWords)]
        for (style, decode) in disguises {
            if let body = decode(text), let container = withMagic(body) { return (style, container) }
        }
        return nil
    }

    // MARK: - Magic

    private static func withoutMagic(_ container: Data) -> Data {
        container.starts(with: EncryptedFileHeader.magic) ? container.dropFirst(EncryptedFileHeader.magic.count) : container
    }

    /// The smallest container: a header and one authentication tag.
    private static let minimumContainerLength = EncryptedFileHeader.serializedLength + 16

    private static func withMagic(_ body: Data) -> Data? {
        let container = EncryptedFileHeader.magic + body
        guard container.count >= minimumContainerLength,
              (try? EncryptedFileHeader(parsing: container)) != nil else { return nil }
        return container
    }

    // MARK: - Words: one byte per word, in sentences

    /// 256 short, common, distinct English words; a byte's value is its index.
    static let wordList: [String] = [
        "apple", "area", "baby", "back", "ball", "band", "bank", "base", "bath", "bear", "beat", "bell", "belt", "bird", "blue", "boat",
        "body", "bone", "book", "boot", "bowl", "bread", "brick", "bridge", "bright", "brown", "brush", "cake", "calm", "camp", "card", "care",
        "cart", "cash", "chair", "chalk", "cherry", "chest", "child", "city", "clay", "clean", "clock", "cloud", "coal", "coast", "coat", "cold",
        "cook", "cool", "copy", "corn", "crab", "crew", "crop", "crowd", "cup", "dance", "dark", "dawn", "deep", "deer", "desk", "dish",
        "door", "dove", "draw", "dream", "dress", "drum", "duck", "dust", "earth", "east", "echo", "edge", "face", "fair", "farm", "fast",
        "fern", "field", "fine", "fire", "fish", "flag", "flat", "flour", "fly", "fog", "fold", "food", "foot", "forest", "fork", "frog",
        "fruit", "full", "game", "garden", "gate", "gift", "glad", "glass", "gold", "good", "grass", "green", "grey", "ground", "hall", "hand",
        "happy", "hard", "hat", "hawk", "heart", "heavy", "hill", "home", "honey", "hope", "horse", "hot", "house", "ice", "idea", "iron",
        "island", "jam", "jar", "joy", "juice", "jump", "key", "kind", "king", "kite", "lake", "lamp", "land", "large", "leaf", "lemon",
        "light", "lime", "lion", "loud", "love", "lunch", "map", "maple", "market", "meal", "mild", "milk", "mint", "moon", "morning", "moss",
        "mouse", "music", "nest", "night", "noon", "north", "nose", "oak", "ocean", "oil", "olive", "orange", "owl", "paint", "palm", "paper",
        "park", "path", "peach", "pear", "pen", "pepper", "piano", "pink", "pipe", "plain", "plant", "plate", "poem", "pond", "pool", "quiet",
        "rabbit", "rain", "red", "rice", "ring", "river", "road", "rock", "roof", "room", "rose", "salt", "sand", "seed", "shell", "ship",
        "shoe", "silk", "silver", "sky", "slow", "small", "smile", "snow", "soft", "song", "soup", "south", "spoon", "spring", "star", "stone",
        "storm", "street", "sugar", "summer", "sun", "sweet", "table", "tea", "tent", "tiger", "toast", "town", "train", "tree", "tulip", "valley",
        "warm", "water", "wave", "west", "wheat", "white", "wild", "wind", "window", "winter", "wolf", "wood", "wool", "yard", "yellow", "zebra",
    ]

    private static let wordIndex: [String: UInt8] = Dictionary(
        uniqueKeysWithValues: wordList.enumerated().map { ($0.element, UInt8($0.offset)) }
    )

    /// Sentences of 5 to 10 words, capitalised and ended with a full stop, five to a paragraph.
    private static func encodeWords(_ data: Data) -> String {
        var text = ""
        var remainingInSentence = 0
        var sentences = 0
        for byte in data {
            var word = wordList[Int(byte)]
            if remainingInSentence == 0 {
                if sentences > 0 { text += sentences % 5 == 0 ? "\n\n" : " " }
                remainingInSentence = 5 + Int(byte % 6)
                sentences += 1
                word = word.prefix(1).uppercased() + word.dropFirst()
            } else {
                text += " "
            }
            text += word
            remainingInSentence -= 1
            if remainingInSentence == 0 { text += "." }
        }
        if remainingInSentence > 0 { text += "." }
        return text
    }

    /// Every word must be on the list; punctuation, case and line breaks do not matter.
    private static func decodeWords(_ text: String) -> Data? {
        let tokens = text.lowercased().split { !$0.isLetter }
        guard !tokens.isEmpty else { return nil }
        var data = Data(capacity: tokens.count)
        for token in tokens {
            guard let byte = wordIndex[String(token)] else { return nil }
            data.append(byte)
        }
        return data
    }

    // MARK: - Emoji: one byte per emoji

    /// U+1F400…U+1F4FF: single-code-point emoji (animals, food, objects). U+1F4FE is the one
    /// code point there that is not an emoji, so byte 0xFE is written as U+1F500 instead.
    private static let emojiBase: UInt32 = 0x1F400
    private static let emojiStandIn: (byte: UInt8, scalar: UInt32) = (0xFE, 0x1F500)
    private static let variationSelector: UInt32 = 0xFE0F

    private static func emojiScalar(for byte: UInt8) -> Unicode.Scalar {
        Unicode.Scalar(byte == emojiStandIn.byte ? emojiStandIn.scalar : emojiBase + UInt32(byte))!
    }

    private static func byte(forEmoji value: UInt32) -> UInt8? {
        if value == emojiStandIn.scalar { return emojiStandIn.byte }
        guard (emojiBase...emojiBase + 0xFF).contains(value), value != emojiBase + UInt32(emojiStandIn.byte) else { return nil }
        return UInt8(value - emojiBase)
    }

    private static func encodeEmoji(_ data: Data) -> String {
        var text = String.UnicodeScalarView()
        for (index, byte) in data.enumerated() {
            if index > 0, index % 16 == 0 { text.append("\n") }
            text.append(emojiScalar(for: byte))
        }
        return String(text)
    }

    /// Ignores whitespace and the emoji variation selector that some apps add.
    private static func decodeEmoji(_ text: String) -> Data? {
        var data = Data()
        for scalar in text.unicodeScalars {
            if scalar.properties.isWhitespace || scalar.value == variationSelector { continue }
            guard let byte = byte(forEmoji: scalar.value) else { return nil }
            data.append(byte)
        }
        return data.isEmpty ? nil : data
    }

    // MARK: - Persian: five bits per letter, in word-like groups

    /// The 32 letters of the Persian alphabet; a 5-bit value is its index.
    static let persianAlphabet: [Unicode.Scalar] = Array("ابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهی".unicodeScalars)

    private static let persianIndex: [Unicode.Scalar: UInt32] = {
        var index = Dictionary(uniqueKeysWithValues: persianAlphabet.enumerated().map { ($0.element, UInt32($0.offset)) })
        // Arabic keyboards and some apps write yeh and kaf with the Arabic code points.
        index["\u{064A}"] = index["ی"]
        index["\u{0643}"] = index["ک"]
        return index
    }()

    /// Word lengths cycle through this pattern, twelve words to a line.
    private static let persianWordLengths = [4, 3, 5, 2, 6, 3, 4, 5]
    private static let zeroWidthNonJoiner: UInt32 = 0x200C

    private static func encodePersian(_ data: Data) -> String {
        var letters: [Unicode.Scalar] = []
        var buffer: UInt32 = 0
        var bitCount = 0
        for byte in data {
            buffer = (buffer << 8) | UInt32(byte)
            bitCount += 8
            while bitCount >= 5 {
                bitCount -= 5
                letters.append(persianAlphabet[Int((buffer >> UInt32(bitCount)) & 0x1F)])
            }
        }
        if bitCount > 0 {
            letters.append(persianAlphabet[Int((buffer << UInt32(5 - bitCount)) & 0x1F)])
        }

        var text = String.UnicodeScalarView()
        var position = 0
        var word = 0
        while position < letters.count {
            if word > 0 { text.append(word % 12 == 0 ? "\n" : " ") }
            let length = persianWordLengths[word % persianWordLengths.count]
            text.append(contentsOf: letters[position..<min(position + length, letters.count)])
            position += length
            word += 1
        }
        return String(text)
    }

    /// Ignores whitespace and zero-width non-joiners; the last, incomplete byte is padding.
    private static func decodePersian(_ text: String) -> Data? {
        var data = Data()
        var buffer: UInt32 = 0
        var bitCount = 0
        for scalar in text.unicodeScalars {
            if scalar.properties.isWhitespace || scalar.value == zeroWidthNonJoiner { continue }
            guard let value = persianIndex[scalar] else { return nil }
            buffer = ((buffer << 5) | value) & 0x1FFF
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                data.append(UInt8((buffer >> UInt32(bitCount)) & 0xFF))
            }
        }
        return data.isEmpty ? nil : data
    }
}
