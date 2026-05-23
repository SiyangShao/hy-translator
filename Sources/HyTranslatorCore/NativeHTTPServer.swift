import Foundation
import Network

public final class NativeHTTPServer: @unchecked Sendable {
    private let listener: NWListener
    private let router: Router

    public init(host: String, port: UInt16, router: Router) throws {
        self.router = router
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        if let tcpOptions = parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcpOptions.noDelay = true
        }
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw NSError(
                domain: "hy-translator.NativeHTTPServer",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "invalid port: \(port)"]
            )
        }
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: nwPort)
        self.listener = try NWListener(using: parameters)
    }

    public func start() {
        listener.newConnectionHandler = { [router] connection in
            connection.start(queue: .global(qos: .userInitiated))
            Self.receive(connection: connection, router: router)
        }
        listener.start(queue: .global(qos: .userInitiated))
    }

    public func waitForever() async {
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
    }

    public func cancel() {
        listener.cancel()
    }

    private static func receive(connection: NWConnection, router: Router) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1_048_576) { data, _, _, error in
            guard error == nil, let data, !data.isEmpty else {
                connection.cancel()
                return
            }

            Task {
                let request = parseRequest(data)
                let response: HTTPResponse
                if let request {
                    response = await router.route(request)
                } else {
                    response = HTTPResponse(
                        status: 400,
                        headers: ["Content-Type": "application/json; charset=utf-8"],
                        body: Data(#"{"error":"invalid HTTP request"}"#.utf8)
                    )
                }
                let bytes = serialize(response)
                connection.send(content: bytes, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
    }

    private static let headerDelimiter = Data([0x0D, 0x0A, 0x0D, 0x0A])

    private static func parseRequest(_ data: Data) -> HTTPRequest? {
        guard let delimiterRange = data.range(of: headerDelimiter) else {
            return nil
        }

        let headerData = data.subdata(in: data.startIndex ..< delimiterRange.lowerBound)
        let body = data.subdata(in: delimiterRange.upperBound ..< data.endIndex)

        guard let header = String(data: headerData, encoding: .utf8) else { return nil }
        let lines = header.split(separator: "\r\n", omittingEmptySubsequences: false)
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        return HTTPRequest(method: String(parts[0]), path: String(parts[1]), body: body)
    }

    private static func serialize(_ response: HTTPResponse) -> Data {
        var headers = response.headers
        headers["Content-Length"] = "\(response.body.count)"
        headers["Connection"] = "close"

        let reason = HTTPReason.reason(for: response.status)
        var head = "HTTP/1.1 \(response.status) \(reason)\r\n"
        for key in headers.keys.sorted() {
            head += "\(key): \(headers[key] ?? "")\r\n"
        }
        head += "\r\n"

        var data = Data(head.utf8)
        data.append(response.body)
        return data
    }
}

private enum HTTPReason {
    static func reason(for status: Int) -> String {
        switch status {
        case 200: "OK"
        case 400: "Bad Request"
        case 404: "Not Found"
        case 405: "Method Not Allowed"
        case 500: "Internal Server Error"
        default: "OK"
        }
    }
}
