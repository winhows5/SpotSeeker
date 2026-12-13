import CoreLocation

// Tracks the device location while the camera page is open, so each photo can be
// tagged with where it was taken. Deliberately publishes nothing: location updates
// arrive about once a second and must not re-render the camera page (and its carousel).
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    // One instance for the app, so the permission prompt can be shown at launch
    // and the camera page then uses the same manager
    static let shared = LocationProvider()

    private let manager = CLLocationManager()
    private var latest: CLLocation?
    private var isActive = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
    }

    // Location for a photo taken right now. A fix older than two minutes is dropped,
    // since it may be from somewhere else and would tag the photo wrongly.
    var currentLocation: CLLocation? {
        guard let latest = latest, -latest.timestamp.timeIntervalSinceNow < 120 else { return nil }
        return latest
    }

    // Shows the system permission prompt if the user hasn't answered it yet.
    // Called at app launch, so the prompt never interrupts taking a photo.
    func requestPermission() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    // Starts updates if permitted; if the prompt is still open, updates start
    // once it is answered (see locationManagerDidChangeAuthorization)
    // Last fix however old, for rough uses like distances in the feed
    var lastKnownLocation: CLLocation? { latest }

    func start() {
        isActive = true
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func stop() {
        isActive = false
        manager.stopUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if isActive && (status == .authorizedWhenInUse || status == .authorizedAlways) {
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        latest = locations.last
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[Location] \(error.localizedDescription)")
    }
}
