import SwiftUI
import CoreLocation

struct ParkingView: View {
    @ObservedObject var driver: Driver
    @Binding var receipt: ParkingSession?
    @Binding var tab: DriverTab
    @State private var focus: Area?
    @State private var choosingTime = false
    @State private var confirmEnd = false

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if let center = driver.center {
                        AreaMap(areas: driver.areas, center: focus?.mapCenter ?? center,
                                highlight: focus?.id ?? driver.currentArea?.id, driverCoordinate: center)
                            .id("\(driver.discoveryID)-\(focus?.id.uuidString ?? "")")
                    } else {
                        PP.border.overlay(Button("Find areas near me", action: locate).pill())
                    }
                    Label(driver.currentArea?.name ?? "Your location", systemImage: "location.fill")
                        .font(.caption.bold()).padding(8).background(PP.card).clipShape(Capsule()).padding(12)
                }.frame(height: min(265, geo.size.height * 0.32))
                .overlay(alignment: .bottomTrailing) {
                    Button(action: locate) { Image(systemName: "scope").padding(12).background(PP.card).clipShape(Circle()) }
                        .foregroundColor(PP.brand).padding(12).accessibilityLabel("Find areas near me")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Capsule().fill(PP.border).frame(width: 36, height: 4).frame(maxWidth: .infinity)
                        if let session = driver.active {
                            activeCard(session)
                        } else {
                            nearby
                            booking
                        }
                        if let area = displayedArea, let plan = area.plan {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Rates").font(PP.heading)
                                Text(plan.name).smallLabel()
                                ForEach(plan.rules.indices, id: \.self) { i in
                                    let r = plan.rules[i]
                                    let names = ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
                                    let days = r.days_of_week.compactMap { (1...7).contains($0) ? names[$0-1] : nil }
                                    Text("\(days.count == 7 ? "Daily" : days.joined(separator: ", "))  \(r.start_time)–\(r.end_time)  \(money(r.price_per_hour_cents, plan.currency))/h")
                                }
                                Divider()
                                DetailRow(label: "Free minutes", value: duration(plan.grace_minutes))
                                DetailRow(label: "Minimum charge", value: money(plan.min_charge_cents, plan.currency))
                            }.panel()
                        }
                    }.padding(16)
                }
            }
        }
        .sheet(isPresented: $choosingTime) {
            TimeSheet(area: displayedArea, initial: driver.active?.planned_minutes ?? driver.planned) { minutes in
                choosingTime = false
                if let session = driver.active {
                    Task { await driver.perform {
                        driver.active = try await driver.api.rpc("extend_session", ["p_session_id": session.id.uuidString,
                                                                      "p_planned_minutes": minutes as Any? ?? NSNull()])
                    } }
                } else { driver.planned = minutes }
            }
        }
        .alert("End parking and pay?", isPresented: $confirmEnd) {
            Button("Cancel", role: .cancel) {}
            Button("End and pay") { Task { await driver.perform { try await driver.end(); receipt = driver.receipt } } }
        } message: { Text("The server will calculate your final fee. This payment is simulated.") }
    }

    private var displayedArea: Area? {
        if let session = driver.active { return driver.areas.first { $0.id == session.area_id } }
        return focus ?? driver.currentArea
    }
    private func locate() {
        focus = nil
        Task { await driver.perform { try await driver.discover() } }
    }
    private var nearby: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nearby parking").bold()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(driver.areas.sorted { $0.id == driver.currentArea?.id && $1.id != driver.currentArea?.id }) { area in
                        Button { focus = area } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(area.id == driver.currentArea?.id ? "You are here" : "Nearby",
                                      systemImage: "location.fill").font(.caption.bold()).foregroundColor(PP.brand)
                                Text(area.name).bold().lineLimit(1)
                                if let p = area.plan { Text("\(p.hourly(area.timezone)) / h").smallLabel() }
                            }.padding(12).frame(width: 165, alignment: .leading).background(PP.card).cornerRadius(14)
                        }
                    }
                }
            }
        }
    }

    private var booking: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let area = displayedArea {
                HStack { Text(area.level == 3 ? "Parking area" : "City zone").pill(); Spacer(); Text(area.operator_name).smallLabel() }
                Text(area.name).font(PP.heading)
                if let plan = area.plan {
                    if plan.currentRate(area.timezone) == 0 {
                        Text("Free right now").font(PP.title).foregroundColor(PP.brand)
                    } else {
                        HStack(alignment: .firstTextBaseline) {
                            Text(plan.hourly(area.timezone)).font(PP.title)
                            Text("per hour now").smallLabel()
                        }
                    }
                }
                if let limit = area.max_stay_minutes { Text("Maximum stay \(duration(limit))").smallLabel() }
                if let n = area.available { Text("\(n) spaces available").smallLabel() }
                Divider()
            } else {
                Text(driver.center == nil ? "Find parking at your location" : "No parking area here").font(PP.heading)
            }
            Text("Vehicle").smallLabel()
            if driver.vehicles.isEmpty {
                Button("Add your vehicle") { tab = .vehicles }.buttonStyle(ActionStyle(secondary: true))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { ForEach(driver.vehicles) { v in
                        Button { driver.selected = v.id } label: { Label(v.plate, systemImage: "car.fill").pill(selected: driver.selected == v.id) }
                    } }
                }
            }
            Text("How long").smallLabel()
            Button { choosingTime = true } label: {
                HStack { Label(driver.planned.map(duration) ?? "Until I end it", systemImage: "clock"); Spacer(); Text("Change ›") }.padding(.horizontal, 14)
            }.buttonStyle(ActionStyle(secondary: true))
            if let focus = focus, focus.id != driver.currentArea?.id {
                Button("Return to my location", action: locate).buttonStyle(ActionStyle())
            } else {
                Button { Task { await driver.perform { try await driver.start() } } } label: { Label("Start parking", systemImage: "play.fill") }
                    .buttonStyle(ActionStyle()).disabled(!driver.ready || driver.selected == nil || driver.currentArea?.available == 0)
            }
            Text("You pay when you end, for the exact minutes used. The server keeps the time.").smallLabel().multilineTextAlignment(.center)
        }.panel()
    }

    private func activeCard(_ s: ParkingSession) -> some View {
        TimelineView(.periodic(from: Date(), by: 30)) { tick in
            VStack(alignment: .leading, spacing: 12) {
                HStack { Label("Parked", systemImage: "circle.fill"); Spacer(); Label(s.plate, systemImage: "car.fill") }.font(.caption.bold())
                if let start = instant(s.started_at) {
                    Text(duration(max(0,Int(tick.date.timeIntervalSince(start)/60)))).font(.system(size: 44, weight: .heavy))
                    Text(s.area_name)
                    Divider().background(PP.heroMuted)
                    if let planned = s.planned_minutes {
                        let remaining = max(0, planned - Int(tick.date.timeIntervalSince(start) / 60))
                        Label("\(duration(remaining)) planned left", systemImage: "clock").font(.caption.bold())
                    }
                    if let a = displayedArea, let p = a.plan {
                        Text("Estimated cost so far").font(.caption).foregroundColor(PP.heroMuted)
                        Text(p.estimate(from: start, to: tick.date, zone: a.timezone)).font(PP.title)
                    }
                }
                Button { confirmEnd = true } label: {
                    Label("End parking and pay", systemImage: "stop.circle.fill").font(.headline).frame(maxWidth: .infinity).padding(14)
                        .background(PP.onHero).foregroundColor(Color.black).cornerRadius(14)
                }
                Button("Change my time") { choosingTime = true }.frame(maxWidth: .infinity).padding(8)
            }.foregroundColor(PP.onHero).panel(PP.hero)
        }
    }
}

extension Area {
    var mapCenter: CLLocationCoordinate2D? {
        guard let ring = geometry.coordinates.first?.first else { return nil }
        let points = ring.filter { $0.count >= 2 }
        guard let west = points.map({ $0[0] }).min(), let east = points.map({ $0[0] }).max(),
              let south = points.map({ $0[1] }).min(), let north = points.map({ $0[1] }).max() else { return nil }
        return CLLocationCoordinate2D(latitude: (north + south)/2, longitude: (east + west)/2)
    }
}
