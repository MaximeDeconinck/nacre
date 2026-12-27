<p align="center"><img src="assets/app_icon.png" alt="" width="96"></p>

<h1 align="center">Nacre</h1>

<p align="center">
  <strong>Ask, and your Mac does it. Nothing goes to the cloud.</strong><br>
  <a href="#install">Install</a> · <a href="https://maximedeconinck.github.io/nacre/">See the page and the films</a> · <a href="README.md">Français</a>
</p>

Nacre is a Mac assistant that acts on the screen: it looks things up, compares, copies, tidies and fills in. You speak or type, it works in the apps you already use, and it asks before sending, deleting or buying.

Everything runs on the Mac, with three small models from [Liquid AI](https://www.liquid.ai). No account, no subscription.

## Install

**[Download Nacre.dmg](https://github.com/MaximeDeconinck/nacre/releases/latest/download/Nacre.dmg)** (22 MB). It takes a Mac with Apple silicon, macOS 27 and 6 GB of free space.

1. Open the file and drag Nacre into Applications.
2. Open Nacre. Apple has not checked the app yet, so macOS blocks it the first time. In System Settings › Privacy & Security, click "Open Anyway".
3. Follow the guide: Nacre downloads its models (4.9 GB, once) and asks for the macOS permissions.
4. Hold `⌥ option` + `space`, speak, let go.

This is an experiment.

### Build from the code

It takes Xcode 27, on a Mac with Apple silicon and macOS 27.

```sh
git clone https://github.com/MaximeDeconinck/nacre
cd nacre
bash scripts/build_nacre.sh --partage
open build/partage/Nacre.dmg
```

The script downloads the [llama.cpp](https://github.com/ggml-org/llama.cpp) engine (18 MB), checks it, builds the app and puts it in `build/partage/Nacre.dmg`. Built on your own Mac, it opens without a warning.

## What is measured

| | Result |
|---|---|
| Requests never seen before, in real apps, one attempt | 118 of 206 done (57%) |
| The latest of those five rounds | 28 of 42 (67%), 2.8 s median |
| Cells of tables never tried, filled in from Wikipedia | 139 of 184 right (76%) |

So Nacre still often fails on a new request. All of this was measured in French, on a MacBook Pro M5 with 32 GB; English works in the tests but has not been measured in real apps. The write-ups, failures included, are in French in [docs](docs).

## Who does what

| | Role |
|---|---|
| [d1-2B](https://huggingface.co/LiquidAI/d1-2B-GGUF) | Choosing: the tool, the button, the document, yes or no |
| [LFM3-1.7B](https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF) | Writing |
| [LFM3-VL-2B](https://huggingface.co/LiquidAI/LFM3-VL-2B-GGUF) | Looking at pictures |
| Code | Reckoning, comparing, checking that every quoted word is in the source |

## Where it comes from

Nacre starts from [Skyfall](https://github.com/PycKamil/skyfall) by Kamil Pyć, under the MIT licence: reading the screen, the action loop and the voice come from there. Its history is kept here, and its README is in [docs/skyfall.md](docs/skyfall.md).

A personal project, not affiliated with Skyfall, Liquid AI, OpenAI or Apple.

## Licence

[MIT](LICENSE). Models and libraries have their own: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
