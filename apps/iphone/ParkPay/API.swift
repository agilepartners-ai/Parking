import Foundation

struct Vehicle: Decodable, Identifiable {
    let id: UUID
    let plate: String
    let nickname: String?
    let make, model: String?
    let is_default: Bool
}

struct Area: Decodable, Identifiable {
    struct Geometry: Decodable {
        // PostGIS geometry(MultiPolygon, 4326), ordered longitude then latitude.
        let coordinates: [[[[Double]]]]
    }
    let id: UUID
    let name: String
    let level: Int
    let operator_name: String
    let timezone: String
    let plan: RatePlan?
    let max_stay_minutes: Int?
    let available: Int?
    let geometry: Geometry
}

struct ParkingSession: Decodable, Identifiable {
    let id: UUID
    let area_id: UUID
    let started_at: String
    let ended_at: String?
    let planned_minutes: Int?
    let area_name: String
    let plate: String
    let status: String
    let duration_minutes: Int?
    let fee_cents: Int?
    let currency: String
    let receipt_no: String?

    var formattedFee: String? { fee_cents.map { money($0, currency) } }
}

struct Profile: Decodable {
    let full_name: String
    let role: String
    let email: String?
}

struct AppError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

private struct Tokens: Decodable {
    let access_token: String
    let refresh_token: String
}

private struct ServerError: Decodable, LocalizedError {
    let message: String?
    let msg: String?
    let error_description: String?
    var errorDescription: String? {
        error_description ?? msg ?? message?.replacingOccurrences(of: "_", with: " ")
    }
}

// All calls are serialized by the driver's UI. Tokens live only in memory.
@MainActor final class API {
    private var tokens: Tokens?
    private let transport = URLSession(configuration: .ephemeral)

    func signIn(email: String, password: String) async throws {
        tokens = try await authenticate("password", ["email": email, "password": password])
    }

    func signup(email: String, password: String, name: String) async throws {
        _ = try await request("auth/v1/signup", ["email": email, "password": password,
                                                "data": ["full_name": name]], [])
    }

    func resetPassword(email: String) async throws {
        _ = try await request("auth/v1/recover", ["email": email],
                              [URLQueryItem(name: "redirect_to", value: "https://parkpay-site.pages.dev/reset-password")])
    }

    func addVehicle(_ fields: [String: Any]) async throws {
        struct Membership: Decodable { let account_id: UUID }
        let accounts: [Membership] = try await read("rest/v1/account_member", nil, [
            URLQueryItem(name: "select", value: "account_id"), URLQueryItem(name: "limit", value: "1")])
        guard let id = accounts.first?.account_id else { throw AppError("No driver account found.") }
        var body = fields
        body["account_id"] = id.uuidString
        let _: Int? = try await read("rest/v1/vehicle", body, [])
    }

    func signOut() { tokens = nil }

    private func authenticate(_ grant: String, _ fields: [String: Any]) async throws -> Tokens {
        let data = try await request("auth/v1/token", fields, [URLQueryItem(name: "grant_type", value: grant)])
        return try JSONDecoder().decode(Tokens.self, from: data)
    }

    func vehicles() async throws -> [Vehicle] {
        try await read("rest/v1/vehicle", nil, [
            URLQueryItem(name: "select", value: "id,plate,nickname,is_default,make,model"),
            URLQueryItem(name: "archived_at", value: "is.null"),
            URLQueryItem(name: "order", value: "created_at.asc")
        ])
    }

    func rpc<T: Decodable>(_ name: String, _ fields: [String: Any] = [:]) async throws -> T {
        try await read("rest/v1/rpc/" + name, fields, [])
    }

    private func read<T: Decodable>(_ path: String, _ body: [String: Any]?, _ query: [URLQueryItem]) async throws -> T {
        guard let current = tokens else { throw AppError("Sign in to continue.") }
        let data: Data
        do {
            data = try await request(path, body, query, current.access_token)
        } catch URLError.userAuthenticationRequired {
            tokens = try await authenticate("refresh_token", ["refresh_token": current.refresh_token])
            data = try await request(path, body, query, tokens?.access_token)
        }
        // Some PostgREST versions return an empty body for a SQL NULL scalar.
        return try JSONDecoder().decode(T.self, from: data.isEmpty ? Data("null".utf8) : data)
    }

    private func request(_ path: String, _ body: [String: Any]?, _ query: [URLQueryItem],
                         _ token: String? = nil) async throws -> Data {
        guard let host = Bundle.main.object(forInfoDictionaryKey: "SupabaseHost") as? String,
              !host.isEmpty, let key = Bundle.main.object(forInfoDictionaryKey: "SupabasePublicKey") as? String,
              !key.isEmpty else { throw AppError("Set the Supabase host and public key in Local.xcconfig and rebuild.") }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/" + path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw AppError("Check the Supabase host in Local.xcconfig.") }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue(key, forHTTPHeaderField: "apikey")
        if let token = token { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body = body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await transport.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 401, token != nil { throw URLError(.userAuthenticationRequired) }
        guard (200..<300).contains(http.statusCode) else {
            if let error = try? JSONDecoder().decode(ServerError.self, from: data),
               error.errorDescription != nil { throw error }
            throw AppError("The server returned HTTP \(http.statusCode).")
        }
        return data
    }
}
