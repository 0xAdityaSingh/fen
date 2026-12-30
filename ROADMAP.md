# Roadmap

What Fen can do next to OpenAI's Skydive, and what would count as done.

- **Tested**: works, and is checked in both ways below, or needs only the first.
- **Built**: works against pretend windows, stand-in models or made-up phrases. Not yet tried enough for real.
- **Partial**: some of it works.

`scripts/test.sh` uses pretend windows. `scripts/live-test.sh` uses real clicks, keys and window reading, on one small window made for it. Neither proves that every app works.

## What it can do

| | Status | Now | Still to show |
|---|---|---|---|
| Check before acting | Tested | Right before every click, key, letter, scroll and drag, Fen checks the window, and the item or field in it. Changed, gone, too slow or unreadable means nothing is done. | The same in 10 everyday apps. |
| Click, right-click, double-click | Tested | By item or by place. Open menus can be read and chosen from. | Apps that draw their own menus. |
| Ask only when it matters | Tested | One OK covers one action, never the whole task. Return asks wherever it might send, but not in a plain text document, where it only starts a new line. After a no to a script, Fen may go on by hand, and never asks about another script for that task. | In everyday editors other than TextEdit. |
| Put words in the right place | Tested | Types right after or before words that are already there, starts new lines without pressing Return, and tells the model which line the cursor ended up on. | Pages, Notes and editors inside web pages. |
| Work while you talk | Built | “Open Mail and write to Sam” opens Mail while you're still speaking. Only opening starts early. What you say while it works is done next, in order. One thing at a time: there's one screen. | With a real microphone. |
| Do little things at once | Built | Scrolling, changing tab, going back and zooming need no model, and take about 0.1 to 0.2 seconds in one browser. “Skip that”, “pause” and “go on” steer a job. English only. | By voice, in 10 everyday apps. |
| Use a terminal | Built | Opens a window or tab, and runs commands that only look around, such as `cd`, `ls`, `cat` and `grep`, by itself. Shows you every other line before typing it, once for the line and Return. Never types admin commands, or answers a password or permission question. | In Terminal itself, with Claude Code running. Only a stand-in was tried. |
| Use System Settings | Built | Goes from page to page, searches, and opens lists such as saved networks. One OK for each change. Never on pages about privacy, passwords, users or login items. | More pages on a real Mac, and other languages. |
| Do it like a person | Built | Uses the screen first: apps, menus, sidebars and search, with a pointer that glides and shortcuts shown beside it. If the screen can’t do it, it uses Terminal, where you can watch, and a direct command only as a last resort. | How often the model really goes by the screen. |
| Get unstuck | Built | Opens apps itself. A step that did nothing twice isn't done a third time, and the model is told what else to try. | In everyday apps. |
| Know how it went | Built | Before the answer shows, Fen checks the window once more. If something changed since the last step, such as “Couldn't save”, or nothing could be seen of it, the model hears that and answers again. Knows if the window has changed since your last request, and if text is selected. | That it saves more wrong “done”s than it costs in extra turns, with real models. |
| Scroll, drag, type, press keys | Tested | Scrolls four ways. Stopping lets go of a held button, and typing stops at the letter where the cursor left. | |
| Ask when more than one thing fits | Built | Before archiving, deleting, sending and the like, Fen compares names in the window with what was asked, and asks which. | In 20 tries each in Mail, a browser inbox and Finder, never a guess and one needless question at most. |
| Correct it mid-task | Built | Type a correction while it works, or say one that starts with words like “no”, “wait” or “actually”. The old go ends for good, and one new go starts from the window as it is now. | With Claude and ChatGPT in real apps: nothing of the old plan happens afterwards, and 18 of 20 new goes are right. |
| Watch while it works | Built | Reads the words of the app's front window between steps, follows it to a new window, and notices that you went to another app. Can also notice changes that show only as a picture, if you turn that on. Tells the model with its next step. | In 10 everyday apps, 9 of 10 answers that come 1 to 10 seconds late. The picture part has never run on a real window. |
| See when words aren't enough | Built | Off at first. Up to 3, 6 or 12 pictures for one task, sent only when a step can't be judged by words. A model that takes no pictures goes on with words. | Everything on a real window: it has only run on made-up ones. |
| Know when you mean it | Built | With Keep listening, talk that doesn't sound meant for Fen is sent nowhere. On 40 made-up phrases, 19 of 20 requests got through, and none of 20 others. | The same with a real microphone and a TV on. |
| Speak | Built | Off at first. Uses your Mac's voice, and stops when you talk, type or press Stop. | Whether it hears you over its own voice through real speakers. |
| Show words as the model writes them | Built | Claude Code, ChatGPT, OpenAI, OpenRouter and Ollama. Gemini, and a Claude Code too old for it, answer in one go. An answer that goes beside an item appears there when it's complete. | The first words within half a second of the model's, with real models. |
| More than one display | Built | Places and Fen's own layer are right on displays to the left, above and of other sizes, and Fen comes back when one is unplugged. | A real second display. Only the sums are tested. |

## How it looks

| | Status | Now |
|---|---|---|
| Fen's own pointer | Tested | An arrow in Fen's color goes to what it presses. A ripple shows only after a press went through. Slow, normal or fast. |
| Your hand comes first | Built | Move your mouse and the pointer fades and says it's paused. It goes on half a second after you stop, and checks the window again. |
| Real mouse left alone | Tested | Buttons, links and rows are pressed without it. Drags, double-clicks, and things that can't be pressed any other way borrow it, say so, and put it back. |
| Answers as text | Built | A card under the listening bar, or beside Fen. Black on a dark Mac, white on a light one, with a strong edge if Increase Contrast is on. |
| Words beside an item | Built | Beside what they're about. An arrow only if you ask. Each note has a ×, which shows when you point at it. The rest of the layer lets clicks through. |
| Notes clear of everything | Partial | Clear of their own item, each other and the edges, and Fen steps aside. They can still cover other text. When a job is done, Fen goes back to where you keep it. |

**A second real pointer isn't possible.** macOS has one pointer, and gives apps no public way to add another that other apps respond to. Fen's is a drawing on a layer that clicks pass through. It shows what Fen does and can't click by itself.
We haven't compared it with Skydive side by side, so this isn't a claim that they match.

## Limits of watching between steps

- **One window at a time, in one app.** It follows the app to a new front window three times after a step, then stops. Unless you turn on Notice changes in pictures, what shows only as a picture isn't noticed. Even then it says that something changed, not what, and small changes can slip by.
- **The model hears of it at its next step,** not at once. If it has already decided to finish, it won't hear at all.
- **It reads a few times, not all the time:** first after about half a second, then less and less often, for 30 seconds and 40 looks at most after each step. Something that flashes by between two looks is missed. A window that takes over half a second to read is left alone after two looks. While one look is under way, the next step can wait for it, up to about half a second.
- **“No visible change” is only that.** The press may still have worked. “The window changed” doesn't prove the press did it, either.
- **A step can be held back for nothing.** A new button or box, another title or a lot of new lines counts as a changed window. It costs one more turn. Right after that, an ordinary step goes ahead if its own item is still there, so a page that never stops changing can't block Fen for good.
- **A window that's too slow to check** gets no clicks at all. The model is told, and can look again.
- **Clocks and counters** are learned by watching, so the first change of one can still be reported.

## Limits of correcting it

- **What's done is done.** Nothing is undone. A click or key that has already gone out can't be called back, and a correction a few milliseconds later is too late for it. The new go is told what was finished, and what may have been.
- **A drag** is called off by going back to where it began and letting go there. For most things that changes nothing, but an app that acts while you drag may have acted.
- **Typing** stops between letters or short pieces, so half a sentence can be left in the box.
- **Commands** are told to stop, but whatever they did until then stays. Commands Claude Code runs itself are listed as “may have happened”.
- **The model may still be finishing** the old go in the background for a moment. It can't act or speak through Fen any more, but it can still use some of your plan.
- **Out loud, only plain corrections count,** in English. Anything else you say waits until the job is done, because the microphone also hears other people. A stray voice that says “no, the other one” would count.
- **An open question takes what you type as its answer.** To drop the job instead, type “stop”.
- **It's one new go, not a conversation with the old one.** That costs a fresh look and one more turn of the model.

## Limits of asking which one

It compares words. It doesn't understand them, and it's not a guarantee.

- **It has to have seen the others.** If the message was already open when you asked, nothing shows that there was a second one.
- **Only names on the screen.** Nicknames, and people known only by a picture, can't be matched, so it may ask when it needn't. A name that's in no list at all, such as an address typed into To, isn't checked.
- **English.** Words like “archive”, “both” and “not” are English. In other languages only the model's own judgment and the usual OK are left.
- **Clicks and keys.** Files moved by a command, and drags, aren't compared. Commands that aren't known to be harmless still ask for an OK.
- **Shortcuts the app doesn't name.** A plain letter, such as E in some mail pages, can archive without Fen knowing.
- **The same item, as macOS tells it.** A choice holds only for the same element, with the same name, in the same window. Some lists reuse one element for another row. If that row has the same name too, nothing shows it, unless the order also changed.
- **A moment remains.** Fen reads the window again right before acting, after any question, OK or pause. Between that and the press there are still some milliseconds.
- **It stops rather than guesses.** If the window changed, can't be read, or an answer isn't clear, nothing is done, and the model is told. On a busy page that can take a second try.

## Limits of asking for an OK

- **A plain document** is known by what macOS and the app say: one text in an ordinary window of an app that says it edits text files, every control read, in English, and none that sends, deletes or pays. TextEdit fits. Notes, Mail, chats and everything in a browser don't, so Return still asks there.
- **There's no “allow for this task”.** One yes covers one action, on purpose.
- **A no to a script** counts as a no to the task if the script would have sent, deleted, moved or closed anything, or ran another program. That's judged by English words.

## Limits of pictures

- **What one costs:** about 550 of Claude's tokens for a window 800 points wide, by Claude's published formula. Other models count differently. The model also needs time to look at it.
- **It's a moment, not proof.** A picture shows how the window looks, not that a step did it. It never replaces a check or an OK.
- **Passwords** are covered where the app says there's a password box. An app that draws its own and says nothing would show it.
- **ChatGPT and Claude Code** aren't watched for turning a picture down. Models with an API key and Ollama are, by what their error says.

## Limits of checking before the answer

- **Once for each task,** and it costs one more turn of the model. In apps that say little in words, that's nearly every time.
- **It knows words like “failed”, “sent” and “saved”, in English.** Other late changes count only if the step had shown nothing until then, or if the window changed a lot.

## Limits of listening and speaking

- **It judges words, not voices.** Someone else saying “open the door” can count as a request, and an odd request can be missed. A click on “Was for you” sends that one.
- **English only.** In other languages everything counts, unless Only when I say “Fen” is on.
- **Its own voice.** Fen ignores what it hears of its own answer. If you repeat its words back, it may ignore you too.

## Tests

| | What it does |
|---|---|
| `./scripts/test.sh` | Fen's own code against pretend windows, stand-in models and made-up phrases. Reads and clicks nothing real. |
| `./scripts/live-test.sh` | Fen's own code on a small real window it opens for this, and speed and memory. Uses the mouse for about a minute. Asks for no permission, and skips (77) if Accessibility isn't already allowed, the Mac is locked or someone is using it. |
| `./scripts/preview.sh` | Shows it all in a window of its own, on made-up mail. Esc closes it. |

All leave with 0 only if everything passed.

Not covered: everyday apps, real models, the microphone and speakers, pictures of real windows, and a real second display.
