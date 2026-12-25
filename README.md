[![The word Look in 3D. Its two o's are eyes that follow a glowing dot, then look at a board of buttons, pick one and press it with a long blink](docs/look.webp)](https://look.mubarakar95.workers.dev)

# Look

Press buttons and type on a Mac by looking, with the camera it already has. No headset, no account, nothing sent. Free, for Apple silicon and macOS 14 or later.

A laptop camera can only tell roughly where you look, often one to two centimetres off. That is wider than most buttons. Look closes the gap in three steps:

1. **Your eyes get close.** A small neural network turns pictures of your eyes into a place on the screen. It learned from 37,667 photos of 15 people, then a two-minute practice teaches it you.
2. **Your head finishes.** Buttons pull the crosshair in like magnets, and the caught one shows its name. If it is the wrong one, keep looking and turn your head a little towards the right one. The camera sees your nose far more steadily than your eyes. You can turn this off.
3. **A long blink presses.** A tap on the Option key does the same. Reading and ordinary blinks press nothing, and buttons like Delete, Send and Buy ask again first.

It also types: large keys, with word help that works out what you meant. When it changes a word it says so, and Delete brings yours back. There are pages for numbers and signs, smileys, a whole keyboard, and Mac keys such as copy, paste, undo and the arrows. Each press teaches it where you were really looking.

![The full-screen keyboard with the text "Please call my si" and three suggested words](docs/type.webp)

**The eye at the edge.** Look at the eye on the right edge of the screen and it opens: Scroll up, Type, Mac keys, Scroll down, and Pause in the middle. Paused, its lid is shut and nothing is pressed.

![The open eye with Type lit up in orange](docs/dial.webp)

## Install

1. Download `Look.dmg` from the [latest release](https://github.com/mubarakar95/look/releases/latest) and drag Look into Applications.
2. Open it. macOS will say it can't check the app, because it isn't registered with Apple yet. Go to System Settings, Privacy & Security, scroll down and choose Open Anyway.
3. Allow the camera and Accessibility, which lets Look press and type. Then follow the red dot for two minutes. Four small tasks show you how to press, scroll and pause, where nothing real can be pressed.

![The first screen of the practice: two eyes inside an oval that shows how well the camera sees you, and the four parts to come](docs/guide.webp)

Press Esc to stop at any time. The mouse always works too.

**Privacy.** Each camera picture is measured and thrown away. The app has no code that goes online. If you tick "Save my practice on this Mac", small pictures of your eyes and the middle of your face stay in `~/Library/Application Support/Look/practice`.

![The app's window: the word Look in 3D above three steps, Camera, Learn my eyes and Allow control](docs/start.webp)

## How it works

```mermaid
flowchart LR
  A[Camera picture] --> B[Apple Vision:<br>eyes, nose, mouth]
  B --> C[Eye network<br>about 495,000 numbers, 1.3 ms]
  C --> D[Fitted to you<br>from practice and use]
  D --> E[Magnet]
  B -->|nose position| F[Head steering] --> E
  B -->|eyelids| G[Long blink] --> H[Press or type]
  E --> H
```

| Folder | What is in it |
|---|---|
| `Sources/GazeCore` | Reading the eyes, the network, pointing, typing. No screen or camera needed, so all of it can be tested |
| `Sources/Look` | The Mac app |
| `Sources/Check` | Tests with a drawn face, made-up gaze and real photos |
| `training` | The trainer, written for the Mac's own graphics chip |
| `models`, `tools/gate.py` | A record of every network, and the gate it must pass |
| `site` | The landing page. `eyes.js` draws the 3D eyes, pixel by pixel, without any library |
| `tools/metal.py` | Turns that drawing code into the app's, so both show the same eyes |

## How well it works

### Real people

15 people from MPIIFaceGaze, each scored by the app's own code with a network that never saw them. Usual miss, one photo at a time:

| | First network | Now |
|---|---|---|
| Practised with 70 photos, same time | 2.2 cm | 1.9 cm |
| The same, bottom of the screen | 2.4 cm | 2.0 cm |
| Later photos, other days and seats | 3.5 cm | 2.6 cm |
| Practised in four seats, then a new one | not measured | 2.2 cm |

More places to practise help most. With the first network, going from 16 to 280 places cut the miss from 3.05 to 1.88 cm. That is why practice now has a moving dot. Sharper eye pictures were tried and did not help.


### Made-up gaze

A computer-made person tries small buttons, 1,200 times for each number. No wrong button was pressed; the rest gave up or were asked again.

| Buttons | Eyes miss by | Magnet only | Magnet and head turn |
|---|---|---|---|
| Row of 9 small ones | 1.5 cm | 94% | 100% |
| 40 crowded small ones | 1.5 cm | 88% | 99% |
| 40 crowded small ones | 2.4 cm | 78% | 99% |
| 120 tiny ones in a block | 3.5 cm | not measured | 100% |

The nose wobble in this test (0.044 cm a picture) was measured on one real person. Everything else about the person is assumed: a quarter-second reaction time, a slow head, and patience.

Typing with the big letters: 98%, 88% and 86% of letters right at misses of 1.5, 2.4 and 3 cm, about 40 letters a minute.

The other pages have no word help, so the eyes and a head turn have to find the exact key. At a miss of 1.5 to 2.4 cm that worked in about 9 of 10 tries. On the dial, a miss of 1.5 cm gave the right choice in about 19 of 20 tries. At 2.4 cm it was about 17 of 20 with the head turn, and only about 14 of 20 with eyes only.

Word help put 76 of 80 common slips right and left all 1,298 names on the Mac's own list alone. English only.

### What is not proven

- Head steering has not been tried in a study with real people.
- The dial, the keyboard pages and the guide have only been tried with a drawn face and made-up gaze.
- After moving to a new seat it gets worse. Practise again.
- It can only press buttons that apps report to macOS.
- It is not a medical device, and nobody should depend on it alone.

## Shipping a new network

`models/registry.json` records what each network was trained on, how it was tested, its result for every person and the fingerprint of its file. `tools/gate.py` runs on every change and before every release. It stops a network that is worse than an earlier one, much worse for any single person, or not the file that was tested. It also stops the page and this README from showing other numbers than the record.

A tag such as `v0.5.0` builds the app, runs the gate and the tests, and publishes the download.

## Build and test

```bash
./build.sh
```

`./build.sh release` also makes `out/Look.dmg`. Tests: `swift run -c release Check logic`, `Check keys`, `Check eyes`, `Check person`, `out/Look.app/Contents/MacOS/Look --rehearse` for the whole app with a drawn face, and `python3 tools/page.py` for the page. `Check replay` scores your own saved practices.

## Licence

The code is MIT. The eye network `eyes.bin` learned from [MPIIFaceGaze](https://www.collaborative-ai.org/research/datasets/MPIIFaceGaze/) (Zhang et al., CC BY-NC-SA 4.0), so that file is under the same licence and for non-commercial use only. No photos are included. See the [model card](MODEL_CARD.md). The page's typeface is Atkinson Hyperlegible Next (SIL OFL).
