# StepLore

### Move more. Discover more.

**Turn an ordinary walk into an expedition.** StepLore is a fitness experience that transforms the streets around you into a map of places you've explored—giving every step a purpose beyond the step count.

[▶ Watch the demo](https://drive.google.com/file/d/1Al4Klv_sYU7VG8rwA0gS6oW5LTGv56a-/view) · [Explore the app](#the-experience) · [Get started](#get-started) · [Project status](#project-status)

---

## Fitness begins with the next step

Staying active can be hard when every walk feels like the same routine. StepLore adds a sense of adventure to everyday movement: your map begins under a veil of fog, and the places you visit become part of your own exploration record.

By combining walking with the satisfaction of revealing a game map, StepLore gives people a reason to get outside, take a different route, and return for another expedition. The destination doesn't have to be far away. It can be the neighborhood you thought you already knew.

> **Our sports and fitness idea:** make physical activity feel less like a task and more like an adventure worth coming back to.

## The experience

1. **Find your starting point.** Sign in, share your location, and reveal a small area around you.
2. **Go exploring.** Start a walk to trace your route, track distance and active time, and uncover the map as you move.
3. **Make discoveries count.** New areas are checked and confirmed when your walk syncs. Revisiting a route adds distance without counting the same area twice.
4. **See your activity add up.** Your explorer journal brings together your expeditions, distance, explored area, local coverage, activity calendar, and unlockable titles.

Interrupted walk? Progress is saved on the device, and a recovered walk resumes in a paused state. Finished walks can wait for a connection and sync later.

## A look at StepLore

From finding your place on the map to reviewing a walk, every screen is designed to make movement feel like discovery.

<p align="center">
  <img src="docs/screenshots/explore.jpeg" alt="Explore map with a walk ready to review" width="23%" />
  <img src="docs/screenshots/walk-summary.jpeg" alt="Walk summary showing distance, active time, and exploration awaiting sync" width="23%" />
  <img src="docs/screenshots/badges.jpeg" alt="Exploration and distance badge screen" width="23%" />
  <img src="docs/screenshots/profile.jpeg" alt="Explorer profile and map avatar choices" width="23%" />
</p>
<p align="center"><strong>Explore</strong> &nbsp; · &nbsp; <strong>Review your walk</strong> &nbsp; · &nbsp; <strong>See badges</strong> &nbsp; · &nbsp; <strong>Make it yours</strong></p>

These screenshots show a prototype build; the current native app's Badges and Friends tabs remain placeholders. See [project status](#project-status) for details.

**[Watch the StepLore demo →](https://drive.google.com/file/d/1Al4Klv_sYU7VG8rwA0gS6oW5LTGv56a-/view)**

## Under the hood

StepLore makes exploration tangible with a few carefully chosen building blocks:

- **A world made of cells.** H3 turns geographic coordinates into a hexagonal grid. Visited cells reveal the map and contribute to exploration progress; a fixed local region gives coverage a meaningful denominator.
- **A map built for discovery.** MapLibre displays the map and exploration fog, with OpenFreeMap Liberty as the default basemap.
- **Walks that can survive a disconnect.** The app stores a walk locally, then sends it for validation and confirmation when connectivity returns. The map itself still needs tile access, which depends on the provider and device cache.
- **A considered approach to location.** Foreground tracking pauses on interruption. The server validates submitted samples in memory and stores activity aggregates, a submission digest, and private cell IDs rather than the raw GPS trace. GPS validation cannot prove a walk was genuine.
- **A journal with controls.** Profiles include appearance and privacy settings, personal data export, and account deletion. Friends-only profile sharing is supported by the backend for accepted friendships.

**Built with:** Flutter and Dart · Supabase Auth, Postgres, and Edge Functions · MapLibre · H3 · Geolocator

## Get started

The native app lives in [`steplore/`](steplore/). You'll need Flutter 3.41.9 or a compatible stable release, Dart 3.11.5 or later, a configured Supabase project, and an Android or iOS development environment. iOS builds require macOS and Xcode.

```sh
git clone https://github.com/Shenezzz/Codex.git
cd Codex/steplore
flutter pub get
```

Copy `.env.example` to `.env`, then set `SUPABASE_URL` to your project's HTTPS URL and `SUPABASE_PUBLISHABLE_KEY` to its public publishable key. Never put a service-role or secret key in the app configuration.

Apply the database migrations in order, deploy the `exploration` and `delete-account` Edge Functions, enable email/password authentication, and prepare a confirmed test account. Then connect a device or start an emulator:

```sh
flutter devices
flutter run -d <device-id> --dart-define-from-file=.env
```

Grant precise location permission to explore. The app can also be launched without configuration to view its setup screen. For detailed database setup, iOS instructions, privacy notes, and a step-by-step testing guide, see the [native app README](steplore/README.md).

## Project status

StepLore is an early-stage project. The native app implements sign-in, map exploration, walk recording and sync, and the explorer profile. The native **Badges** and **Friends** tabs are currently placeholders; badge data and friends-only profile permissions have supporting backend pieces, but the full in-app experiences are not yet implemented.

The [`prototype/`](prototype/) directory contains earlier prototype materials and Android builds. The Flutter app in `steplore/` is the source of truth for the current native experience.

## Explore the code

```text
steplore/
├── lib/auth/          Sign-in and session access
├── lib/explore/       Map, location, walks, and exploration sync
├── lib/profile/       Explorer journal, settings, and privacy
├── supabase/          Migrations, Edge Functions, and SQL tests
└── test/              Flutter tests
prototype/             Earlier prototype materials and builds
```

Run `flutter analyze` and `flutter test` from `steplore/` to check the Flutter app. Additional backend checks are documented in the [native app README](steplore/README.md#checks).

---

**Every walk is a workout. Every new street is a discovery. Where will your next step take you?**
