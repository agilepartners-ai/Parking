import SwiftUI

struct DetailRow: View {
    let label, value: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundColor(PP.muted)
            Spacer()
            Text(value).bold().multilineTextAlignment(.trailing)
        }
    }
}

struct TimeSheet: View {
    let area: Area?
    let save: (Int?) -> Void
    @State private var minutes: Int
    private var limit: Int { min(1440, area?.max_stay_minutes ?? 1440) }
    init(area: Area?, initial: Int?, save: @escaping (Int?) -> Void) {
        self.area = area
        self.save = save
        _minutes = State(initialValue: min(initial ?? 60, area?.max_stay_minutes ?? 1440))
    }
    private func clamp(_ n: Int) -> Int { min(limit, max(5, n)) }
    var body: some View {
        VStack(spacing: 16) {
            Text("How long will you park?").font(PP.heading)
            Text("You only pay for the time you actually use.").smallLabel()
            HStack {
                Picker("Hours", selection: Binding(get: { minutes / 60 }, set: { minutes = clamp($0 * 60 + minutes % 60) })) {
                    ForEach(0...(limit/60), id: \.self) { Text(String($0)).tag($0) }
                }.pickerStyle(.wheel).frame(width: 90).clipped()
                Text("hr")
                Picker("Minutes", selection: Binding(get: { minutes % 60 }, set: { minutes = clamp(minutes / 60 * 60 + $0) })) {
                    ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                }.pickerStyle(.wheel).frame(width: 90).clipped()
                Text("min")
            }.frame(height: 140).clipped()
            HStack { ForEach([30,60,120,240].filter { $0 <= limit }, id: \.self) { n in
                Button(n < 60 ? "30 min" : "\(n / 60) h") { minutes = n }.pill(selected: n == minutes)
            } }
            let now = Date()
            let end = now.addingTimeInterval(Double(minutes * 60))
            HStack {
                VStack(alignment: .leading) { Text("Until about").smallLabel(); Text(end, style: .time).bold() }
                Spacer()
                if let a = area, let p = a.plan {
                    VStack(alignment: .trailing) {
                        Text("Estimated cost").smallLabel()
                        Text(p.estimate(from: now, to: end, zone: a.timezone)).bold()
                    }
                }
            }.padding(12).background(PP.soft).cornerRadius(14)
            Text("Maximum stay \(duration(limit))").smallLabel()
            Button("Set time") { save(minutes) }.buttonStyle(ActionStyle())
            Button("Park until I end it") { save(nil) }.padding(8)
        }.padding(.horizontal, 16).padding(.top, 36).padding(.bottom, 16)
            .foregroundColor(PP.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(PP.card.ignoresSafeArea()).compactSheet()
    }
}
private extension View {
    @ViewBuilder func compactSheet() -> some View {
        if #available(iOS 16, *) { presentationDetents([.height(520), .large]).presentationDragIndicator(.visible) } else { self }
    }
}

struct HistoryView: View {
    @ObservedObject var driver: Driver
    @Binding var receipt: ParkingSession?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("History").font(PP.title)
                Text("\(driver.history.filter { $0.status != "active" }.count) finished · Test payments").smallLabel()
                if driver.history.isEmpty { Text("Your parking sessions will appear here.").panel() }
                ForEach(driver.history) { s in
                    Button { if s.status != "active" { receipt = s } } label: {
                        HStack {
                            Image(systemName: s.status == "active" ? "clock.fill" : "checkmark.circle")
                                .foregroundColor(PP.brand).padding(10).background(PP.soft).cornerRadius(12)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(s.area_name).bold()
                                Text([instant(s.started_at)?.formatted(.dateTime.month().day()), s.plate, s.duration_minutes.map(duration)]
                                    .compactMap { $0 }.joined(separator: " · ")).smallLabel()
                            }
                            Spacer()
                            if s.status == "active" { Text("Active").pill() } else { Text(s.formattedFee ?? "—").bold() }
                        }
                    }.panel()
                }
                Text("Pull down to refresh").smallLabel().frame(maxWidth: .infinity)
            }.padding(16)
        }.refreshable { await driver.perform { try await driver.reload() } }
        .task { await driver.perform { try await driver.reload() } }
    }
}

struct ReceiptView: View {
    let session: ParkingSession
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false
    var body: some View {
        VStack(spacing: 0) {
            HStack { Button { dismiss() } label: { Image(systemName: "arrow.left").padding(12) }.accessibilityLabel("Back")
                Text("Receipt").font(.headline); Spacer()
            }.padding(.horizontal, 8).background(PP.card)
            ScrollView {
                VStack(spacing: 12) {
                    VStack(spacing: 16) {
                        Image(systemName: "checkmark.circle.fill").font(.title).foregroundColor(PP.brand).padding(16).background(PP.soft).cornerRadius(18)
                        Text("Paid (test payment)").pill()
                        Text(session.formattedFee ?? "—").font(.system(size: 44, weight: .heavy))
                        Text(session.receipt_no ?? "").smallLabel()
                    }.padding(8).frame(maxWidth: .infinity).panel()
                    VStack(spacing: 14) {
                        DetailRow(label: "Parking area", value: session.area_name)
                        DetailRow(label: "Vehicle", value: session.plate)
                        Divider()
                        if let start = instant(session.started_at) { DetailRow(label: "Started", value: start.formatted()) }
                        if let end = instant(session.ended_at) { DetailRow(label: "Ended", value: end.formatted()) }
                        if let mins = session.duration_minutes { DetailRow(label: "Time parked", value: duration(mins)) }
                        Divider()
                        DetailRow(label: "Total", value: session.formattedFee ?? "—")
                    }.panel()
                    Text("The server calculated this fee from the time it recorded, using the area’s published rates. No money moved.").smallLabel().multilineTextAlignment(.center)
                    Button { sharing = true } label: { Label("Share receipt", systemImage: "square.and.arrow.up") }.buttonStyle(ActionStyle(secondary: true))
                }.padding(16)
            }
        }.foregroundColor(PP.text).background(PP.bg.ignoresSafeArea())
        .sheet(isPresented: $sharing) { ShareReceipt(text: [session.receipt_no, session.area_name, session.plate, session.formattedFee, "Simulated payment"].compactMap { $0 }.joined(separator: "\n")) }
    }
}
private struct ShareReceipt: UIViewControllerRepresentable {
    let text: String
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [text], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct VehiclesView: View {
    @ObservedObject var driver: Driver
    @State private var plate = ""
    @State private var region = "ON"
    @State private var make = ""
    @State private var model = ""
    @State private var colour = ""
    @State private var size = "standard"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Vehicles").font(PP.title)
                Text("The plates you park with").smallLabel()
                ForEach(driver.vehicles) { v in
                    HStack {
                        Image(systemName: "car.fill").foregroundColor(PP.brand).padding(12).background(PP.soft).cornerRadius(12)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(v.plate).font(.system(.headline, design: .monospaced)).tracking(1.5)
                                .padding(5).overlay(RoundedRectangle(cornerRadius: 5).stroke(PP.text, lineWidth: 1.5))
                            Text(v.nickname ?? [v.make, v.model].compactMap { $0 }.joined(separator: " ")).smallLabel()
                        }
                        Spacer()
                        Button(v.id == driver.selected ? "Selected" : "Select") { driver.selected = v.id }.pill(selected: v.id == driver.selected)
                    }.panel()
                }
                Text("Add a vehicle").font(PP.heading).padding(.top, 8)
                VStack(alignment: .leading, spacing: 12) {
                    HStack { input("Licence plate","ABCD 123",$plate); input("Region","ON",$region).frame(width: 88) }
                    HStack { input("Make","Toyota",$make); input("Model","Corolla",$model) }
                    Text("Colour").smallLabel()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 68))]) {
                        ForEach(["White","Black","Silver","Grey","Blue","Red","Green","Other"], id: \.self) { c in
                            Button(c) { colour = c }.pill(selected: colour == c)
                        }
                    }
                    Text("Size").smallLabel()
                    HStack {
                        ForEach(["compact","standard","large"], id: \.self) { s in
                            Button { size = s } label: {
                                VStack { Image(systemName: "car"); Text(s.capitalized) }.frame(maxWidth: .infinity).padding(.vertical, 10)
                            }.background(size == s ? PP.soft : PP.bg).cornerRadius(12)
                        }
                    }
                    Button("Add vehicle") { Task { await driver.perform {
                        var fields: [String: Any] = ["plate": plate.uppercased().filter { $0.isLetter || $0.isNumber },
                            "plate_country":"CA", "size_class":size, "is_default":driver.vehicles.isEmpty]
                        for (key,value) in [("make",make),("model",model),("colour",colour),("plate_region",region.uppercased())] where !value.isEmpty { fields[key] = value }
                        try await driver.api.addVehicle(fields)
                        plate = ""; make = ""; model = ""; colour = ""
                        try await driver.reload()
                    } } }.buttonStyle(ActionStyle()).disabled(plate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.panel()
            }.padding(16)
        }
    }
    private func input(_ label: String, _ hint: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading) { Text(label).smallLabel(); TextField(hint, text: value).field() }
    }
}

struct AccountView: View {
    @ObservedObject var driver: Driver
    @State private var name = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Account").font(PP.title)
                if let p = driver.profile {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(String(p.full_name.prefix(1)).uppercased()).font(PP.heading).foregroundColor(PP.brand)
                                .frame(width: 48, height: 48).background(PP.soft).clipShape(Circle())
                            VStack(alignment: .leading) { Text(p.full_name).bold(); Text(p.email ?? "").smallLabel() }
                            Spacer(); Text(p.role.capitalized).pill()
                        }
                        Divider(); Text("Name").smallLabel()
                        TextField("Your name",text: $name).field()
                        Button("Save name") { Task { await driver.perform {
                            let _: Int? = try await driver.api.rpc("update_profile", ["p_full_name": name])
                            try await driver.reload()
                        } } }.buttonStyle(ActionStyle(secondary: true)).disabled(name == p.full_name || name.isEmpty)
                    }.panel().onAppear { name = p.full_name }
                    HStack { Image(systemName: "checkmark.shield.fill").foregroundColor(PP.brand)
                        Text("Your role: \(p.role.capitalized)").bold()
                    }.panel()
                }
                Button("Refresh account and session") { Task { await driver.perform { try await driver.reload() } } }.buttonStyle(ActionStyle(secondary: true))
                Button { driver.signOut() } label: { Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right") }.buttonStyle(ActionStyle(secondary: true))
            }.padding(16)
        }
    }
}
