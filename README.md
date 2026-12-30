# Family Recorder

A Mac app for recording the people you love telling stories. Press one button, and the words appear as they talk.

![Four of the themes: Field Recorder, Tide, Pencil Sketch and Night Radio](docs/themes-1.png)

- **It writes down what is said**, live, with Apple's speech model. That happens on your Mac.
- **Your recordings stay on your Mac**, unless you give the app a site to send them to.
- **A crash or a flat battery doesn't lose the recording.** The next launch finishes it.
- **Seven themes**, each a different little machine.
- **A tiny floating widget**, so you can start, pause and save from any app.

![Three more themes: Notebook, Long Player and Family Ties](docs/themes-2.png)

## Install

You need macOS 26 and Xcode 26. There is no download yet, so you build it:

```bash
git clone https://github.com/jackmielke/family-recorder.git
cd family-recorder
./build.sh
```

That puts Family Recorder in your Applications folder. If you have an Apple Development certificate, the app is signed with it, and macOS remembers the microphone permission between builds. Without one it still works, but macOS may ask again after a rebuild.

Recordings are in `~/Library/Application Support/Family Ties/Recordings`, as ordinary .m4a files.

## The widget

![The widget in its sizes and themes](docs/widget.png)

It floats above your other windows, on every desktop, and rests on the edge of the screen. Drag it and it goes to the nearest edge: upright on the left and right, lying down on the top and bottom. Right-click it to change its size, edge or theme. **Tiny** is about three cursors long and opens when you point at it, **Pill** always shows its buttons, and **Card** is a small version of your theme. Shift-Cmd-R hides it or brings it back.

## Optional: send recordings to your own site

I built this for my family's private site. If you have a site of your own, give its address when you build:

```bash
FAMILY_SITE=https://example.com ./build.sh
```

Or put the address in a file called `site.txt`, which git ignores. The site needs to do this:

| Request | What it does |
| --- | --- |
| Page `/family/#connect=HASH.add.NAME` | Asks the signed-in owner to allow this app. `HASH` is the SHA-256 of the app's key, and the app shows its first four characters so you can compare. |
| `GET /api/recordings` | 200 if the key is allowed, 401 if not. |
| `POST /api/recordings?k=ID&n=0` | Takes one piece of the .m4a, at most 4 MB. |
| `POST /api/recordings` | JSON with `op: "add"`, `k`, `t` (a title), `on` (the day), `type`, `parts` (the size of each piece) and `dur` (seconds). Answers 400 if a piece is missing. |

The app makes its own random key and sends it as `Authorization: Bearer KEY`. All of this is in [`FamilyTies.swift`](Sources/RecorderCore/FamilyTies.swift).

## Optional: say who is talking

The app can put names to voices while you record. It runs [`voices.py`](Resources/voices.py) with a Python environment from `~/fun/voice-id`, or the folder in `VOICE_HOME`. That folder isn't part of this repo. It needs a `.venv` and a `scribe.py` with the few functions `voices.py` calls: `embed`, `match` and `prints`. Without it, everything else works and lines have no names.

## The code

- `Sources/RecorderCore` records, transcribes, saves and sends.
- `Sources/RecorderUI` has the themes and the widget. `Theme.swift` lists the themes, so start there to add one.
- `Sources/FamilyRecorder` is the Mac app around them: windows, menus and the menu bar.
- `Sources/check` runs the real recording code on a sound file: `RECORDER_HOME=/tmp/r FAMILY_SITE=http://localhost:8000 swift run check FILE --names`. With `--names` it sends nothing.

A debug build also takes `RECORDER_FEED` (a sound file instead of the microphone) and `RECORDER_SNAP` (a folder for pictures of each screen).

## License

[MIT](LICENSE)
