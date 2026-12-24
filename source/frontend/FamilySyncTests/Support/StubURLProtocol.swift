import Foundation
import Synchronization
import Testing

enum StubResponse: Sendable {
    case status(Int, body: Data = Data())
    case failure(URLError)
}

struct RecordedRequest: Sendable {
    let method: String?
    let path: String?
    let contentType: String?
    let body: Data
}

// Why: Swift Testing runs tests in parallel and URLProtocol registration is class-wide, so each
// stub owns a unique host and only ever sees its own requests.
struct HTTPStub {
    let baseURL: URL
    let session: URLSession
    private let host: String

    init(_ response: StubResponse) throws {
        host = "\(UUID().uuidString.lowercased()).stub.test"
        baseURL = try #require(URL(string: "https://\(host)"))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        session = URLSession(configuration: configuration)
        StubURLProtocol.register(response, for: host)
    }

    var requests: [RecordedRequest] {
        StubURLProtocol.requests(for: host)
    }
}

final class StubURLProtocol: URLProtocol {
    private struct Route {
        let response: StubResponse
        var requests: [RecordedRequest] = []
    }

    private static let routes = Mutex<[String: Route]>([:])

    static func register(_ response: StubResponse, for host: String) {
        routes.withLock { $0[host] = Route(response: response) }
    }

    static func requests(for host: String) -> [RecordedRequest] {
        routes.withLock { $0[host]?.requests ?? [] }
    }

    override static func canInit(with request: URLRequest) -> Bool {
        routes.withLock { $0[request.url?.host() ?? ""] != nil }
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let host = url.host() else { return }
        let response = Self.routes.withLock { routes in
            routes[host]?.requests.append(recorded(request))
            return routes[host]?.response
        }
        respond(with: response ?? .failure(URLError(.badServerResponse)), to: url)
    }

    override func stopLoading() {}

    private func respond(with response: StubResponse, to url: URL) {
        switch response {
        case let .failure(error):
            client?.urlProtocol(self, didFailWithError: error)
        case let .status(code, body):
            let http = HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)
            http.map { client?.urlProtocol(self, didReceive: $0, cacheStoragePolicy: .notAllowed) }
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

private func recorded(_ request: URLRequest) -> RecordedRequest {
    RecordedRequest(
        method: request.httpMethod,
        path: request.url?.path(),
        contentType: request.value(forHTTPHeaderField: "Content-Type"),
        body: request.httpBody ?? request.httpBodyStream.map(readAll) ?? Data()
    )
}

// Why: URLSession hands a protocol the body as a stream, never as httpBody.
private func readAll(_ stream: InputStream) -> Data {
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        guard count > 0 else { break }
        data.append(buffer, count: count)
    }
    return data
}
