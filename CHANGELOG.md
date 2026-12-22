# Changelog

Notable changes to Fitness Buddy. Versions follow [Semantic Versioning](https://semver.org), and
the notes for each GitHub release are taken from this file.

## [Unreleased]

## [1.1.0] - 2026-12-22

### Added

- Profile page with a progress feed: one swipeable post per day, with macro charts on meal photos
  and a drawn summary for workouts without a photo.
- Water tracking, body measurements, and data export as CSV or JSON.
- Admin page listing accounts and friend connections.
- Android APK on every release, and a Docker image of the web app.
- The app runs against the local Firebase emulators without a Firebase account.

### Changed

- Photo grids load small thumbnails that browsers keep between visits, instead of full-size photos.
- New photos are limited to 1600 px on the long side.

### Fixed

- The Replace button on an exercise no longer breaks its label over two lines.
- Labels on the expense charts no longer overlap.
- Security rules for friend requests and chats are stricter.

## [1.0.0] - 2026-09-04

First open-source version: workouts, exercise library, plans, nutrition, weight, expenses, wellness
reminders, friends, stories and chat, on web and Android.

[Unreleased]: https://github.com/vaibhavhariramani/fitness_buddy/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/vaibhavhariramani/fitness_buddy/releases/tag/v1.1.0
[1.0.0]: https://github.com/vaibhavhariramani/fitness_buddy/commits/main
