# Lodestone for iPhone

Lodestone's iPhone and iPad app. It plays Minecraft: Java Edition 26.3 through
[Horizon](https://github.com/horizon-rust/horizon), the open-source rewrite of the game in Rust,
built as a normal iPhone app. There's no Java and no JIT, so it runs on a stock iPhone installed
with SideStore.

**Status: early work.** The app isn't playable yet.

## How it will work

- Sign in with the Microsoft account that owns Minecraft: Java Edition. Horizon is built from your
  own copy of the game, so the app only plays for an owner, and online servers see your real account.
- Lodestone on your computer prepares the game files from your own Minecraft and sends them to the
  phone over Wi-Fi. No Minecraft files come with this app.
- Touch controls on screen, or a controller.
- Updates: add Lodestone's source to SideStore, and the app tells you when a new version is out.

## Building

The [Build](.github/workflows/build.yml) workflow builds everything on GitHub's Mac runners:

1. It checks out Horizon at the commit in [`horizon/COMMIT`](horizon/COMMIT). That's the commit of
   the Horizon Nightly Lodestone plays on computers, so files prepared there fit.
2. [`horizon/patch.py`](horizon/patch.py) makes the small changes Horizon needs to run inside an
   iPhone app, and adds [`horizon/lodestone-horizon`](horizon/lodestone-horizon) to its workspace.
3. It builds the result as a static library for iOS, which the app links.

## Licence

This app is under the [GNU LGPL, version 3 or later](LICENSE) (it extends the [GNU GPL v3](LICENSE.GPL-3.0)),
like Horizon, which it links statically. Its full source is here so anyone can rebuild it with
their own version of Horizon.

Horizon is by Ludovic Marie, the Horizon Team and its contributors, under the LGPL-3.0-or-later
(earlier parts under MIT). Lodestone isn't affiliated with Horizon, Mojang or Microsoft.
Minecraft is a trademark of Mojang Synergies AB.

## Installing

Add this source in SideStore (Sources → +), then install Lodestone from it:

    https://raw.githubusercontent.com/CamBoxter/lodestone-ios/main/source.json

SideStore keeps it signed with your Apple ID and shows updates when a new version comes out.
Then, in Lodestone on your computer, open Settings → iPhone → Send to iPhone, and in the app
tap Get game files and type the code it shows.
