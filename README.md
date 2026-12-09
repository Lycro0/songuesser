# Songuesser

A SongSpot-style K-Pop guessing game for iOS (SwiftUI), modelled on https://songspot.net/genres/k-pop.

## How it plays

- A hidden K-Pop song's preview starts with a 0.1s clip, which you can replay.
- Type a title, pick a result, and submit. Skip or a wrong guess unlocks a longer clip: 0.5s, 2s, 8s, then 15s.
- Five tries. Guess right to build a streak; after the round you can replay the full clip or challenge a friend (share sheet).
- Settings: Difficulty (Easy to Impossible, which widens the artist and song pool), Volume, Style (Simple / Arcade).

Audio and search come from the free iTunes Search API (30s previews, no key needed).

## Build

GitHub Actions builds an unsigned `Songuesser.ipa` on every push to `main` (macOS runner, XcodeGen). Grab it from the **latest** release or the workflow artifact, then sideload it (FlareStore, AltStore, Sideloadly).
