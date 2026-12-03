# Asking the assistant

The application carries this manual inside it, and an assistant that has read it. Instead of
looking a page up, you can ask — and for a few things, you can ask it to do the work.

![The assistant button](Images/assistant-bubble.png)

## Two ways to open it

**Press F1.** The assistant opens already asking about the screen you are on: on the Leads
board it asks about Leads, on Marketing about Marketing, and so on. It works from anywhere —
inside a list, on a button, in the side menu.

**Click the round button** in the bottom right corner. That opens the assistant with no
question: use it when what you want to know has nothing to do with where you are.

## Asking a question

![An answer](Images/assistant-answer.png)

Type in the box at the bottom — *"how do I export the mailing list"*, *"what happens if I
remove a user"* — and press Enter. The answer comes from the pages of this manual: the
assistant is told to stay inside them, to cite the page it used, and to say when it does not
know rather than invent. The link of the page it cites - the **Source** line under the
answer - opens the whole page inside the assistant.

The conversation stays as you move around the application, and the ↻ button at the top
clears it.

## What it knows beyond this manual

The assistant is also an expert of the work this application is for: B2B sales, the pipeline of
leads, accounts, proposals and invoicing, following a customer up. So it can explain what the
manual takes for granted - whether a proposal needs VAT, how to weigh a pipeline, when to
follow up a proposal nobody answered - and it says when an answer is general practice rather
than something of this application.

How to do something *here* still comes from these pages only: it does not invent a field, a
report or a reminder the application does not have, and when something is missing it says so
and offers the closest thing there is. It also knows today's date and the time, so *"until when
is a proposal valid for 30 days?"* or *"is it too late to call New York?"* get an answer.

## Choosing the assistant

Next to the name in the header there may be a small icon: it is the model that is answering,
and resting the mouse on it shows its name and the model. Only the models you can use are
listed: Claude, Gemini or OpenAI once you have registered their key, a local model once the
configuration points at it. When there is more than one — the cloud service of Anthropic,
Google's Gemini, a model running on this very computer — a click on that icon opens the
list, each with its icon, name and model, and the one you pick answers from the next
question on. The choice is remembered. With only one the icon is just a label, and with
none that has a face there is no icon at all.

## Choosing the language

Left of that icon there is a small round flag: the language the assistant speaks. Click it
and pick another one - English, Italiano, Español, Français, Deutsch, Português, each written
in its own language - and the assistant reloads in it, with the conversation as it was: its
buttons, its messages and its answers are in the new language from the next question on.
Typing `/lang` lists the languages, and `/lang it` (or `/lang italiano`) switches straight
away. The choice is remembered. The assistant answers in the language you picked, whatever
language you write in: pick Italiano to get answers in Italian.

This manual and the application are in English, so in another language the assistant explains
in yours but writes the names of screens and buttons as you see them on the screen - *Save
Proposal*, sometimes with a translation in brackets - so that you can find them. To find the
right pages it first translates your question into English words, with the synonyms the manual
may use: "inserisci una società" is searched as company and account too.

## Keeping an answer

An answer is not only to be read. Move the mouse over one and two small buttons appear
beside it:

| Button | What it does |
| - | - |
| Copy | Puts the answer in the clipboard **with its formatting**: paste it into Word, into an e-mail or into a note and the bold, the lists and the tables are still there. Paste it into a plain text editor and you get clean text |
| Save as PDF | Asks where to put the file and writes it, with the name of the application at the top of every sheet and your name, the date and the page number at the foot |

The same two buttons at the top of the assistant do it for the **whole conversation**,
questions and answers; the ones in the bar of a documentation page do it for **that page**.

You can also simply ask: *"write me a PDF with a summary of what we said"*. The assistant
writes the document and the save dialog opens with it ready.

## Asking it to do things

![Things done by asking](Images/assistant-actions.png)

Four things the assistant knows how to do in this application:

| Ask for | What happens |
| - | - |
| *"open the Marketing screen"* | It switches to that screen |
| *"add Harbor Lane Foods to the accounts"* | It adds the company to the Accounts list |
| *"create a lead for James Carter of Zeus Red, Inc., phone 555 0142, email james.carter@example.com"* | It creates the lead with status **New** and opens its detail window |
| *"prepare a proposal for Gary Orange: 12 hours of consulting at 150 each and 4 licenses at 480 each"* | It opens the proposal draft with the customer and the line items already in, total included |

The company of a lead must be in the Accounts list. Name one that is not there and the
assistant offers to add it first; name one that matches several accounts and it asks you
which one.

### On any window: fill it, press it, find it, change page

Beyond those four, the assistant works on **the window in front of you**, whatever it is - the
detail of a lead, a proposal, one of the screens of the main window:

| Ask for | What happens |
| - | - |
| *"change the phone of this lead to 555 0199"*, *"fill in the e-mail and the city"* | It reads the fields of the window - their labels, their rules, what is in them - and fills the ones you named. A record it starts editing stays in edit: you check it and save |
| *"press Calculate"* | It presses that button, as if you clicked it. A button that saves or confirms is never one it may press |
| *"how many accounts are there?"*, *"go to the account Hera Blue"* | It counts the records of the list in front of you, as it is filtered, or moves the list to the one you named |
| *"go to the Sales page"* | It brings that tab to the front |

It sees what you see: the fields and the buttons that are on the screen and enabled, the tab
that is shown - to fill the fields of another tab it shows that tab first. *"No, leave it"*
undoes what it filled and abandons a record that was not saved. Typing `/skills` lists these
abilities, and `/actions` every action the assistant may use.

### It asks before it writes

Anything that changes data stops and asks first, showing exactly what it is about to do:
what the action does, and under it, one per line, the values the assistant wrote.

![The confirmation](Images/assistant-confirm.png)

**No** is the default button, and the question closes by itself as a No after thirty
seconds. Answer **No** and nothing happens: the assistant is told you refused, says so, and
does not go on with the rest of that request - refuse the company and it will not create
the lead. Opening a screen, reading a window, counting, finding a record and changing page go
ahead without asking, because they change nothing you have not seen.

### It prepares, you decide

![A draft prepared by the assistant](Images/assistant-draft.png)

Notice what the proposal action does **not** do: it fills the draft and leaves it open. The
total is computed, the window is in front of you, and **Preview** and **Save Proposal** are
still yours to press. The same with a new lead: it is created, its window opens, and
correcting what the assistant understood is a normal edit. And the same on any window it
fills: it never saves, and it never moves to another record while one is being edited,
because moving would save it.

## What it sends, and where

The assistant uses Anthropic's Claude, unless the configuration offers other models and you
picked one in the header. The question you type, the name of the screen you are on, the
excerpts of this manual that look relevant and the outcome of any action it runs leave your
machine and reach the service of the model in use - Anthropic, Google, OpenAI - or stay on
it, when the model runs on this computer. So do the earlier messages of the conversation,
and **any file you attach with the paper clip**: in full, with every question, until you
clear the conversation. **Your database does not**: the assistant cannot browse the leads,
the accounts or the proposals, and the documents stored on a lead stay where they are. What it does read is **the window in front of you**, when you ask it to work on it: the
fields of that window and what is in them, the record it found in a list, how many records a
list has - those reach the service of the model like your question does. A password field is
never read.

It needs an API key, and without one the assistant still opens: it answers that the key is
missing, and everything else in the application works as always — the assistant is help, not
a requirement.

## Where the key lives

When the model the assistant is about to use needs a key and has none, a **License
activation** window opens. That is where a real application would ask its licensing service
for the key and keep what comes back; this demo has no service, so it asks you. It has a
field for each service - an Anthropic key (`sk-ant-...`) for Claude, a Google one
(`AIza...`) for Gemini, an OpenAI one (`sk-...`) - and the one of the model in use is in
bold: that is the key it needs now, and you can register the others too while you are at
it. A field left empty changes nothing, and one whose key is already registered says so. It
opens at startup, and again when you switch, in the header, to a model that has no key. A
model running on this computer needs none, and never asks.

What you paste is not stored the way you typed it. It is encrypted with a secret of this
application and written to the Windows registry of your user, under
`HKEY_CURRENT_USER\Software\Ethea\HelpChatAI\CRMDemo\VCL\Configuration` (`...\FMX\...` for
the FireMonkey edition), in the key of the service of that model - the same settings a
`helpchatai.json` would hold, as keys and values:

```
...\CRMDemo\VCL\Configuration\Claude
    ApiKeyEncrypted    REG_SZ    enc:WMilAglKvAgz...
```

The model and the language you pick, and where the window and the bubble of the assistant
were, are kept next to it, under `State` and `Ui`.

The window only shows up when no key can be found at all. Before asking, the demo looks at
`%APPDATA%\HelpChatAI\helpchatai.json` (shared by every HelpChatAI application), at a
`helpchatai.json` next to the executable, at the registry key above, at `helpchatai.json` in
`%APPDATA%\VCL_CRMDemo` or `%APPDATA%\FMX_CRMDemo` (where earlier versions of the demo wrote
the key) and at the environment variable of the service (`ANTHROPIC_API_KEY`,
`GEMINI_API_KEY`, `OPENAI_API_KEY`) — a key written in clear in any of them keeps working.
On a shared computer an administrator can write the same keys under
`HKEY_LOCAL_MACHINE\Software\Ethea\HelpChatAI\CRMDemo\VCL\Configuration`: what is there wins
over everything else, for every user.

Encrypting it is worth something: the configuration file can be copied, backed up or shown
on a screen without giving the key away. It is not a vault, and the demo says so in the
first lines of `CRM Demo\common\uAppSecret.pas` — the passphrase travels inside the
executable, so whoever owns the machine can get it out. An application that needs more asks
its own server for the secret, or lets the key stay on a HelpChatAI server and never reach
the client at all.

## When it does not know

If no page fits, it says so rather than inventing an answer. Two things usually help: ask with
the words the application uses on screen (*proposal*, *lead*, *account*), and ask one thing at
a time.
