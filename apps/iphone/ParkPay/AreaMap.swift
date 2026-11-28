import SwiftUI
import MapKit

struct AreaMap: UIViewRepresentable {
    let areas: [Area]
    let center: CLLocationCoordinate2D

    let highlight: UUID?
    let driverCoordinate: CLLocationCoordinate2D

    func makeCoordinator() -> Delegate { Delegate() }
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        let marker = MKPointAnnotation()
        marker.coordinate = driverCoordinate
        marker.title = "Your location"
        map.addAnnotation(marker)
        map.setRegion(MKCoordinateRegion(center: center, latitudinalMeters: 680, longitudinalMeters: 680), animated: false)
        for area in areas where area.level == 3 {
            for component in area.geometry.coordinates {
                let rings = component.map { ring in
                    ring.compactMap { point -> CLLocationCoordinate2D? in
                        guard point.count >= 2 else { return nil }
                        return CLLocationCoordinate2D(latitude: point[1], longitude: point[0])
                    }
                }
                guard let boundary = rings.first, boundary.count >= 3 else { continue }
                let holes = rings.dropFirst().filter { $0.count >= 3 }.map { MKPolygon(coordinates: $0, count: $0.count) }
                let shape = MKPolygon(coordinates: boundary, count: boundary.count, interiorPolygons: holes)
                shape.subtitle = area.id == highlight ? "selected" : nil
                map.addOverlay(shape)
            }
        }
        return map
    }

    // The parent replaces the map when a new discovery result arrives.
    func updateUIView(_ map: MKMapView, context: Context) {}

    final class Delegate: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let marker = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "driver")
            marker.markerTintColor = UIColor(PP.brand)
            marker.glyphImage = UIImage(systemName: "location.fill")
            marker.titleVisibility = .hidden
            marker.canShowCallout = true
            return marker
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polygon = overlay as? MKPolygon else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolygonRenderer(polygon: polygon)
            let selected = polygon.subtitle == "selected"
            let color = selected ? UIColor(PP.brand) : UIColor(red: 47/255, green: 111/255, blue: 222/255, alpha: 1)
            renderer.fillColor = color.withAlphaComponent(selected ? 0.30 : 0.18)
            renderer.strokeColor = color
            renderer.lineWidth = selected ? 3 : 2
            return renderer
        }
    }
}
