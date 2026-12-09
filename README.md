# Songuesser

A SongSpot-style K-Pop guessing game for iOS (SwiftUI), modelled on https://songspot.net/genres/k-pop.

## How it plays

- A hidden K-Pop song's preview starts with a 0.1s clip, which you can replay.
- Type a title, pick a result, and submit. Skip or a wrong guess unlocks a longer clip: 0.5s, 2s, 8s, then 15s.
- Five tries. Guess right to build a streak; after the round you can replay the full clip or challenge a friend (share sheet).
- 16 genre packs plus Everything, any era from pre-1970 to the 2020s, 5 difficulties, Song or Artist guess mode, 3 clip-length profiles, hints, a daily challenge, stats, haptics and an Arcade style.

Songs, previews, covers, albums and years come from the free iTunes Search API; artist photos from the Deezer API. No keys needed. The app icon is generated at build time by `scripts/make_icon.swift`.

## Build

GitHub Actions builds an unsigned `Songuesser.ipa` on every push to `main` (macOS runner, XcodeGen). Grab it from the **latest** release or the workflow artifact, then sideload it (FlareStore, AltStore, Sideloadly).
