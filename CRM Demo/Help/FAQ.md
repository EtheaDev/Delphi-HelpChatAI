# FAQ

## Where is my data?

In `w10crmdemo.sdb`, in your **Documents** folder. It is a SQLite database encrypted with
AES-256, and it is the only thing the CRM itself writes — there is no settings file and no
registry key. The assistant keeps its own data apart: the conversation in a file under
`%APPDATA%`, in a folder named after the program; the model and the language you picked, the
place of its window and the encrypted key in the registry of your user, under
`HKEY_CURRENT_USER\Software\Ethea\HelpChatAI\CRMDemo`.

## How do I start over with the sample data?

Close the application, delete `w10crmdemo.sdb`, start it again. The file is rebuilt with the
original leads, accounts and proposals.

## Why did all my leads disappear?

Almost certainly the **user drop-down** in the title bar changed. Nearly every list is
filtered by it. Put it back on the user that owns the records — `CRMUser` in the sample data.

If the user itself was removed from the [Users](Users.md) page, its records are still in the
database but nothing can see them: create a user with exactly the same name and they come
back.

## Can two people use it at the same time?

No. The database is a file on your machine and the application opens it for itself. The
users in the application are labels for filtering, not accounts on a server.

## Does the user drop-down protect anything?

No. There is no password, and anybody can switch user from the title bar. It organizes
work, it does not secure it.

## Why is the total of my proposal $0.00?

Because the draft has no line items yet, or because the row you typed has not been confirmed.
Press `✓` under the grid, or move to another row: the total recomputes as soon as the row is
posted.

## Why is the amount written with a dot when my computer uses a comma?

On purpose. The invoice is an English document, so its amounts are written the English way —
`$1,234.50` — whatever the regional settings of the machine are. What you type in the draft,
and what you see in the **Total** box, follows your own settings.

## Can I change a proposal after saving it?

No. The document is stored as it was generated. You can mark it *Accepted* or *Canceled*, but
not edit it, and the lead cannot be given a second one. To redo a proposal, delete the
existing one from the [Sales](Sales.md) list with the navigator and create a new one.

## Why does a lead stay in its column after I accept its proposal?

Because **Complete** and **Cancel** act on the proposal, not on the lead. Moving the lead to
*Closed* is a separate decision — drag it on the [board](Leads.md).

## Which export should I use?

The one on the [Marketing](Marketing.md) page: it writes a delimited text file with a header
row, which a spreadsheet opens directly. The exports on the Accounts and Leads pages write
FireDAC's own format, meant to be read back by this application.

## Does the assistant need an internet connection?

Yes, and an API key: it uses Anthropic's Claude, or another model the configuration offers.
The first time, the application asks you for the key and keeps it, encrypted, in the
registry; you can also put it in `helpchatai.json` under `%APPDATA%\HelpChatAI`. Only a model running on this computer needs
neither. Without a key the assistant opens and says the key is missing, and the
rest of the application works exactly as before — see
[Asking the assistant](Assistant.md).

## Does my data leave the machine when I use the assistant?

Your question, the name of the screen you are on, the excerpts of this manual that look
relevant and the outcome of any action it runs. When you ask it to work on a window - fill
it, find a record, count a list - also the fields of that window and what is in them, the
record found, the count. **Not the database**: the assistant cannot browse the leads, the
accounts or the proposals, the documents stored on a lead are never sent, and a password
field is never read. A file you attach to the chat with the paper clip is another matter: it
is sent in full, with every question, until you clear the conversation.

## Can the assistant change my data?

Only in the ways listed in [Asking the assistant](Assistant.md): the actions of this
application, and filling the window in front of you or pressing one of its buttons. Whatever
writes something stops and asks first, showing what it is about to do. It never saves - a
record it fills stays in edit until you save it - and never presses a button that saves.

## Can I attach a big file to a lead?

It will work, but the file goes **inside** the database, so the `.sdb` grows by that much and
every backup carries it. Also, the document name is stored in a 20-character field: longer
file names are cut.

## Why are the icons hard to see when I change style?

They are white images. They are made for a dark background: the three styles shipped with
this build — SlateGray, Dark and Blue — all work. A light style would wash them out.

## Is this a product?

No, it is a demonstration of VCL controls — the split view, the relative and card panels, the
calendar view, LiveBindings over FireDAC, styles, scaling. Read [Known
limitations](ToDo.md) before using any of it as a starting point.
