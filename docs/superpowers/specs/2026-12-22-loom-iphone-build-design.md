# Loom: iPhone build on every merge to main

**Why:** the owner wants each merge to `main` to produce a build they can test on their own iPhone, without building from Xcode by hand.

## What happens

1. A merge to `main` starts the `iPhone build` workflow on GitHub.
2. Dart checks, Swift tests and the iPhone release build run in parallel.
3. If all three pass, `Loom.ipa` is published as a release named `Loom build N`. If anything fails, nothing is published.
4. The owner downloads `Loom.ipa` and installs it with iloader, which signs it with their Apple ID.

The newest build is always at `https://github.com/saumye4696/loom/releases/latest/download/Loom.ipa`.

## Approaches

- **Free Apple ID and iloader (chosen by the owner).** No cost and no keys stored on GitHub. The app stops opening after 7 days and must be reinstalled, and installing takes a Mac.
- **TestFlight.** Updates arrive on the phone and last 90 days, but it needs the $99/year Developer Program, signing keys on GitHub, and an app ID of the owner's own. The tests and build carry over if the owner switches later.

## Constraints and calls made

- The build is unsigned. No Apple credentials are stored on GitHub.
- The repository is public, so anyone can download the builds.
- Release mode, because a debug Flutter build can't be opened from the iPhone's Home Screen.
- GitHub's `macos-26` machines use Xcode 26. The owner's Mac stays on 15.4.
- Flutter is pinned to 3.41.6 and actions to exact commits. Only the publish job can write to the repository.
- A newer merge cancels a build still running for an older one.
- Live Activities with a Pause button need iOS 17 or later on the iPhone.

## Not included

Automatic installation on the phone, TestFlight, Android builds.
