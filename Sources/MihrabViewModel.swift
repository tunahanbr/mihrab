import Foundation
import Observation
import CoreLocation
import Adhan
import UIKit

enum PrayerCalculationMethod: String, CaseIterable, Identifiable {
    case muslimWorldLeague = "Muslim World League"
    case egyptian = "Egyptian General Authority"
    case karachi = "Karachi"
    case ummAlQura = "Umm Al-Qura"
    case dubai = "Dubai"
    case moonsightingCommittee = "Moonsighting Committee"
    case northAmerica = "North America"
    case tehran = "Tehran"
    case turkey = "Turkey"
    
    var id: String { rawValue }
    
    var params: CalculationParameters {
        switch self {
        case .muslimWorldLeague:
            return CalculationMethod.muslimWorldLeague.params
        case .egyptian:
            return CalculationMethod.egyptian.params
        case .karachi:
            return CalculationMethod.karachi.params
        case .ummAlQura:
            return CalculationMethod.ummAlQura.params
        case .dubai:
            return CalculationMethod.dubai.params
        case .moonsightingCommittee:
            return CalculationMethod.moonsightingCommittee.params
        case .northAmerica:
            return CalculationMethod.northAmerica.params
        case .tehran:
            return CalculationMethod.tehran.params
        case .turkey:
            return CalculationMethod.turkey.params
        }
    }
}

@Observable
final class MihrabViewModel: NSObject, CLLocationManagerDelegate {
    // MARK: - Public Observable Properties
    
    var prayerTimes: [PrayerTime] = []
    var nextPrayer: PrayerTime?
    var userLocation: String = "Locating..."
    var currentTime: Date = Date()
    var isLoading: Bool = true
    var errorMessage: String?
    var calculationMethod: PrayerCalculationMethod = .muslimWorldLeague {
        didSet {
            recalculatePrayerTimes()
        }
    }
    var islamicDate: String = ""
    
    // Qibla/Compass Properties
    var qiblaDirection: Double = 0.0  // Direction to Qibla in degrees from true north
    var currentHeading: Double = 0.0  // Current device heading in degrees
    var headingAccuracy: Double = 0.0 // Heading accuracy
    var isCompassCalibrating: Bool = false
    
    // MARK: - Private Properties
    
    private let locationManager = CLLocationManager()
    private let geoCoder = CLGeocoder()
    private let calendar = Calendar.current
    private var lastCoordinate: CLLocationCoordinate2D?
    private var timer: Timer?
    private var locationTimeoutTimer: Timer?
    private var hasReceivedLocation = false
    private var demoModeEnabled = false
    
    // MARK: - Initialization
    
    override init() {
        super.init()
        configureDemoModeIfNeeded()
        if demoModeEnabled {
            return
        }
        setupLocationManager()
        startTimeUpdates()
    }
    
    deinit {
        timer?.invalidate()
        locationTimeoutTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: - Location Manager Setup
    
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
        // Only request location updates when user moves 10 km or more to save battery
        // Prayer times don't significantly change within 10 km radius
        locationManager.distanceFilter = 10000
        
        // Start heading updates for compass
        if CLLocationManager.headingAvailable() {
            locationManager.headingFilter = 1 // Update with 1 degree changes
            locationManager.startUpdatingHeading()
        }
        
        let status = CLLocationManager.authorizationStatus()
        
        switch status {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
            // Start timeout immediately - callback will come when user grants permission
            startLocationTimeout()
        case .authorizedWhenInUse, .authorizedAlways:
            print("[Mihrab] Location already authorized - starting updates")
            locationManager.startUpdatingLocation()
            startLocationTimeout()
        case .denied, .restricted:
            handleLocationDenied()
        @unknown default:
            handleLocationDenied()
        }
    }

    private func configureDemoModeIfNeeded() {
        let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        guard isPreview else { return }

        demoModeEnabled = true
        isLoading = false
        errorMessage = nil
        currentTime = makeDemoTime()
        hasReceivedLocation = true
        
        // Use Wels, Austria as demo location for Canvas Preview only
        let demoCoordinate = CLLocationCoordinate2D(latitude: 48.1654, longitude: 14.0366)
        userLocation = "Wels, Austria"
        lastCoordinate = demoCoordinate
        calculatePrayerTimes(for: demoCoordinate)
    }

    private func makeDemoTime() -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = 22
        components.minute = 3
        return calendar.date(from: components) ?? Date()
    }
    
    private func startLocationTimeout() {
        // Timeout to 10 seconds for location acquisition
        locationTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: false) { [weak self] _ in
            if !(self?.hasReceivedLocation ?? false) {
                self?.locationManager.stopUpdatingLocation()
                self?.hasReceivedLocation = true
                self?.isLoading = false
                
                // Fallback for simulator: Set location via Simulator > Features > Location
                let defaultCoordinate = CLLocationCoordinate2D(latitude: 48.1634, longitude: 14.0386)
                self?.userLocation = "San Francisco (set simulator location: Simulator > Features > Location)"
                self?.errorMessage = "No location available. Please set a simulator location from the menu."
                self?.calculatePrayerTimes(for: defaultCoordinate)
                
                print("[Mihrab] Location timeout - no location received. Using fallback.")
            }
        }
    }
    
    // MARK: - CLLocationManagerDelegate Methods
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = CLLocationManager.authorizationStatus()
        print("[Mihrab] Authorization changed: \(status.rawValue)")
        
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            print("[Mihrab] Location permission granted - starting location updates")
            locationManager.startUpdatingLocation()
            startLocationTimeout()
        case .denied, .restricted:
            print("[Mihrab] Location permission denied/restricted")
            handleLocationDenied()
        default:
            print("[Mihrab] Authorization status: notDetermined")
            break
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        
        let coordinate = location.coordinate
        print("[Mihrab] Location updated: \(coordinate)")
        
        // Check if this is significantly different from last calculation location
        if let lastCoord = lastCoordinate {
            let lastLocation = CLLocation(latitude: lastCoord.latitude, longitude: lastCoord.longitude)
            let newLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            let distanceMeters = newLocation.distance(from: lastLocation)
            
            // Only update if moved more than 10 km
            if distanceMeters < 10000 {
                print("[Mihrab] Moved only \(Int(distanceMeters))m - skipping prayer time recalculation")
                return
            }
        }
        
        // First location received or significant movement detected
        if !hasReceivedLocation {
            print("[Mihrab] First location received")
            locationTimeoutTimer?.invalidate()
            hasReceivedLocation = true
            isLoading = false
        }
        
        lastCoordinate = coordinate
        
        // Calculate prayer times with the new coordinate
        calculatePrayerTimes(for: coordinate)
        
        // Reverse geocode to get location name
        reverseGeocode(coordinate: coordinate)
        
        // Keep location manager running to detect future significant movements
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let nsError = error as NSError
        print("[Mihrab] Location error: \(error.localizedDescription) (code: \(nsError.code))")
        
        if nsError.code == CLError.locationUnknown.rawValue {
            // Transient error, retry
            print("[Mihrab] Transient location error - retrying")
            return
        }
        
        errorMessage = "Location error: \(error.localizedDescription)"
        handleLocationDenied()
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // Use magnetic heading for immediate visual feedback, but true heading when available
        if newHeading.trueHeading >= 0 {
            currentHeading = newHeading.trueHeading
        } else {
            currentHeading = newHeading.magneticHeading
        }
        
        headingAccuracy = newHeading.headingAccuracy
        
        // Check if calibration is needed (negative accuracy means invalid)
        if newHeading.headingAccuracy < 0 {
            isCompassCalibrating = true
        } else {
            isCompassCalibrating = false
        }
    }
    
    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        // Return true to display the heading calibration alert
        return true
    }
    
    // MARK: - Prayer Time Calculation
    
    private func calculatePrayerTimes(for coordinate: CLLocationCoordinate2D) {
        let coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)

        var dateComponents = calendar.dateComponents([.year, .month, .day], from: currentTime)
        
        let params = calculationMethod.params
        
        guard let prayerTimes = PrayerTimes(coordinates: coordinates, date: dateComponents, calculationParameters: params) else {
            errorMessage = "Could not calculate prayer times"
            isLoading = false
            return
        }
        
        updatePrayerTimesArray(prayerTimes)
        calculateNextPrayer()
        updateIslamicDate()
        calculateQiblaDirection(from: coordinate)
        isLoading = false
    }
    
    private func updatePrayerTimesArray(_ prayerTimes: PrayerTimes) {
        let times = [
            ("Fajr", prayerTimes.fajr),
            ("Sunrise", prayerTimes.sunrise),
            ("Dhuhr", prayerTimes.dhuhr),
            ("Asr", prayerTimes.asr),
            ("Maghrib", prayerTimes.maghrib),
            ("Isha", prayerTimes.isha)
        ]
        
        self.prayerTimes = times.map { PrayerTime(name: $0.0, time: $0.1) }
    }
    
    private func recalculatePrayerTimes() {
        guard let lastCoord = lastCoordinate else { return }
        isLoading = true
        calculatePrayerTimes(for: lastCoord)
    }
    
    private func calculateNextPrayer() {
        let now = currentTime
        
        // Find the next prayer after current time
        if let nextPrayerTime = prayerTimes.first(where: { $0.time > now }) {
            self.nextPrayer = nextPrayerTime
        } else {
            // All prayers have passed, next is Fajr tomorrow
            if let fajrTomorrow = calendar.date(byAdding: .day, value: 1, to: prayerTimes.first?.time ?? Date()) {
                let tomorrow = calendar.dateComponents([.year, .month, .day], from: fajrTomorrow)
                let params = CalculationMethod.muslimWorldLeague.params
                
                if let lastCoord = lastCoordinate,
                   let tomorrowPrayers = PrayerTimes(
                       coordinates: Coordinates(latitude: lastCoord.latitude, longitude: lastCoord.longitude),
                       date: tomorrow,
                       calculationParameters: params
                   ) {
                    self.nextPrayer = PrayerTime(name: "Fajr (Tomorrow)", time: tomorrowPrayers.fajr)
                }
            }
        }
    }
    
    private func updateIslamicDate() {
        let islamicCalendar = Calendar(identifier: .islamicCivil)
        let components = islamicCalendar.dateComponents([.year, .month, .day], from: currentTime)
        
        guard let day = components.day, let month = components.month, let year = components.year else {
            islamicDate = ""
            return
        }
        
        let monthNames = [
            "Muharram", "Safar", "Rabi' al-awwal", "Rabi' al-thani",
            "Jumada al-awwal", "Jumada al-thani", "Rajab", "Sha'ban",
            "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah"
        ]
        
        let monthName = month >= 1 && month <= 12 ? monthNames[month - 1] : ""
        islamicDate = String(format: "%d %@ %d AH", day, monthName, year)
    }
    
    // MARK: - Qibla Calculation
    
    private func calculateQiblaDirection(from userCoordinate: CLLocationCoordinate2D) {
        // Kaaba coordinates in Mecca
        let kaabaLat = 21.4225
        let kaabaLon = 39.8262
        
        let userLat = userCoordinate.latitude * .pi / 180
        let userLon = userCoordinate.longitude * .pi / 180
        let kaabaLatRad = kaabaLat * .pi / 180
        let kaabaLonRad = kaabaLon * .pi / 180
        
        let dLon = kaabaLonRad - userLon
        
        let y = sin(dLon) * cos(kaabaLatRad)
        let x = cos(userLat) * sin(kaabaLatRad) - sin(userLat) * cos(kaabaLatRad) * cos(dLon)
        
        var bearing = atan2(y, x) * 180 / .pi
        bearing = (bearing + 360).truncatingRemainder(dividingBy: 360)
        
        qiblaDirection = bearing
        print("[Mihrab] Qibla direction calculated: \(Int(bearing))° from true north")
    }
    
    /// Get the relative angle from current heading to Qibla direction
    var qiblaRelativeAngle: Double {
        let angle = qiblaDirection - currentHeading
        // Normalize to -180 to 180 range
        if angle > 180 {
            return angle - 360
        } else if angle < -180 {
            return angle + 360
        }
        return angle
    }
    
    /// Get formatted compass bearing string
    var qiblaBearingString: String {
        let bearing = Int(qiblaDirection)
        let direction: String
        
        switch bearing {
        case 0..<23, 338...360:
            direction = "N"
        case 23..<68:
            direction = "NE"
        case 68..<113:
            direction = "E"
        case 113..<158:
            direction = "SE"
        case 158..<203:
            direction = "S"
        case 203..<248:
            direction = "SW"
        case 248..<293:
            direction = "W"
        case 293..<338:
            direction = "NW"
        default:
            direction = ""
        }
        
        return "\(bearing)°\(direction)"
    }
    
    // MARK: - Reverse Geocoding
    
    private func reverseGeocode(coordinate: CLLocationCoordinate2D) {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        geoCoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            if let error = error {
                print("Geocoding error: \(error.localizedDescription)")
                self?.userLocation = "Location unknown"
                return
            }
            
            if let placemark = placemarks?.first {
                let city = placemark.locality ?? placemark.administrativeArea ?? "Unknown"
                let country = placemark.country ?? ""
                self?.userLocation = [city, country].filter { !$0.isEmpty }.joined(separator: ", ")
            } else {
                self?.userLocation = "Location unknown"
            }
        }
    }
    
    // MARK: - Error Handling
    
    private func handleLocationDenied() {
        isLoading = false
        userLocation = "Location access denied"
        errorMessage = "Please enable location permission in Settings to calculate prayer times accurately."
        
        // Fallback to San Francisco (simulator friendly)
        let defaultCoordinate = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        calculatePrayerTimes(for: defaultCoordinate)
        reverseGeocode(coordinate: defaultCoordinate)
    }
    
    // MARK: - Time Updates
    
    private func startTimeUpdates() {
        if demoModeEnabled {
            return
        }
        // Update every 60 seconds for accurate countdown display
        // This minimal timer has negligible battery impact
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.currentTime = Date()
            self?.calculateNextPrayer()
        }
        
        // Pause location updates when app goes to background to save battery
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }
    
    @objc private func appDidEnterBackground() {
        print("[Mihrab] App moved to background - pausing location updates")
        locationManager.stopUpdatingLocation()
        locationManager.stopUpdatingHeading()
        locationTimeoutTimer?.invalidate()
    }
    
    @objc private func appDidBecomeActive() {
        print("[Mihrab] App returned to foreground - resuming location updates")
        let status = CLLocationManager.authorizationStatus()
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            locationManager.startUpdatingLocation()
            if CLLocationManager.headingAvailable() {
                locationManager.startUpdatingHeading()
            }
        }
    }
    
    // MARK: - Formatting Helpers
    
    func formattedTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    func timeUntilNextPrayer() -> String {
        guard let nextPrayer = nextPrayer else { return "No more prayers today" }
        
        let interval = nextPrayer.time.timeIntervalSince(currentTime)
        let hours = Int(interval) / 3600
        let minutes = (Int(interval) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else if minutes > 0 {
            return "\(minutes)m"
        } else {
            return "Now"
        }
    }
    
    // MARK: - Data Models
    
    struct PrayerTime {
        let name: String
        let time: Date
    }
}

