import Foundation

public enum APIError: Error, Equatable, Sendable {
    case badRequest(String)
    case notFound
    case methodNotAllowed
    case internalError(String)

    public var status: Int {
        switch self {
        case .badRequest: 400
        case .notFound: 404
        case .methodNotAllowed: 405
        case .internalError: 500
        }
    }

    public var message: String {
        switch self {
        case .badRequest(let message): message
        case .notFound: "not found"
        case .methodNotAllowed: "method not allowed"
        case .internalError(let message): message
        }
    }
}
