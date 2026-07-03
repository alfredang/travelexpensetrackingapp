import Foundation

/// Live exchange rates from the free, key-less Frankfurter API (ECB reference rates).
/// The base URL ships in Info.plist under `CurrencyAPIBaseURL`.
enum CurrencyService {

    struct Conversion {
        let converted: Double
        let rate: Double
    }

    enum ServiceError: LocalizedError {
        case badURL
        case badResponse
        case unsupportedCurrency(String)

        var errorDescription: String? {
            switch self {
            case .badURL: return "The currency API URL is misconfigured."
            case .badResponse: return "The currency service returned an unexpected response."
            case .unsupportedCurrency(let code): return "Rates for \(code) aren't available."
            }
        }
    }

    /// Currencies published by the ECB / Frankfurter.
    static let supportedCurrencies: Set<String> = [
        "AUD", "BGN", "BRL", "CAD", "CHF", "CNY", "CZK", "DKK", "EUR", "GBP",
        "HKD", "HUF", "IDR", "ILS", "INR", "ISK", "JPY", "KRW", "MXN", "MYR",
        "NOK", "NZD", "PHP", "PLN", "RON", "SEK", "SGD", "THB", "TRY", "USD", "ZAR",
    ]

    /// Codes offered in the preferred-currency picker.
    static let pickerCurrencies: [String] = [
        "SGD", "USD", "EUR", "GBP", "JPY", "KRW", "THB", "MYR", "IDR", "INR",
        "CNY", "HKD", "AUD", "NZD", "CAD", "CHF", "PHP",
    ]

    static var baseURL: URL? {
        guard let s = Bundle.main.object(forInfoDictionaryKey: "CurrencyAPIBaseURL") as? String else {
            return nil
        }
        return URL(string: s)
    }

    /// Converts `amount` from one ISO code to another using the latest daily rate.
    static func convert(amount: Double, from: String, to: String) async throws -> Conversion {
        let from = from.uppercased(), to = to.uppercased()
        if from == to { return Conversion(converted: amount, rate: 1) }
        guard supportedCurrencies.contains(from) else { throw ServiceError.unsupportedCurrency(from) }
        guard supportedCurrencies.contains(to) else { throw ServiceError.unsupportedCurrency(to) }

        let rate = try await latestRate(from: from, to: to)
        return Conversion(converted: amount * rate, rate: rate)
    }

    private struct RatesResponse: Decodable {
        let rates: [String: Double]
    }

    private static func latestRate(from: String, to: String) async throws -> Double {
        guard let base = baseURL,
              var comps = URLComponents(url: base.appendingPathComponent("latest"),
                                        resolvingAgainstBaseURL: false) else {
            throw ServiceError.badURL
        }
        comps.queryItems = [
            URLQueryItem(name: "base", value: from),
            URLQueryItem(name: "symbols", value: to),
        ]
        guard let url = comps.url else { throw ServiceError.badURL }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ServiceError.badResponse
        }
        guard let rate = try JSONDecoder().decode(RatesResponse.self, from: data).rates[to] else {
            throw ServiceError.unsupportedCurrency(to)
        }
        return rate
    }
}

extension Double {
    /// "JPY 1,200" / "SGD 10.85" style money text.
    func money(_ code: String) -> String {
        formatted(.currency(code: code).presentation(.narrow))
    }
}
