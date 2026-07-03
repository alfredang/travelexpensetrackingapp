import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The structured expense pulled out of one user utterance.
struct ParsedExpense {
    var itemName: String
    var amount: Double
    /// ISO 4217 code, e.g. "JPY".
    var currencyCode: String
    var locationName: String?
}

/// A planned itinerary stop pulled out of one user utterance.
struct ParsedStop {
    var title: String
    var date: Date?
    var locationName: String?
}

/// What the assistant understood from one utterance.
struct AssistantResult {
    enum Intent {
        case expense(ParsedExpense)
        case itinerary(ParsedStop)
    }

    var intent: Intent
    var usedAppleIntelligence: Bool
}

/// Turns free text / speech into either an expense ("ramen lunch 1200 yen at Ichiran")
/// or an itinerary stop ("visit Tokyo Tower tomorrow 10am").
///
/// On devices with Apple Intelligence (iOS 26+, model available) the ON-DEVICE
/// FoundationModels framework classifies the intent, words the title, and extracts
/// amount/currency/place. Everywhere else a deterministic parser takes over. Dates always
/// come from `NSDataDetector` and amounts are anchored to the deterministic number, so
/// neither clocks nor money ever hallucinate. Both paths are fully local.
enum ExpenseAssistant {

    /// - Parameter localCurrency: default currency when the utterance names none
    ///   (set in Settings — the currency of the country you're travelling in).
    static func draft(from raw: String, localCurrency: String) async -> AssistantResult {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackExpense = FallbackParser.parse(text, defaultCurrency: localCurrency)
        let detectedDate = FallbackParser.detectDate(in: text)

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability,
               let polished = await polish(text: text,
                                           fallback: fallbackExpense,
                                           detectedDate: detectedDate) {
                return polished
            }
        }
        #endif

        // Deterministic classification: money mentioned -> expense, otherwise a plan.
        if fallbackExpense.amount > 0 {
            return AssistantResult(intent: .expense(fallbackExpense), usedAppleIntelligence: false)
        }
        let stop = FallbackParser.parseStop(text, date: detectedDate)
        return AssistantResult(intent: .itinerary(stop), usedAppleIntelligence: false)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @Generable
    fileprivate struct IntentDraft {
        @Guide(description: "\"expense\" if money was spent on something, \"itinerary\" if it is a plan, visit, or activity to schedule")
        var kind: String

        @Guide(description: "The purchased item or planned activity, nicely worded in Title Case, at most 6 words, no prices or dates in it")
        var title: String

        @Guide(description: "The numeric amount spent if this is an expense, otherwise 0")
        var amount: Double

        @Guide(description: "ISO 4217 currency code of the amount if this is an expense, e.g. JPY, otherwise an empty string")
        var currencyCode: String

        @Guide(description: "The place, shop, or venue if one is mentioned, otherwise an empty string")
        var locationName: String
    }

    @available(iOS 26.0, *)
    private static func polish(text: String,
                               fallback: ParsedExpense,
                               detectedDate: Date?) async -> AssistantResult? {
        let session = LanguageModelSession(instructions: """
            You organise a traveller's notes. Classify each note as an "expense" (money was \
            spent) or an "itinerary" plan (somewhere to go / something to do). Word the item \
            or activity as a clean Title Case name, extract the amount and its currency for \
            expenses, and capture the place if mentioned. Do not invent details.
            """)
        do {
            let response = try await session.respond(to: "Note: \"\(text)\"",
                                                     generating: IntentDraft.self)
            let d = response.content
            let title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let location = d.locationName.isEmpty ? fallback.locationName : d.locationName

            if d.kind.lowercased().contains("expense") {
                var expense = ParsedExpense(itemName: title,
                                            amount: d.amount,
                                            currencyCode: d.currencyCode.uppercased(),
                                            locationName: location)
                // Money must never hallucinate: trust the deterministically parsed number.
                if fallback.amount > 0, abs(expense.amount - fallback.amount) > 0.005 {
                    expense.amount = fallback.amount
                }
                if expense.currencyCode.count != 3 {
                    expense.currencyCode = fallback.currencyCode
                }
                guard expense.amount > 0 else { return nil }
                return AssistantResult(intent: .expense(expense), usedAppleIntelligence: true)
            }

            // Itinerary: date comes only from the deterministic detector.
            let stop = ParsedStop(title: title, date: detectedDate, locationName: location)
            return AssistantResult(intent: .itinerary(stop), usedAppleIntelligence: true)
        } catch {
            return nil                                   // any model hiccup -> deterministic path
        }
    }
    #endif
}

/// Deterministic parser used on non-Apple-Intelligence devices and as the sanity anchor.
enum FallbackParser {

    private static let symbolMap: [(String, String)] = [
        ("S$", "SGD"), ("US$", "USD"), ("NT$", "TWD"), ("HK$", "HKD"), ("A$", "AUD"),
        ("NZ$", "NZD"), ("RM", "MYR"), ("Rp", "IDR"), ("₹", "INR"), ("¥", "JPY"),
        ("€", "EUR"), ("£", "GBP"), ("₩", "KRW"), ("฿", "THB"), ("₫", "VND"),
        ("₱", "PHP"), ("$", "USD"),
    ]

    private static let wordMap: [String: String] = [
        "yen": "JPY", "jpy": "JPY",
        "euro": "EUR", "euros": "EUR", "eur": "EUR",
        "pound": "GBP", "pounds": "GBP", "quid": "GBP", "gbp": "GBP",
        "won": "KRW", "krw": "KRW",
        "baht": "THB", "thb": "THB",
        "ringgit": "MYR", "myr": "MYR",
        "rupiah": "IDR", "idr": "IDR",
        "rupee": "INR", "rupees": "INR", "inr": "INR",
        "dong": "VND", "vnd": "VND",
        "peso": "PHP", "pesos": "PHP", "php": "PHP",
        "yuan": "CNY", "rmb": "CNY", "cny": "CNY",
        "franc": "CHF", "francs": "CHF", "chf": "CHF",
        "dollar": "USD", "dollars": "USD", "usd": "USD",
        "sgd": "SGD", "aud": "AUD", "nzd": "NZD", "hkd": "HKD", "twd": "TWD",
        "cad": "CAD", "sek": "SEK", "nok": "NOK", "dkk": "DKK", "krona": "SEK",
        "zloty": "PLN", "pln": "PLN", "lira": "TRY", "try": "TRY", "zar": "ZAR",
        "krone": "NOK", "koruna": "CZK", "czk": "CZK", "forint": "HUF", "huf": "HUF",
    ]

    /// First natural-language date/time in the text ("tomorrow 10am", "friday 2pm").
    static func detectDate(in text: String) -> Date? {
        guard let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, options: [], range: range).first?.date
    }

    static func parse(_ text: String, defaultCurrency: String) -> ParsedExpense {
        var working = text

        // 1. Location: text after the last " at " / " in " / " from " that isn't an
        //    amount, currency, or date/time fragment.
        var location: String?
        for marker in [" at ", " in ", " from "] {
            if let range = working.range(of: marker, options: [.backwards, .caseInsensitive]) {
                let candidate = String(working[range.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty,
                   candidate.rangeOfCharacter(from: .letters) != nil,
                   Double(candidate.filter { !$0.isWhitespace }) == nil,
                   currencyCode(inToken: candidate.lowercased()) == nil,
                   detectDate(in: candidate) == nil {
                    location = candidate
                    working = String(working[..<range.lowerBound])
                    break
                }
            }
        }

        // 2. Currency: symbol first, then word/code tokens.
        var currency: String?
        for (symbol, code) in symbolMap where working.contains(symbol) {
            currency = code
            working = working.replacingOccurrences(of: symbol, with: " ")
            break
        }

        var tokens = working
            .components(separatedBy: CharacterSet.whitespacesAndNewlines)
            .filter { !$0.isEmpty }

        if currency == nil {
            for (i, token) in tokens.enumerated() {
                if let code = currencyCode(inToken: token.lowercased()) {
                    currency = code
                    tokens.remove(at: i)
                    break
                }
            }
        }

        // 3. Amount: first numeric token (commas allowed).
        var amount: Double = 0
        for (i, token) in tokens.enumerated() {
            let cleaned = token
                .replacingOccurrences(of: ",", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,!?"))
            if let value = Double(cleaned), value > 0 {
                amount = value
                tokens.remove(at: i)
                break
            }
        }

        // 4. Item name: what's left, minus filler words, Title Cased.
        let fillers: Set<String> = ["a", "an", "the", "for", "on", "of", "spent", "paid",
                                    "bought", "buy", "got", "cost", "costs", "was", "is",
                                    "add", "expense", "i", "we", "my", "some"]
        let nameTokens = tokens.filter { !fillers.contains($0.lowercased()) }
        var itemName = nameTokens
            .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
        if itemName.isEmpty { itemName = "Expense" }

        return ParsedExpense(itemName: itemName,
                             amount: amount,
                             currencyCode: currency ?? defaultCurrency,
                             locationName: location)
    }

    /// Parses an itinerary utterance like "visit Tokyo Tower tomorrow 10am".
    static func parseStop(_ text: String, date: Date?) -> ParsedStop {
        var working = text

        // Strip the date/time phrase so it doesn't pollute the title.
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            let range = NSRange(working.startIndex..., in: working)
            if let match = detector.matches(in: working, options: [], range: range).first,
               let r = Range(match.range, in: working) {
                working.removeSubrange(r)
            }
        }

        // Location after " at " / " in " (post-date-strip, so "at 10am" is already gone).
        var location: String?
        for marker in [" at ", " in "] {
            if let range = working.range(of: marker, options: [.backwards, .caseInsensitive]) {
                let candidate = String(working[range.upperBound...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
                if !candidate.isEmpty, candidate.rangeOfCharacter(from: .letters) != nil {
                    location = candidate
                    working = String(working[..<range.lowerBound])
                    break
                }
            }
        }

        let fillers: Set<String> = ["a", "an", "the", "to", "on", "at", "go", "going",
                                    "visit", "visiting", "plan", "see", "i", "we", "my",
                                    "want", "will", "would", "like"]
        let tokens = working
            .components(separatedBy: CharacterSet.whitespacesAndNewlines)
            .filter { !$0.isEmpty && !fillers.contains($0.lowercased()) }
        var title = tokens
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
        if title.isEmpty { title = location ?? "Trip Stop" }

        return ParsedStop(title: title, date: date, locationName: location)
    }

    private static func currencyCode(inToken token: String) -> String? {
        let stripped = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?"))
        if let code = wordMap[stripped] { return code }
        if stripped.count == 3, stripped.allSatisfy({ $0.isLetter }),
           CurrencyService.supportedCurrencies.contains(stripped.uppercased()) {
            return stripped.uppercased()
        }
        return nil
    }
}
