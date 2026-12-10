# StepLore

StepLore is a native Flutter app for Android and iOS. Sign in to open Explore, record a foreground walk, and review its route, distance, and active time. Profile brings confirmed exploration, titles, featured badges, and expeditions into an explorer journal.

## Run the app

Use Flutter 3.41.9 or a compatible stable release with Dart 3.11.5 or later. Android development requires the Android SDK and JDK 21 or a compatible newer JDK. iOS development requires macOS and Xcode. With Flutter's Swift Package Manager integration, prefix iOS run and build commands with `BYPASS_PERMISSION_LOCATION_ALWAYS=1` to compile the location plugin with foreground permissions only.

1. Run `flutter pub get` in the project root.
2. Copy `.env.example` to `.env`. Set `SUPABASE_URL` to your HTTPS Supabase project URL and `SUPABASE_PUBLISHABLE_KEY` to its public `sb_publishable_…` key. Dart defines are compiled into the app. Keep secret and service-role keys out of this file.
3. Enable email/password auth in that Supabase project and prepare a confirmed test account. This flow uses a password directly and requires no callback URL. Keep email confirmation enabled.
4. Connect a phone or start an emulator, run `flutter devices`, then run `flutter run -d <device-id> --dart-define-from-file=.env`. Restart the build after changing configuration.

To inspect the startup state without credentials, run `flutter run`. The app displays setup instructions and the game tabs stay protected.

## Test Explore on a phone

The default basemap is [OpenFreeMap Liberty](https://openfreemap.org/quick_start/). Set `MAP_STYLE_URL` in `.env` to use another licensed HTTPS MapLibre style and keep its source attribution. Tile access needs a connection.

1. Sign in with a new test account and tap the location icon. Grant precise location. Verify that the map centers on the location marker and reveals a starter cluster without increasing the confirmed walking count or distance.
2. Tap **Start walk** and walk across several H3 cells. Watch the distance and route update. Teal cells are pending. The translucent fog appears at neighborhood zoom levels, with roads and labels visible. Stand still to check that ordinary GPS jitter leaves progress stable.
3. Pause, move, and resume. Verify that distance stays flat while paused and the route has no connecting line across the interruption. Try switching tabs or locking the phone while recording. Return to Explore and resume explicitly.
4. Close and reopen the app during a walk. Sign in again if needed and verify that Explore recovers the walk as paused. Stop to inspect the summary. **Discard walk** removes the locally saved route and allows a fresh walk.
5. Finish a second walk offline. Reopen the app before reconnecting and check that the walk is still pending. Reconnect and wait for automatic sync or tap **Retry sync**. Check the confirmed summary and verify that restarting or retrying preserves the same totals.
6. Walk the same route again to verify that distance can increase without counting previously visited cells again. Sign in with a second account to verify that its map and totals are independent.
7. In a debug build, tap **Simulate walk (debug)** from an empty walk screen. The fixture draws only a local route. End the simulated walk and verify that exploration counts and distance remain unchanged.

The app keeps one unfinished or finished walk per account on each device. It saves timestamped GPS samples locally until server confirmation or discard. The Edge Function validates the samples in memory and stores only the activity aggregates, a submission digest, and private H3 cell IDs. A walk is capped at two active hours and 3,000 samples. Submissions have a 256 KiB body limit, use fixes from the past seven days, and are limited to 30 new activities per hour per account. GPS validation cannot prove a walk was genuine. Foreground tracking pauses on interruption. Offline tile availability depends on the map provider and device cache.

The local percentage is geographic coverage based on the fixed radius-10 H3 neighborhood assigned at initialization. Its denominator is the number of cells in that stored region, including terrain that may be inaccessible. The starter reveal is radius 1. Starter cells count toward walking totals only after a validated visit. Wider zoom levels omit the detailed fog.

## Database setup and migration order

Use a disposable local **Supabase** database for review. Supabase supplies the `auth.users` table, `auth.uid()` helper, and API roles. Flutter does not run migrations.

1. Apply `supabase/migrations/20261210000100_foundation.sql` first. It creates the six tables, constraints, indexes, grants and row-level policies in one transaction.
2. Apply `supabase/migrations/20261210000200_exploration.sql`. It adds the private, versioned region, area and receipt fields, protected write functions, and owner totals.
3. Apply `supabase/migrations/20261210000300_player_profile.sql`. It extends profiles, adds the title catalog and badge selections, defines the journal and privacy RPCs, and adds validated active duration to new walks.
4. Serve the `exploration` and `delete-account` Edge Functions in your test Supabase environment. Both validate bearer tokens with Supabase Auth. Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and the server-only `SUPABASE_SERVICE_ROLE_KEY`. The optional server setting `EXPLORATION_RESOLUTION` accepts 9 through 13 and defaults to 11. It affects future starter regions. Existing accounts retain their stored resolution.
5. Run the SQL test scripts against the disposable database. Fixture data rolls back.

For the standard local CLI database, run these commands from the project root with PostgreSQL's `psql` installed. Use the local database URL printed by `supabase status` if it differs.

```sh
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/migrations/20261210000100_foundation.sql
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/tests/foundation.sql
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/migrations/20261210000200_exploration.sql
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/tests/exploration.sql
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/migrations/20261210000300_player_profile.sql
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f supabase/tests/profile.sql
supabase functions serve
```

For hosted testing, apply the ordered migrations and deploy both functions to the test project after database and deployment approval. Use that project's public settings in `.env`. The app currently requires an HTTPS Supabase URL, so the default HTTP address of the local CLI stack cannot be used directly by Flutter. PostgreSQL applies owner-only access to activity tables. Accepted friends can read only the portions of the sanitized profile RPC that the owner opts into sharing. Existing Phase 2 walk files can still be viewed or discarded locally. Only walks started under Phase 3 have a replayable validation trace.

## Test Profile

1. Sign in with a disposable confirmed account. Open Profile, check the default avatar and Novice title, and edit the avatar, name, username, and biography. Try a taken username. Open Settings or Edit profile, make a change, and press Back to check the discard prompt. Sign in again on a second device to check saved identity and preferences.
2. Initialize a region in Explore and confirm that the starter reveal leaves the confirmed title count at zero. Record a validated walk, then check distance, area, local coverage, the calendar, and the session summary. Reach ten confirmed cells and equip Scout, then switch back to Novice. Use more than twenty accepted activities to check Load more.
3. With earned rows provided by the test environment, feature three badges. Try a fourth and remove a selection. The native project currently has a badge ownership schema and a placeholder Badges tab. The Profile journal uses the existing data if it is present.
4. Check light, dark, and system appearance, reduced motion, and kilometres/miles. The calendar covers 84 days ending today in UTC and assigns sessions to the UTC completion date. The weekly discovery count uses confirmation timestamps and a Monday UTC start. Legacy sessions without validated active time display unavailable duration.
5. Verify privacy using two test accounts and an accepted friendship seeded in the database. Call `friend_player_profile` as the second user and check that a private profile returns null. Enable friends-only visibility and toggle each category individually. Check that the response excludes location identifiers and that direct activity reads stay owner-only.
6. Check account email and password changes with Supabase Auth email delivery enabled. Export personal data and verify the JSON. Use a disposable account to test account deletion with a wrong password and then the correct password and the `DELETE` confirmation. Check sign-out, local cache cleanup, and that the account and its database rows are gone.

## Checks

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
deno check supabase/functions/exploration/index.ts supabase/functions/delete-account/index.ts
deno lint supabase/functions
deno test supabase/functions/exploration/validation_test.ts supabase/functions/delete-account/handler_test.ts
flutter build apk --release --no-pub
```

For a configured Android build, append `--dart-define-from-file=.env`. On macOS, check the iOS target with `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ios --simulator`.

For manual verification, sign in on a phone, switch through all four tabs, then close and reopen the app to check session restoration. Sign out from Profile and reopen the app. The sign-in screen should remain visible and Back should not reopen a protected tab.
