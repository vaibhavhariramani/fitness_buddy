# README screenshots

These scripts fill the local emulators with a month of sample data and photograph the app. No real
account is involved.

```bash
# Once
cp lib/firebase_options.dart.example lib/firebase_options.dart
npm ci --prefix functions
npm install --no-save playwright && npx playwright install chromium

# Terminal 1
npx firebase-tools@15 emulators:start --project demo-fitness-buddy --only auth,firestore,storage

# Terminal 2
flutter build web --release --no-web-resources-cdn --dart-define=USE_FIREBASE_EMULATORS=true
npx serve --single --listen 4000 build/web

# Terminal 3
node tools/screenshots/seed.js      # sign in as alex@example.com / password1 to look around
node tools/screenshots/capture.js   # writes docs/screenshots; add "light", "dark" or "desktop" for one set
node tools/screenshots/banner.js    # rebuilds docs/assets/banner.jpg from them
```

Restart the emulators before seeding again. The photos are the public-domain exercise photos in
`assets/images/exercises`.
