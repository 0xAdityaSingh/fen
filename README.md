# Fen

A little helper that lives on your Mac. Say what you want, and Fen takes the mouse, clicks, types and gets it done.

[![Watch the film](docs/poster.jpg)](https://0xadityasingh.github.io/fen/#film)

**[Website and film](https://0xadityasingh.github.io/fen/)**

- **Hands-free.** Press <kbd>Control</kbd> <kbd>Space</kbd> and talk. No button to hold.
- **Real actions.** Opens apps and folders, runs commands, reads the window in front of you, clicks and types.
- **Asks when it matters.** Before it sends, buys or deletes something, it shows you exactly what and waits for your OK.
- **Your choice of model.** Claude, ChatGPT, OpenAI, Gemini, OpenRouter, or Ollama on your own Mac.
- **Nine characters**, from a fox to a frog. Left alone, they knit, read, drink tea, listen to music, blow bubbles and nap.

## Install

You need a Mac with Apple silicon (M1 or later) and macOS 15 or later.

1. Get Apple's command line tools, if you don't have them:

   ```sh
   xcode-select --install
   ```

2. Download and build Fen:

   ```sh
   git clone https://github.com/0xAdityaSingh/fen.git
   cd fen
   ./build.sh
   ```

   The first build makes a signing certificate that only your Mac uses, so macOS remembers Fen's permissions when you update it. It is kept in its own keychain.

3. Open it (move it to Applications first if you like):

   ```sh
   open Fen.app
   ```

4. Click Fen in the menu bar, choose **Model**, and connect one:

   | Model | What you need |
   |---|---|
   | Claude plan | [Claude Code](https://claude.com/product/claude-code), signed in |
   | ChatGPT plan | [Codex](https://developers.openai.com/codex/cli), signed in |
   | OpenAI, Gemini, OpenRouter | An API key |
   | Ollama | [Ollama](https://ollama.com) running, with a model that can use tools |

5. Under **Access**, turn on **See and use apps**. macOS also asks for the microphone and speech recognition the first time you talk.

To update, run `git pull && ./build.sh`, then open Fen again.

## Using it

| To | Do this |
|---|---|
| Start or stop talking | <kbd>Control</kbd> <kbd>Space</kbd>, or click Fen |
| Type instead | Click Fen in the menu bar |
| Stop what it's doing | <kbd>Esc</kbd> twice |
| Move it | Drag it |
| Turn sounds off | Menu bar, then **Sounds** |
| Change its look or name | Menu bar, then **Appearance** |

If Fen can't hear you, turn on Dictation in System Settings › Keyboard. It needs your Mac's own speech recognition.

## Privacy and safety

- Fen has no server. Speech is turned into text on your Mac.
- What you say, and what Fen reads to do the job, goes to the model you picked. With Ollama, it stays on your Mac.
- API keys are kept in your Mac's keychain.
- Password fields and password managers are never read. You can hide other apps under **Access**.
- Fen is early software that controls your computer, and models make mistakes. Read what it asks before you press Allow. The word list that decides when to ask is English only.

## What's inside

```
Sources/     the app, in Swift, with no other packages
scripts/     signing
docs/        the website
video/       the film's storyboard and source
build.sh     builds, signs and checks Fen.app
```

| File | What it does |
|---|---|
| `Fen.swift` | The app, voice, safety rules, Claude, and the character's behavior |
| `Screen.swift` | Reads windows, clicks and types |
| `Guide.swift` | Moves the character and your mouse |
| `Models.swift`, `ChatGPT.swift` | The other models |
| `Menu.swift` | The menu bar panel |
| `Characters.swift` | Draws the nine characters |
| `Hobbies.swift`, `Sounds.swift` | What it does when left alone, and its little noises |

Some inner names still say "Dot", the app's first name. macOS ties permissions and settings to them.

To make the film again, run `video/source/make.sh` (needs Python with numpy).

## Remove it

Quit Fen and delete `Fen.app`. To clear everything else:

```sh
security delete-keychain ~/Library/Keychains/dot-signing.keychain-db
rm -r ~/Library/Application\ Support/Dot
defaults delete local.dot
```

Saved API keys are in Keychain Access under "Dot".

## Thanks

Signing, screen reading and the Codex setup learned from [Freefall](https://github.com/walidboulanouar/freefall) (MIT). The film uses the [Inter](https://rsms.me/inter/) font (OFL). See [NOTICE](NOTICE).

Fen isn't affiliated with Anthropic, OpenAI, Google, WhatsApp or anyone else named here.

## License

[MIT](LICENSE)
