//
//  PlaceRouteView.swift
//  LetGoRunPet
//
//  路线页：App 内用 MKMapView + MKDirections 预览路线，
//  真正的逐向导航交给 Apple 地图（不重复造轮子，也不需要 API key）。
//
//  这里刻意不用 iOS 17 的 Map(position:)/MapPolyline，
//  而是用 UIKit 的 MKMapView，Xcode 14 / iOS 16 都能编译。
//

import SwiftUI
import Foundation
import MapKit
import CoreLocation
import UIKit

// MARK: - 交通方式

enum MapRouteMode: String, CaseIterable, Identifiable {
    case walking
    case transit
    case driving

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walking: return L10n.string("步行")
        case .transit: return L10n.string("公共交通")
        case .driving: return L10n.string("驾车")
        }
    }

    var symbolName: String {
        switch self {
        case .walking: return "figure.walk"
        case .transit: return "tram.fill"
        case .driving: return "car.fill"
        }
    }

    var transportType: MKDirectionsTransportType {
        switch self {
        case .walking: return .walking
        case .transit: return .transit
        case .driving: return .automobile
        }
    }

    var launchDirectionsMode: String {
        switch self {
        case .walking: return MKLaunchOptionsDirectionsModeWalking
        case .transit: return MKLaunchOptionsDirectionsModeTransit
        case .driving: return MKLaunchOptionsDirectionsModeDriving
        }
    }
}

// MARK: - 路线页

struct PlaceRouteView: View {
    @Environment(\.dismiss) private var dismiss

    let destination: MapPlace
    /// 搜尋中心當後備起點（在香港範圍內）。定位還沒回來時不要拿模擬器的 Cupertino 當起點。
    let fallbackOrigin: CLLocationCoordinate2D?
    @ObservedObject var locationService: LocationService

    private static func isInsideHongKong(_ coordinate: CLLocationCoordinate2D) -> Bool {
        coordinate.latitude >= 22.12 && coordinate.latitude <= 22.60
            && coordinate.longitude >= 113.80 && coordinate.longitude <= 114.52
    }

    /// 優先用「現在」的定位；沒有、或不在香港，就退回搜尋中心。
    private var origin: CLLocationCoordinate2D? {
        if let coordinate = locationService.coordinate, Self.isInsideHongKong(coordinate) {
            return coordinate
        }
        return fallbackOrigin
    }

    @State private var mode: MapRouteMode = .walking
    @State private var route: MKRoute?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showAllSteps = false
    @State private var directions: MKDirections?
    @State private var routeRequestID = UUID()

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height

            Group {
                if landscape {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            compactHeader
                            routeMap
                        }

                        Rectangle()
                            .fill(Color.themeBorder.opacity(0.25))
                            .frame(width: 1)

                        summaryPanel(showModePicker: true)
                            .frame(width: min(360, max(300, geo.size.width * 0.40)))
                    }
                } else {
                    VStack(spacing: 0) {
                        header
                        modePicker
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
                        routeMap
                        summaryPanel(showModePicker: false)
                            .frame(maxHeight: 300)
                    }
                }
            }
            .background(Color.themeBg)
        }
        .background(Color.themeBg)
        .onAppear {
            calculateRoute()
        }
        .onChange(of: mode) { _ in
            calculateRoute()
        }
        // 定位晚回來時重算一次（只在還沒有路線時），避免一直用錯的起點。
        .onReceive(locationService.$coordinate) { _ in
            if route == nil {
                calculateRoute()
            }
        }
        .onDisappear {
            directions?.cancel()
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 10) {
            closeButton

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("路线"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                Text(destination.name)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var compactHeader: some View {
        HStack(spacing: 10) {
            closeButton

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("路线"))
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                Text(destination.name)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color.themeText)
                .frame(width: 32, height: 32)
                .background(Color.themeCard)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 地图

    private var routeMap: some View {
        RouteMapRepresentable(origin: origin,
                              destination: destination.coordinate,
                              destinationName: destination.name,
                              route: route)
            .frame(minHeight: 160, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
    }

    // MARK: - 右 / 下摘要

    private func summaryPanel(showModePicker: Bool) -> some View {
        VStack(spacing: 10) {
            if showModePicker {
                modePicker
            }

            ScrollView(showsIndicators: false) {
                summaryContent
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            actionButtons
        }
        .padding(14)
        .background(Color.themeBg)
    }

    private var modePicker: some View {
        HStack(spacing: 3) {
            ForEach(MapRouteMode.allCases) { item in
                let selected = mode == item

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        mode = item
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: item.symbolName)
                            .font(.system(size: 10, weight: .bold))
                        Text(item.title)
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundColor(selected ? Color.themeCard : Color.themeText.opacity(0.65))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(selected ? Color.themeGreen : Color.clear)
                    .cornerRadius(9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.themeCard)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var summaryContent: some View {
        if isLoading {
            HStack(spacing: 8) {
                ProgressView()
                Text(L10n.string("正在计算路线…"))
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
            }
            .padding(.vertical, 10)

        } else if let errorMessage = errorMessage {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Color.themeYellow)
                    Text(L10n.string("没有找到这条路线"))
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText)
                }

                Text(errorMessage)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)

                Button(L10n.string("重试")) {
                    calculateRoute()
                }
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeGreen)
                .buttonStyle(.plain)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.themeCard)
            .cornerRadius(12)

        } else if let route = route {
            VStack(alignment: .leading, spacing: 10) {
                routeSummary(route)
                routeSteps(route)
            }

        } else {
            Text(L10n.string("选择交通方式，查看路线。"))
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.55))
                .padding(.vertical, 8)
        }
    }

    private func routeSummary(_ route: MKRoute) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(MapFormat.travelTime(route.expectedTravelTime))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundColor(Color.themeText)

                Text("·")
                    .font(.headline)
                    .foregroundColor(Color.themeText.opacity(0.3))

                Text(MapFormat.distance(route.distance))
                    .font(.system(.headline, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText.opacity(0.7))

                Spacer(minLength: 0)
            }

            if !route.name.isEmpty {
                Text(route.name)
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.5))
                    .lineLimit(2)
            }
        }
    }

    @ViewBuilder
    private func routeSteps(_ route: MKRoute) -> some View {
        let steps = route.steps.filter {
            !$0.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let visibleSteps = showAllSteps ? steps : Array(steps.prefix(3))

        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text(L10n.string("路线步骤"))
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText.opacity(0.45))

                ForEach(visibleSteps.indices, id: \.self) { index in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Color.themeCard)
                            .frame(width: 18, height: 18)
                            .background(Color.themeGreen)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(visibleSteps[index].instructions)
                                .font(.system(.caption, design: .rounded))
                                .foregroundColor(Color.themeText.opacity(0.8))
                                .fixedSize(horizontal: false, vertical: true)

                            if visibleSteps[index].distance > 0 {
                                Text(MapFormat.distance(visibleSteps[index].distance))
                                    .font(.system(size: 9, design: .rounded))
                                    .foregroundColor(Color.themeText.opacity(0.4))
                            }
                        }

                        Spacer(minLength: 0)
                    }
                }

                if steps.count > 3 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllSteps.toggle()
                        }
                    } label: {
                        Text(showAllSteps ? L10n.string("收起步骤") : L10n.format("查看全部 %@ 步", "\(steps.count)"))
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .foregroundColor(Color.themeGreen)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 8) {
            Button {
                openInAppleMaps()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "map.fill")
                    Text(L10n.string("在 Apple 地图开始导航"))
                }
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeCard)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.themeGreen)
                .cornerRadius(12)
            }
            .buttonStyle(.plain)

            if route != nil {
                Button {
                    calculateRoute()
                } label: {
                    Text(L10n.string("重新计算"))
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeText.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 计算 / 跳转

    private func calculateRoute() {
        guard let origin = origin else {
            route = nil
            isLoading = false
            errorMessage = L10n.string("没有起点。请先开启定位，或直接在 Apple 地图里规划路线。")
            return
        }

        directions?.cancel()
        isLoading = true
        errorMessage = nil
        route = nil
        showAllSteps = false

        let requestID = UUID()
        routeRequestID = requestID

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        request.transportType = mode.transportType
        request.requestsAlternateRoutes = false

        let newDirections = MKDirections(request: request)
        directions = newDirections

        newDirections.calculate { response, error in
            DispatchQueue.main.async {
                guard self.routeRequestID == requestID else { return }
                self.isLoading = false

                if let route = response?.routes.first {
                    self.route = route
                    self.errorMessage = nil
                } else {
                    self.route = nil
                    if let error = error {
                        self.errorMessage = L10n.format("%@\n可以试试其他交通方式，或到 Apple 地图查看。", "\(error.localizedDescription)")
                    } else {
                        self.errorMessage = L10n.string("这个交通方式暂时没有可用路线。可以试试步行或驾车。")
                    }
                }
            }
        }
    }

    private func openInAppleMaps() {
        let destinationItem = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        destinationItem.name = destination.name

        let launchOptions: [String: Any] = [
            MKLaunchOptionsDirectionsModeKey: mode.launchDirectionsMode
        ]

        if let origin = origin {
            let sourceItem = MKMapItem(placemark: MKPlacemark(coordinate: origin))
            sourceItem.name = L10n.string("起点")
            _ = MKMapItem.openMaps(with: [sourceItem, destinationItem],
                                   launchOptions: launchOptions)
        } else {
            _ = destinationItem.openInMaps(launchOptions: launchOptions)
        }
    }
}

// MARK: - MKMapView 包装

struct RouteMapRepresentable: UIViewRepresentable {
    let origin: CLLocationCoordinate2D?
    let destination: CLLocationCoordinate2D
    let destinationName: String
    let route: MKRoute?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsCompass = true
        mapView.showsScale = true
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let currentRouteID = route.map { ObjectIdentifier($0) }
        let lastRouteID = context.coordinator.lastRoute.map { ObjectIdentifier($0) }
        let routeChanged = currentRouteID != lastRouteID

        if !routeChanged && context.coordinator.hasDrawn {
            return
        }

        mapView.removeAnnotations(mapView.annotations)
        mapView.removeOverlays(mapView.overlays)

        if let origin = origin {
            let start = RoutePointAnnotation()
            start.coordinate = origin
            start.title = L10n.string("起点")
            start.isOrigin = true
            mapView.addAnnotation(start)
        }

        let end = RoutePointAnnotation()
        end.coordinate = destination
        end.title = destinationName
        end.isOrigin = false
        mapView.addAnnotation(end)

        if let route = route {
            mapView.addOverlay(route.polyline)
            mapView.setVisibleMapRect(
                route.polyline.boundingMapRect,
                edgePadding: UIEdgeInsets(top: 40, left: 40, bottom: 40, right: 40),
                animated: false
            )
        } else if mapView.annotations.count > 1 {
            mapView.showAnnotations(mapView.annotations, animated: false)
        } else {
            mapView.setRegion(
                MKCoordinateRegion(center: destination,
                                   latitudinalMeters: 1200,
                                   longitudinalMeters: 1200),
                animated: false
            )
        }

        context.coordinator.lastRoute = route
        context.coordinator.hasDrawn = true
    }

    final class RoutePointAnnotation: MKPointAnnotation {
        var isOrigin = false
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastRoute: MKRoute?
        var hasDrawn = false

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? MKPolyline else {
                return MKOverlayRenderer(overlay: overlay)
            }

            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = UIColor(Color.themeGreen)
            renderer.lineWidth = 6
            renderer.lineCap = .round
            renderer.lineJoin = .round
            return renderer
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard !(annotation is MKUserLocation) else { return nil }

            let identifier = "route-pin"
            var view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView

            if view == nil {
                view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
                view?.canShowCallout = true
            } else {
                view?.annotation = annotation
            }

            if let point = annotation as? RoutePointAnnotation {
                view?.markerTintColor = point.isOrigin
                    ? UIColor.systemBlue
                    : UIColor(Color.themeGreen)
                view?.glyphImage = UIImage(systemName: point.isOrigin ? "figure.walk" : "mappin")
            }

            return view
        }
    }
}
