//
//  LocationManager.swift
//  LetGoRunPet
//
//  定位管理：封装 CLLocationManager，MapView 用 @StateObject 持有。
//

import Foundation
import CoreLocation

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {

    private let manager = CLLocationManager()

    /// 最新定位坐标（nil = 还没拿到，MapView 用香港坐标兜底）
    @Published var coordinate: CLLocationCoordinate2D?

    /// 当前授权状态
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// 请求定位权限（首次调用弹系统授权框）
    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    /// 开始持续定位（授权成功后由代理自动调一次，这里也开放手动调用）
    func startUpdating() {
        manager.startUpdatingLocation()
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        case .denied, .restricted:
            break   // 拒绝定位：地图保留香港默认中心，不弹错
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        DispatchQueue.main.async {
            self.coordinate = latest.coordinate
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 定位失败静默降级：不打扰用户，地图保持默认坐标
    }
}
