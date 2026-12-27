<p align="center"><img src="assets/app_icon.png" alt="" width="96"></p>

<h1 align="center">Nacre</h1>

<p align="center">
  <strong>Ask, and your Mac does it. Nothing goes to the cloud.</strong><br>
  <a href="https://maximedeconinck.github.io/nacre/">See the page and the films</a> · <a href="README.md">Français</a>
</p>

Nacre is a Mac assistant that acts on the screen: it looks things up, compares, copies, tidies and fills in. You speak or type, it works in the apps you already use, and it asks before sending, deleting or buying.

Everything runs on the Mac, with three small models from [Liquid AI](https://www.liquid.ai). No account, no subscription.

## What is measured

| | Result |
|---|---|
| Requests never seen before, in real apps, one attempt | 118 of 206 done (57%) |
| The latest of those five rounds | 28 of 42 (67%), 2.8 s median |
| Cells of tables never tried, filled in from Wikipedia | 139 of 184 right (76%) |
| Energy for a table of ten films, whole Mac | 0.17 Wh |

So Nacre still often fails on a new request. All of this was measured in French, on a MacBook Pro M5 with 32 GB; English works in the tests but has not been measured in real apps. The write-ups, failures included, are in French in [docs](docs).

## Who does what

| | Role |
|---|---|
| [d1-2B](https://huggingface.co/LiquidAI/d1-2B-GGUF) | Choosing: the tool, the button, the document, yes or no |
| [LFM3-1.7B](https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF) | Writing |
| [LFM3-VL-2B](https://huggingface.co/LiquidAI/LFM3-VL-2B-GGUF) | Looking at pictures |
| Code | Reckoning, comparing, checking that every quoted word is in the source |

## Trying it

An experiment. It takes macOS 27, Apple silicon and the Xcode 27 tools. There is no signed app to download yet; to build it:

```sh
git clone https://github.com/MaximeDeconinck/nacre && cd nacre
# the llama.cpp engine, kept out of the repository
mkdir -p models/llama
curl -L https://github.com/ggml-org/llama.cpp/releases/download/b13660/llama-b13660-bin-macos-arm64.tar.gz | tar xz --strip-components 1 -C models/llama
bash scripts/build_nacre.sh --partage   # build/partage/Nacre.dmg
```

At first launch Nacre downloads its models (4.9 GB, once) and asks for macOS permissions: Accessibility, microphone, screen recording.

## Where it comes from

Nacre starts from [Skyfall](https://github.com/PycKamil/skyfall) by Kamil Pyć, under the MIT licence: reading the screen, the action loop and the voice come from there. Its history is kept here, and its README is in [docs/skyfall.md](docs/skyfall.md).

A personal project, not affiliated with Skyfall, Liquid AI, OpenAI or Apple.

## Licence

[MIT](LICENSE). Models and libraries have their own: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
