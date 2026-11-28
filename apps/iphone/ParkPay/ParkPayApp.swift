import SwiftUI

@main struct ParkPayApp: App {
    var body: some Scene { WindowGroup { DriverView() } }
}

enum DriverTab: String, CaseIterable {
    case park = "Park", history = "History", vehicles = "Vehicles", account = "Account"
    var symbol: String {
        switch self {
        case .park: return "car"
        case .history: return "doc.text"
        case .vehicles: return "car.2"
        case .account: return "person.crop.circle"
        }
    }
}

struct DriverView: View {
    @StateObject private var driver = Driver()
    @State private var tab = DriverTab.park
    @State private var receipt: ParkingSession?

    var body: some View {
        VStack(spacing: 0) {
            if driver.signedIn {
                Group {
                    switch tab {
                    case .park: ParkingView(driver: driver, receipt: $receipt, tab: $tab)
                    case .history: HistoryView(driver: driver, receipt: $receipt)
                    case .vehicles: VehiclesView(driver: driver)
                    case .account: AccountView(driver: driver)
                    }
                }.frame(maxHeight: .infinity)
                HStack(spacing: 0) {
                    ForEach(DriverTab.allCases, id: \.self) { item in
                        Button { tab = item } label: {
                            VStack(spacing: 3) {
                                Image(systemName: item.symbol + (tab == item && item != .account ? ".fill" : ""))
                                    .font(.system(size: 20))
                                Text(item.rawValue).font(.system(size: 11, weight: .bold))
                            }.frame(maxWidth: .infinity).frame(height: 51).contentShape(Rectangle())
                        }.foregroundColor(item == tab ? PP.brand : PP.muted)
                        .accessibilityAddTraits(item == tab ? .isSelected : [])
                    }
                }.background(PP.card.ignoresSafeArea(edges: .bottom)).overlay(Divider(), alignment: .top)
            } else {
                SignInView(driver: driver)
            }
        }
        .foregroundColor(PP.text).font(.system(size: 15)).accentColor(PP.brand)
        .background(PP.bg.ignoresSafeArea()).buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if driver.busy { ProgressView().padding(8).background(PP.card).clipShape(Circle()).padding(8) }
        }
        .disabled(driver.busy)
        .onChange(of: driver.signedIn) { _ in tab = .park; receipt = nil }
        .fullScreenCover(item: $receipt) { ReceiptView(session: $0) }
        .alert("ParkPay", isPresented: Binding(get: { driver.message != nil }, set: { if !$0 { driver.message = nil } })) {
            Button("OK") { driver.message = nil }
        } message: { Text(driver.message ?? "") }
    }
}

struct SignInView: View {
    @ObservedObject var driver: Driver
    @State private var email = ""
    @State private var password = ""
    @State private var name = ""
    @State private var creating = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        Text("P").font(.system(size: 42, weight: .black)).foregroundColor(PP.onBrand)
                            .frame(width: 76, height: 76).background(PP.brand).cornerRadius(23)
                        VStack(spacing: 4) {
                            Text(creating ? "Create your account" : "Welcome back").font(PP.title)
                            Text("Park, pay for exactly the time you used, and go. No meters, no coins.")
                                .foregroundColor(PP.muted).multilineTextAlignment(.center)
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        if creating {
                            Text("Your name").smallLabel()
                            TextField("Alex Morgan", text: $name).textContentType(.name).field()
                        }
                        Text("Email").smallLabel()
                        TextField("Email", text: $email, prompt: Text(verbatim: "you@example.com").foregroundColor(Color(uiColor: .placeholderText))).textContentType(.username)
                            .keyboardType(.emailAddress).textInputAutocapitalization(.never).disableAutocorrection(true).field()
                        Text("Password").smallLabel()
                        SecureField("At least 6 characters", text: $password)
                            .textContentType(creating ? .newPassword : .password).field()
                        Button(creating ? "Create account" : "Sign in") {
                            Task { await driver.perform {
                                guard !email.isEmpty, !password.isEmpty else { throw AppError("Enter your email and password.") }
                                if creating {
                                    try await driver.api.signup(email: address, password: password, name: name)
                                    creating = false
                                    driver.message = "Check your email to confirm your account."
                                } else {
                                    try await driver.signIn(address, password)
                                    try await driver.discover()
                                }
                            } }
                        }.buttonStyle(ActionStyle())
                        if !creating {
                            Button("Forgot password?") {
                                Task { await driver.perform {
                                    guard !address.isEmpty else { throw AppError("Enter your email first.") }
                                    try await driver.api.resetPassword(email: address)
                                    driver.message = "Check your email for a password reset link."
                                } }
                            }.frame(maxWidth: .infinity).frame(minHeight: 42)
                        }
                        Button(creating ? "I already have an account" : "Create an account") { creating.toggle() }
                            .frame(maxWidth: .infinity).frame(minHeight: 44)
                    }.panel()
                    Text("Test version. Payments are simulated: no money moves.").font(.caption).foregroundColor(PP.muted)
                }.padding(24).frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }
    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
}
