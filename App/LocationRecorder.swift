import CoreLocation
import MopedCore
import SwiftUI

/// CLLocationManagerはメインスレッドで生成する。地図の交換で再生成しない。
@MainActor
final class LocationRecorder: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    enum Request { case follow, record, resume, navigation }

    @Published private(set) var trip: Trip?
    @Published private(set) var liveLines: [TrackLine] = []
    @Published private(set) var current: Fix?
    @Published private(set) var following = false
    @Published private(set) var busy = false
    @Published private(set) var needsSettings = false
    @Published private(set) var reducedAccuracy = false
    @Published private(set) var issue: String?
    @Published private(set) var lastClosed: UUID?
    @Published private(set) var storageFailed = false

    private let manager = CLLocationManager()
    private let journal: Journal
    private var pending: Request?
    private var foreground = false
    private var running = false
    private var navigationConsumer = false
    private var write: Task<Void, Never>?

    init(journal: Journal) {
        self.journal = journal
        super.init()
        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.showsBackgroundLocationIndicator = true
    }

    var recording: Bool { trip?.state == .recording && !storageFailed }

    func sceneChanged(_ phase: ScenePhase) {
        if phase == .active {
            foreground = true
            reconcileAuthorization()
        } else if phase == .background {
            foreground = false
            navigationConsumer = false
            pending = nil
            updateSensor()
        }
    }

    func request(_ request: Request) {
        guard foreground, !busy, !storageFailed else { return }
        if request == .follow, following {
            stopFollowing()
            return
        }
        pending = request
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            reconcileAuthorization()
        }
    }

    func stopNavigationLocation() {
        if pending == .navigation {pending=nil}
        navigationConsumer=false; updateSensor()
    }

    func stopFollowing() {
        following = false
        updateSensor()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        reconcileAuthorization()
    }

    private func reconcileAuthorization() {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            needsSettings = false
            reducedAccuracy = manager.accuracyAuthorization == .reducedAccuracy
            guard foreground, let request = pending else {
                updateSensor()
                return
            }
            pending = nil
            issue = nil
            switch request {
            case .follow:
                following = true
                updateSensor()
            case .navigation:
                navigationConsumer=true; updateSensor()
            case .record, .resume:
                transition(to: .recording)
            }
        case .notDetermined:
            if recording { permissionLost() }
        case .denied, .restricted:
            permissionLost()
        @unknown default:
            permissionLost()
        }
        updateSensor()
    }

    private func permissionLost() {
        needsSettings = true
        navigationConsumer=false
        pending = nil
        current = nil
        following = false
        if trip != nil {
            issue = "位置情報の許可がなくなり、記録が中断しました。"
            if !busy { transition(to: .interrupted) }
        }
        updateSensor()
    }

    private func updateSensor() {
        let allowed = manager.authorizationStatus == .authorizedAlways
            || manager.authorizationStatus == .authorizedWhenInUse
        let shouldRun = allowed && !needsSettings && (recording || (foreground && (following || navigationConsumer)))
        if !shouldRun {
            if running { manager.stopUpdatingLocation() }
            running = false
            manager.allowsBackgroundLocationUpdates = false
            current = nil
            return
        }
        if running && manager.allowsBackgroundLocationUpdates == recording { return }
        if running { manager.stopUpdatingLocation() }
        manager.desiredAccuracy = recording ? kCLLocationAccuracyBest : kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = recording ? 3 : 8
        manager.pausesLocationUpdatesAutomatically = !recording
        manager.allowsBackgroundLocationUpdates = recording
        manager.startUpdatingLocation()
        running = true
    }

    func pause() { transition(to: .paused) }
    func finish() { transition(to: .finished) }

    private func transition(to state: TripState) {
        guard !busy, !storageFailed else { return }
        busy = true
        let starting = trip == nil
        let date = Date()
        let previous = write
        write = Task {
            await previous?.value
            guard !storageFailed else { busy = false; return }
            do {
                let saved: Trip
                if starting {
                    saved = try await journal.start(at: date)
                } else {
                    saved = try await journal.change(to: state, at: date)
                }
                trip = saved.isOpen ? saved : nil
                busy = false
                if saved.isOpen && (needsSettings || (state == .recording && !foreground)) {
                    issue = "測位を開始できず、記録が中断しました。"
                    transition(to: .interrupted)
                    return
                }
                following = state == .recording
                if !saved.isOpen {
                    liveLines = []
                    lastClosed = saved.id
                }
                updateSensor()
            } catch {
                failStorage()
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard running else { return }
        let now = Date()
        let fixes = locations.map {
            Fix(time: $0.timestamp, point: GeoPoint($0.coordinate.latitude, $0.coordinate.longitude),
                accuracy: $0.horizontalAccuracy, altitude: $0.verticalAccuracy >= 0 ? $0.altitude : nil,
                speed: $0.speed >= 0 ? $0.speed : nil)
        }.filter(\.isValid)
        if !recording, let fix = fixes.last, (0...30).contains(now.timeIntervalSince(fix.time)) {
            current = fix
            if !storageFailed && !needsSettings { issue = nil }
        }
        guard !busy, recording, let id = trip?.id, !fixes.isEmpty else { return }
        let background = UIApplication.shared.applicationState == .background
        let previous = write
        write = Task {
            await previous?.value
            guard !storageFailed else { return }
            do {
                let batch = try await journal.record(fixes, for: id, receivedAt: now, background: background)
                trip = batch.trip
                if !needsSettings, let latest = batch.samples.last {
                    if latest.quality != .usable {
                        issue = "測位精度が低いか位置が飛んだため、この点を集計から除外しました。"
                    } else if now.timeIntervalSince(latest.fix.time) <= 30 {
                        current = latest.fix
                        issue = nil
                    }
                }
                TrackLine.append(batch.samples, to: &liveLines)
                if let i = liveLines.indices.last, liveLines[i].points.count > 3000 {
                    liveLines[i].thin()
                }
            } catch {
                failStorage()
            }
        }
    }

    private func failStorage() {
        storageFailed = true
        busy = false
        following = false
        issue = "記録を保存できません。空き容量と日時を確認し、アプリを開き直してください。"
        updateSensor()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard running else { return }
        if (error as? CLError)?.code == .denied {
            permissionLost()
        } else {
            issue = "現在地を取得できません。測位の回復を待っています。"
        }
    }
}
