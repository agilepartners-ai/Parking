import SwiftUI
import CoreLocation

@MainActor final class Driver: ObservableObject {
    @Published var signedIn = false
    @Published var busy = false
    @Published var message: String?
    @Published var vehicles: [Vehicle] = []
    @Published var selected: UUID?
    @Published var ready = false
    @Published var active: ParkingSession?
    @Published var receipt: ParkingSession?
    @Published var areas: [Area] = []
    @Published var center: CLLocationCoordinate2D?
    @Published var discoveryID = UUID()

    @Published var profile: Profile?
    @Published var history: [ParkingSession] = []
    @Published var currentArea: Area?
    @Published var planned: Int? = 60
    let api = API()
    private let gps = Location()
    private var pendingStart: (vehicle: UUID, key: String)?

    func perform(_ action: @MainActor () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await action() }
        catch { message = error.localizedDescription }
    }

    func signIn(_ email: String, _ password: String) async throws {
        try await api.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), password: password)
        signedIn = true
        try await reload()
    }

    func reload() async throws {
        ready = false
        active = try await api.rpc("my_active_session")
        if active != nil { pendingStart = nil }
        let recent: [ParkingSession] = try await api.rpc("my_sessions", ["p_limit": 100])
        history = recent
        profile = try await api.rpc("my_profile")
        receipt = recent.first { $0.fee_cents != nil && $0.status != "active" }
        vehicles = try await api.vehicles()
        if !vehicles.contains(where: { $0.id == selected }) {
            selected = (vehicles.first { $0.is_default } ?? vehicles.first)?.id
        }
        ready = true
    }

    func discover() async throws {
        let fix = try await gps.current()
        areas = try await api.rpc("list_areas", ["p_lat": fix.coordinate.latitude,
                                                "p_lng": fix.coordinate.longitude, "p_radius_m": 4000])
        currentArea = try await api.rpc("detect_area", ["p_lat": fix.coordinate.latitude, "p_lng": fix.coordinate.longitude])
        center = fix.coordinate
        discoveryID = UUID()
    }

    func start() async throws {
        guard ready, active == nil, let vehicle = selected else { return }
        let fix = try await gps.current()
        let key = pendingStart?.vehicle == vehicle ? pendingStart!.key : UUID().uuidString
        pendingStart = (vehicle, key)
        var fields: [String: Any] = ["p_vehicle_id": vehicle.uuidString, "p_idempotency_key": key,
                                    "p_lat": fix.coordinate.latitude, "p_lng": fix.coordinate.longitude,
                                    "p_accuracy": fix.horizontalAccuracy]
        if let planned = planned { fields["p_planned_minutes"] = planned }
        if fix.speed >= 0 { fields["p_speed"] = fix.speed }
        do {
            let session: ParkingSession = try await api.rpc("start_session", fields)
            if session.status == "active" { active = session } else { receipt = session }
            pendingStart = nil
        } catch {
            // A timeout can arrive after the transaction committed.
            try? await reload()
            if active == nil { throw error }
        }
    }

    func end() async throws {
        guard let session = active else { return }
        do {
            receipt = try await api.rpc("end_session", ["p_session_id": session.id.uuidString])
            active = nil
            if let receipt = receipt { history.removeAll { $0.id == receipt.id }; history.insert(receipt, at: 0) }
        } catch {
            try? await reload()
            if receipt?.id != session.id { throw error }
        }
    }

    func signOut() {
        profile = nil
        history = []
        currentArea = nil
        planned = 60
        api.signOut()
        signedIn = false
        ready = false
        active = nil
        receipt = nil
        vehicles = []
        selected = nil
        pendingStart = nil
        center = nil
        areas = []
    }
}
