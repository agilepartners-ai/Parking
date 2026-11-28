# ParkPay for iPhone

This SwiftUI driver app runs on iOS 15 or later. It uses MapKit for area boundaries, Core Location for a foreground GPS fix, and URLSession for Supabase Auth and PostgREST. The Xcode project has no package dependencies.

## Run in Xcode

1. Use a test Supabase project with the migrations from this checkout applied. For the Toronto walkthrough, load the repository seed. Use a confirmed email/password account with at least one vehicle. Use the Vehicles tab to register a plate. See the [backend setup guide](../../docs/SETUP-AND-TESTING.md).
2. From the repository root, run the following commands.

   ```sh
   cd apps/iphone
   cp Local.xcconfig.example Local.xcconfig
   ```

3. Edit the ignored `Local.xcconfig`. Set `SUPABASE_HOST` to the hostname from the project URL, such as `abc123.supabase.co`. Set `SUPABASE_PUBLIC_KEY` to the project’s publishable or legacy anon key. These values are embedded in the app. Keep service-role and database credentials on the server.
4. Open `ParkPay.xcodeproj`, choose the **ParkPay** scheme and an iPhone simulator, then press **Run**. For a physical phone, select your development team in **Signing & Capabilities** and use a bundle identifier available to that team.

For a command-line simulator build, run this from `apps/iphone`.

```sh
xcodebuild -project ParkPay.xcodeproj -scheme ParkPay -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO build
```

## Check a parking session

1. Sign in and select a plate. The account's default vehicle is preselected. Sign-in tokens live in memory, so relaunching requires signing in again. The server keeps an active parking session across launches.
2. In Simulator, choose **Features → Location → Custom Location** and enter latitude **43.6526**, longitude **−79.3832** inside the seeded City Hall Lot. Allow precise location while using the app. Tap the map’s location button to refresh. Check the map boundaries and the list of published areas within 4 km.
3. Choose a planned duration under **How long** and tap **Start parking**. Verify the plate and area on the dark **Parked** card. The app takes a fresh fix for this action. The server checks the vehicle, geofence, capacity and rate plan.
4. Tap **End parking and pay** and confirm. The receipt displays the duration, receipt number and currency amount returned by the server. Ending works without GPS access. A fee of zero is valid during a grace period. To verify a positive charge, park beyond the configured grace period.
5. Open **History** and tap the completed session to reopen its receipt. Verify the receipt persists and the session is closed. On the test backend, match the receipt to the parking session and verify the associated payment uses provider `mock`.

The Park screen uses `list_areas` and `detect_area` for discovery and location matching. The duration sheet uses published rates for estimates. The final amount comes from `end_session`. Start retries reuse the request key for the same vehicle. After an ambiguous start or end response, the app reads back session state. The v0.3.0 end-session transaction calculates the fee and records the simulated payment.
