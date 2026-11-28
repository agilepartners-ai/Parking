import CoreLocation

final class Location: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var pending: CheckedContinuation<CLLocation, Error>?
    private var timeout: Timer?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    @MainActor func current() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            guard pending == nil else {
                continuation.resume(throwing: AppError("A location request is already running."))
                return
            }
            pending = continuation
            timeout = Timer.scheduledTimer(withTimeInterval: 25, repeats: false) { [weak self] _ in
                self?.finish(.failure(AppError("Location timed out. Try again with a clear view of the sky.")))
            }
            authorize()
        }
    }

    private func authorize() {
        guard pending != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.startUpdatingLocation()
        default: finish(.failure(AppError("Allow location access in Settings to find parking and start a session.")))
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { authorize() }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last, abs(fix.timestamp.timeIntervalSinceNow) < 15,
              (0...150).contains(fix.horizontalAccuracy) else { return }
        finish(.success(fix))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code != .locationUnknown { finish(.failure(error)) }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        manager.stopUpdatingLocation()
        timeout?.invalidate()
        pending?.resume(with: result)
        pending = nil
    }
}
