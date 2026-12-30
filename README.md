<img src="docs/app-icon.png" width="112" alt="Fen's icon">

# Fen: an open-source AI assistant for Mac

A little helper that lives on your Mac. Say what you want, and Fen takes the mouse, clicks, types, draws on your screen and gets it done. It's free, and it works with Claude, ChatGPT, Gemini or a model on your own Mac.

[![Watch the film](docs/poster.jpg)](https://0xadityasingh.github.io/fen/#film)

**[Download Fen](https://github.com/0xAdityaSingh/fen/releases/latest/download/Fen.dmg)** · [How to install](#install) · [Website and film](https://0xadityasingh.github.io/fen/)

- **Hands-free.** Press <kbd>Control</kbd> <kbd>Space</kbd> and talk. No button to hold.
- **Shows you.** Fen can draw on your screen: labels, arrows, circles, routes and cards. Say "show me where to click" or "put my name above my head".
- **Asks and waits.** When something only you know is missing, Fen asks, then carries on with your answer.
- **Real actions.** Opens apps and folders, runs commands, reads the window in front of you, clicks and types.
- **Asks when it matters.** Before it sends, buys or deletes something, it shows you exactly what and waits for your OK.
- **Your choice of model.** Claude, ChatGPT, OpenAI, Gemini, OpenRouter, or Ollama on your own Mac.
- **Nine characters**, from a fox to a frog. Left alone, they knit, read, drink tea, listen to music, blow bubbles and nap.

Looking for an open-source alternative to OpenAI Skydive? Here's [a fair comparison](https://0xadityasingh.github.io/fen/skydive-alternative/), including where Skydive is better.

## Install

You need a Mac with Apple silicon (M1 or later) and macOS 15 or later.

### 1. Download Fen and drag it into Applications

Get **[Fen.dmg](https://github.com/0xAdityaSingh/fen/releases/latest/download/Fen.dmg)**, open it, and drag Fen onto the Applications folder.

<img src="docs/install/1-drag.jpg" width="620" alt="The Fen window, with an arrow from Fen to the Applications folder">

### 2. Get past the first warning

Open Fen from Applications. macOS will say it couldn't verify it. That's because Fen is a beta that Apple hasn't checked yet, which needs a paid developer account. All the code is here for you to read, and you can [build it yourself](#build-it-yourself) instead if you'd rather not skip the check.

If you're happy to go on, click **Done**, not Move to Trash.

<img src="docs/install/2-blocked.jpg" width="620" alt="The macOS message saying Fen was not opened, with Done highlighted">

Then open **System Settings › Privacy & Security**, scroll down to Security, and click **Open Anyway**. macOS asks for your password. You do this once for each version you download.

<img src="docs/install/3-open-anyway.jpg" width="620" alt="Privacy and Security settings, with Open Anyway highlighted">

Only do this for a copy you downloaded from this page. Some work and school Macs don't allow it.

### 3. Follow Fen

Fen shows up on your screen and helps you with the rest.

<img src="docs/install/4-welcome.jpg" width="620" alt="Fen saying hello">

**Choose an AI.** Anything you've already set up says Use.

<img src="docs/install/5-choose-ai.jpg" width="620" alt="Fen asking which AI to use">

| Model | What you need |
|---|---|
| Claude plan | [Claude Code](https://claude.com/product/claude-code), signed in |
| ChatGPT plan | [Codex](https://developers.openai.com/codex/cli), signed in |
| OpenAI, Gemini, OpenRouter | An API key |
| Ollama | [Ollama](https://ollama.com) running, with a model that can use tools |

**Let Fen use your apps.** When macOS opens the Accessibility list, switch Fen on. This is what lets it read the window you're in, click and type.

<img src="docs/install/6-access.jpg" width="620" alt="The Accessibility list, with Fen switched on">

**Let Fen hear you**, or choose to type instead. Then press <kbd>Control</kbd> <kbd>Space</kbd> and say "Open my Downloads".

<sub>Fen's own screens are pictures from the app. The macOS windows are drawings, so yours may look a little different.</sub>

### Keep it around

Fen's face sits in the menu bar while it's running. Click it and turn on **Open at login** to have it start with your Mac.

### Update

Fen tells you when there's a new version. Quit Fen, download the newest Fen.dmg, and drag it into Applications again, replacing the old one. Your settings stay.

### Build it yourself

No download warning this way, because it's made on your own Mac.

```sh
xcode-select --install   # Apple's command line tools, if you don't have them
git clone https://github.com/0xAdityaSingh/fen.git
cd fen
./build.sh
cp -R Fen.app /Applications/ && open /Applications/Fen.app
```

The first build makes a signing certificate that only your Mac uses, so macOS remembers Fen's permissions when you update it. It is kept in its own keychain. To update, quit Fen, run `git pull && ./build.sh`, and copy it over again.

## Using it

| To | Do this |
|---|---|
| Start or stop talking | <kbd>Control</kbd> <kbd>Space</kbd>, or click Fen |
| Keep talking through pauses | Turn on **Keep listening** in Fen’s menu. Say “stop listening” or click Stop to end the session. |
| Clear Fen's drawings | Say "clear the screen", or point at Fen and click **Clear drawings** |
| Another app uses the same keys | Fen notices after two tries, and offers others. Once for each |
| Use other keys to talk | Click **⌃ Space to talk** at the bottom of Fen's menu |
| Type instead | Click Fen in the menu bar |
| Stop what it's doing | <kbd>Esc</kbd> twice, or type or say “stop” |
| Do little things at once | Say “scroll down”, “next tab”, “new tab”, “go back” or “zoom in”. No model is asked. If the app has no such command, the model gets it instead |
| Skip or pause a job | Say “skip that”, “skip the next one”, or “pause” and later “go on” |
| Correct it while it works | Type in Fen's menu, or say “no, …” or “wait, …”. What's already done stays done |
| Use your mouse while it works | Just move it. Fen waits, and carries on when you stop |
| Move it | Drag it |
| Close one note | Point at it, then click its × |
| Choose when your model gets pictures | Menu bar, then **Access**, then **Send pictures** |
| Hear answers | Menu bar, then **Access**, then **Speak answers**. It stops when you talk, type or press Stop |
| Make its pointer slower or faster | Menu bar, then **Appearance** |
| Turn sounds off | Menu bar, then **Sounds** |
| Hide it from the screen | Menu bar, then **Keep on screen** |
| See the welcome guide again | Menu bar, then **Access** |
| Change its look or name | Menu bar, then **Appearance** |

**Keep listening** keeps the microphone on until you stop, quit Fen, or your Mac locks or sleeps. It transcribes speech on your Mac. Orders, questions and anything with Fen's name in it count as requests, and so does one short follow-up right after an answer. The rest is shown for six seconds, with a button in case it was meant for Fen, and is sent nowhere. Fen judges the words, not the voice, so someone else's “open the door” can still count. **Only when I say “Fen”** under **Access** is stricter. In languages other than English, everything counts unless that is on. The listening bar sits under Fen, and written replies show with it. Click × to dismiss a reply and keep listening.

If Fen can't hear you, turn on Dictation in System Settings › Keyboard. It needs your Mac's own speech recognition.

## Privacy and safety

- Fen has no server. Speech is turned into text on your Mac.
- What you say, and what Fen reads to do the job, goes to the model you picked. With Ollama, it stays on your Mac.
- Normally Fen reads a window only when a job needs it. While a job is on, it keeps reading the words in that app's front window between steps, for up to 30 seconds after each. It stops when the job ends, and at once if you hide the app or take away its access. If you go to another app, it knows only that you did. If you turn on **Send the window with each request** under **Access**, it's quicker, but your model gets the words in the window in front of you with every request. It's off until you turn it on.
- API keys are kept in your Mac's keychain.
- Pictures are off until you turn them on under **Access**. When Fen looks at a window, a camera view included, that picture goes to the model you chose. **Send pictures** says when: never, only when the model asks (this is how it starts), or when needed. With that last one, Fen also sends one by itself when a click changes nothing it can read, when only the picture changed, or when an app says little in words. That's at most 3, 6 or 12 for one task, as you choose, never more than one every three seconds, only of the window it's working in, and never between tasks. Password boxes are blacked out. From version 0.9.5, Fen deletes the copies Claude Code keeps on your Mac after each request.
- When a task ends, Fen remembers whether that window has changed since, but nothing it said. It looks again only when you ask for something. If you have text selected then, your model hears how much, not what.
- For finding problems, Fen writes to your Mac's own log what each step was and how it went, without names, text or letters. It isn't sent anywhere. To see it: `log show --last 1h --predicate 'subsystem == "local.dot"'`
- **Notice changes in pictures**, under **Access**, is off until you turn it on. While a job is on, Fen then compares small grey copies of the window, on your Mac, and drops them at once. Your model is told that something changed, but isn't sent the copies.
- About once a day, Fen asks GitHub for its newest version number. Nothing about you is sent, and it never installs anything by itself. Turn it off under **Access**.
- In a terminal, Fen may open a new window or tab by itself. On an empty command line it may also run commands that only look around, such as `cd`, `ls` and `pwd`, and read files that aren't private with `cat` or `grep`. What it reads goes to your model, like the rest of the window. Before it types or presses anything else, it shows you exactly what, each time. It never types admin commands there, and never answers a password or permission question, such as Claude Code's.
- In System Settings, Fen may go from page to page, search and read. It asks before it changes anything. On pages such as Privacy & Security, Users & Groups, passwords and login items, it can only look, so it can't give itself or another app more access. If your Mac isn't in English, it can only look and go from page to page.
- Password fields and password managers are never read. You can hide other apps under **Access**.
- Fen is early software that controls your computer, and models make mistakes. Read what it asks before you press Allow. The word list that decides when to ask is English; in other languages it also relies on the model's own warning.

## What's inside

```
Sources/     the app, in Swift, with no other packages
Resources/   the app icon and the DMG's background
scripts/     signing, test.sh, live-test.sh, mic-test.sh, preview.sh, and release.sh, which makes Fen.dmg
Tests/       checks that run against pretend windows
Live/        checks with real clicks and keys, on a window made for it, and with the real microphone
Fixture/     that window
Preview/     a window that shows Fen's pointer and words on made-up mail
docs/        the website
video/       the film's storyboard and source
build.sh     builds, signs and checks Fen.app
```

| File | What it does |
|---|---|
| `Fen.swift` | The app, voice, safety rules, Claude, and the character's behavior |
| `Screen.swift` | Reads windows, clicks and types |
| `Microphone.swift` | Opens and closes the microphone |
| `Instant.swift` | Little things done without a model, and “skip”, “pause” and “go on” |
| `Run.swift` | Ends old work for good when you stop or correct it |
| `Watcher.swift` | Keeps an eye on the window between steps |
| `Targets.swift` | Notices when more than one thing fits, so Fen asks |
| `Guide.swift`, `Pointer.swift` | Move the character and draw its pointer |
| `Displays.swift` | Places on one or more displays |
| `Unheard.swift` | Notices when another app takes Fen's keys |
| `Sight.swift` | When a model gets a picture, and how many |
| `Rich.swift` | Shows Markdown and links in answers |
| `Words.swift` | Shows answers while the model writes them |
| `Speech.swift` | Speaks answers, and judges whether something was said to Fen |
| `Draw.swift` | Labels, arrows and cards on your screen |
| `Models.swift`, `ChatGPT.swift` | The other models |
| `Menu.swift`, `Welcome.swift` | The menu bar panel and the welcome guide |
| `Characters.swift` | Draws the nine characters |
| `Updates.swift` | Notices new versions |
| `Hobbies.swift`, `Sounds.swift` | What it does when left alone, and its little noises |

Some inner names still say "Dot", the app's first name. macOS ties permissions and settings to them.

To make the film again, run `video/source/make.sh` (needs Python with numpy).

What it can't do yet, and how it compares, is in the [roadmap](ROADMAP.md).

## Remove it

Turn off **Open at login**, quit Fen, and delete it from Applications. To clear everything else:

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

[![As seen on Open Source Alternatives](https://www.opensourcealternatives.to/badge-osa.svg)](https://www.opensourcealternatives.to)
