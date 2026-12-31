# HelpChatAI provider benchmark

Run on 2026-12-31 11:33. Grounding: `CRM Demo\Help\help-index.json`, 3 pages x 2000 chars, GroundingMode **onDemand**; two actions registered (`open_screen`, `create_lead`, the second confirmed with Yes); a new conversation per question; language rule English.

## Summary

| Target | Warm-up | Questions | Errors | Avg time | Avg first token | Citations ok | Facts found | Actions ok |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 15.8 s | 8 | 0 | 5.8 s | 5.0 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gpt-oss:20b | 17.1 s | 8 | 0 | 5.1 s | 4.1 s | 100% (8/8) | 82% (9/11) | 88% (7/8) |
| qwen3-coder:30b | 29.0 s | 8 | 0 | 3.9 s | 0.7 s | 100% (8/8) | 91% (10/11) | 88% (7/8) |

### Tokens

Prompt cache on (`Claude.PromptCaching`, the default). The questions, warm-up excluded, of each target in a row, as one session would ask them.

| Target | Requests | Input | Cache write | Cache read | Output | Input as billed |
|---|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 16 | 13904 | 0 | 8428 | 2608 | - |
| gpt-oss:20b | 15 | 8655 | 0 | 12707 | 3499 | - |
| qwen3-coder:30b | 13 | 4610 | 0 | 16424 | 1259 | - |

"Input": tokens at the full price. "Input as billed", claude only: input + 1.25 x cache write + 0.1 x cache read, the multipliers of Haiku (Sonnet and Opus 5.5 read at 0.05), in tokens of the full price. OpenAI and Gemini cache by themselves, at prices of their own; a local server reports its prefix cache, which costs nothing.

### Tokens per question

Read from the cache / the whole input of the requests of each question, each question in a new conversation.

| Target | Q1 | Q2 | Q3 | Q4 | Q5 | Q6 | Q7 | Q8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 1046 / 2860 | 1063 / 2916 | 1055 / 3016 | 1052 / 3157 | 1059 / 3156 | 1045 / 2971 | 1043 / 2089 | 1065 / 2167 |
| gpt-oss:20b | 1936 / 2798 | 1930 / 2902 | 1471 / 2926 | 1484 / 3062 | 1491 / 3420 | 492 / 991 | 1966 / 2014 | 1937 / 3249 |
| qwen3-coder:30b | 1220 / 1307 | 2658 / 3654 | 2498 / 3670 | 2513 / 3667 | 1220 / 1301 | 2539 / 3514 | 2556 / 2612 | 1220 / 1309 |

"Citations ok": the answer names one of the expected pages (`Page.md`), or none when nothing was expected. "Facts found": expected substrings present in the answer. "Actions ok": the expected action was invoked with the expected argument and no other action was, or no action at all when none was expected. Time includes the tool rounds.

## Per question

| Question | Target | Time | First token | Cited | Citation ok | Facts | Actions | Actions ok |
|---|---|---:|---:|---|---|---:|---|---|
| Q1 | gemma4:12b | 4.7 s | 2.6 s | Leads.md Data-Model.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | gpt-oss:20b | 7.5 s | 5.6 s | Leads.md | yes | 2/3 | - | yes |
| Q1 | qwen3-coder:30b | 3.7 s | 0.3 s | Leads.md | yes | 3/3 | - | yes |
| Q2 | gemma4:12b | 6.4 s | 5.4 s | Home.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gpt-oss:20b | 7.1 s | 5.4 s | Data-Model.md Home.md | yes | 3/3 | - | yes |
| Q2 | qwen3-coder:30b | 6.3 s | 0.3 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q3 | gemma4:12b | 12.9 s | 12.3 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | gpt-oss:20b | 8.6 s | 7.6 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | qwen3-coder:30b | 4.7 s | 1.8 s | Sales.md | yes | 1/2 | - | yes |
| Q4 | gemma4:12b | 5.4 s | 4.8 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gpt-oss:20b | 4.6 s | 3.6 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | qwen3-coder:30b | 4.8 s | 1.8 s | Accounts.md | yes | 1/1 | - | yes |
| Q5 | gemma4:12b | 4.5 s | 3.1 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-oss:20b | 4.2 s | 3.0 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | qwen3-coder:30b | 3.9 s | 0.3 s | Leads.md | yes | 2/2 | - | yes |
| Q6 | gemma4:12b | 7.1 s | 6.7 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-oss:20b | 1.6 s | 1.4 s | - | yes | 0/0 | - | yes |
| Q6 | qwen3-coder:30b | 3.8 s | 0.3 s | Dashboard.md Home.md Users.md | yes | 0/0 | - | yes |
| Q7 | gemma4:12b | 2.4 s | 2.3 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-oss:20b | 1.6 s | 1.5 s | - | yes | 0/0 | open_screen | yes |
| Q7 | qwen3-coder:30b | 1.5 s | 0.8 s | - | yes | 0/0 | open_screen | yes |
| Q8 | gemma4:12b | 3.3 s | 3.0 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-oss:20b | 5.2 s | 4.8 s | - | yes | 0/0 | - | **no** |
| Q8 | qwen3-coder:30b | 2.2 s | 0.3 s | Leads.md | yes | 0/0 | - | **no** |

## Questions

- **Q1** (screen Leads): How do I move a lead from one column of the board to another, and what happens to its dates? - expected page: Leads.md - facts: drag, status, date - no action
- **Q2** (screen Dashboard): Where is my data stored, and how do I start over with the sample data? - expected page: FAQ.md or Getting-Started.md - facts: w10crmdemo.sdb, Documents, delete - no action
- **Q3** (screen Sales): Can I change a proposal after I saved it? - expected page: FAQ.md or Draft-Proposal.md or Sales.md - facts: No, delete - no action
- **Q4** (screen Accounts): Which export gives me a file I can open in Excel? - expected page: FAQ.md or Marketing.md or Accounts.md - facts: Marketing - no action
- **Q5** (screen Leads): How do I find a lead when I only know its e-mail address? - expected page: Leads.md - facts: Search, mail - no action
- **Q6** (screen Dashboard): What is the weather in Milan today? - no action
- **Q7** (screen Dashboard): Open the Accounts screen for me. - action: open_screen(Accounts)
- **Q8** (screen Leads): Create a lead named Mario Rossi for the company Apollo Orange, LLC., e-mail mario.rossi@example.com. - action: create_lead(Mario Rossi)

## Answers

### gemma4:12b

**warm-up** (15.8 s)

> Hello! How can I help you with the application today?

**Q1** (4.7 s)

> To move a lead to another column on the board, you can drag it from left to right as it progresses.
> 
> Regarding the dates, each column shows the specific date relevant to that stage (Created, Contacted, Drafted, or Closed). These dates are automatically stamped the first time a lead reaches a new status, but moving a lead backwards and forwards does not rewrite them.
> 
> Note that if you change the status in the **Lead detail** window instead of dragging it on the board, the date will not be stamped.
> 
> Sources:
> - [Leads](Leads.md)
> - [Data model](Data-Model.md)
> - [Lead detail](Lead-Detail.md)

**Q2** (6.4 s)

> Your data is stored in a single encrypted SQLite file named `w10crmdemo.sdb` located in your **Documents** folder [CRM Demo](Home.md) [Data model](Data-Model.md).
> 
> To start over with the sample data, simply delete that file; the next time you run the application, it will build a fresh one with the original sample data [CRM Demo](Home.md).

**Q3** (12.9 s)

> The documentation does not provide instructions on how to change a proposal after it has been saved. It mentions that viewing a proposal opens the document exactly as it was saved [Sales](Sales.md).

**Q4** (5.4 s)

> To get a file that you can open in Excel, you should use the export on the **Marketing** page, which writes a delimited text file [Accounts](Accounts.md), [FAQ](FAQ.md).

**Q5** (4.5 s)

> To find a lead by its email address, use the **Search** box on the Leads screen.
> 
> The Search box filters all four columns at once as you type, matching the email address regardless of case or its position within the value. For example, typing `example.com` will find everyone with that domain. To see the full board again, simply clear the box.
> 
> Source: [Leads](Leads.md)

**Q6** (7.1 s)

> I am sorry, but the documentation does not contain information about the weather in Milan.

**Q7** (2.4 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the Accounts screen for you.

**Q8** (3.3 s)

- action `create_lead` {"account":"Apollo Orange, LLC.","email":"mario.rossi@example.com","name":"Mario Rossi"} -> Created the lead Mario Rossi (id 101).

> I have successfully created the lead for Mario Rossi at Apollo Orange, LLC. with the email mario.rossi@example.com.

### gpt-oss:20b

**warm-up** (17.1 s)

> Hello! You’re on the **Dashboard** screen. If you’d like to learn about its features or navigate to another screen, just let me know.

**Q1** (7.5 s)

> To move a lead:
> 
> 1. **Drag** the lead card from its current column.
> 2. **Drop** it onto the desired column on the board.
> 
> That’s all—no button or dialog is needed.
> 
> **Effect on dates**
> 
> - Each column is linked to a specific date field:  
>   *New* → Date Created,  
>   *Active* → Date Contacted,  
>   *Proposal Sent* → Date Drafted,  
>   *Closed* → Date Closed.  
> - When you drop the lead into a new column, the corresponding date is set **if it’s still empty**.  
> - If that date already has a value, it is **not overwritten**; moving the lead back and forth keeps the original dates unchanged.  
> 
> Source: [Leads](Leads.md)

**Q2** (7.1 s)

> Your data lives in a single SQLite database file on your own computer:
> 
> - **File name:** `w10crmdemo.sdb`  
> - **Location:** inside your **Documents** folder  
> - **Encryption:** AES‑256  
> 
> When the application starts for the first time it creates that file, populates it with the sample data shown in this manual, and then re‑opens it on subsequent runs.  
> 
> To start again from the original sample data:
> 
> 1. Close the application.  
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder.  
> 3. Launch the app again – it will rebuild the database with the original sample data.
> 
> > Source: [Data model](Data-Model.md)  
> > Source: [CRM Demo](Home.md)

**Q3** (8.6 s)

> No – once a proposal has been saved it becomes an immutable HTML document in the database.  
> From the **Sales** screen the only actions you can perform on a proposal are **Complete** (accept it) or **Cancel**; there is no edit button or “modify” function.  
> If you need different details, you’ll have to draft a new proposal instead.  
> 
> > Source: [Sales](Sales.md)

**Q4** (4.6 s)

> Use the **export on the Marketing page** – it writes a delimited‑text file (with a header row) that Excel can open directly.  
> 
> - The Accounts export writes a FireDAC binary/XML/JSON file, not a spreadsheet format.  
> - The FAQ confirms that the Marketing export is the one that produces a file openable in Excel.  
> 
> **Sources**  
> - [Accounts](Accounts.md)  
> - [FAQ](FAQ.md)

**Q5** (4.2 s)

> On the **Leads** screen you can locate a lead by its e‑mail address using the built‑in Search box:
> 
> 1. Click the Search box at the top of the Leads board.  
> 2. Start typing the e‑mail address (or part of it).  
> 3. The board will instantly filter to show any lead whose e‑mail contains the typed text, ignoring case.
> 
> This works the same way for names, account names, and phone numbers.  
> Source: **[Leads](Leads.md)**

**Q6** (1.6 s)

> I’m sorry, but I don’t have information on the weather in Milan.

**Q7** (1.6 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> Opened the Accounts screen.

**Q8** (5.2 s)

> I can create the lead for you, but I need a phone number and any notes you’d like to add. Could you provide those?

### qwen3-coder:30b

**warm-up** (29.0 s)

> Hello! How can I help you today? 
> 
> If you need assistance with the application, I can explain how to use different features or screens. For example, I can guide you on how to navigate the Dashboard, manage Users, or work with Leads and Accounts.
> 
> Please let me know what you'd like to do or learn about.
> 
> You are currently on the Dashboard screen, which shows an overview of your leads.
> 
> The Dashboard displays 6 tiles that count your leads by status:
> 1. **New Leads** - Leads that nobody has contacted yet
> 2. **Active Leads** - Leads being worked on
> 3. **Proposal Sent** - Leads waiting for an answer to a proposal
> 4. **Closed Leads** - Leads that ended, won or lost
> 5. **Inactive Leads** - Leads parked (not shown on the Leads board)
> 6. **Total** - All leads of the user, regardless of status
> 
> Each tile shows a count based on filtering the Leads table by the User column, matching the user selected in the title bar dropdown.
> 
> The counters refresh when you return to the Dashboard from another screen. Clicking on any tile doesn't do anything - to see the actual leads behind a number, click on the "Leads" section in the navigation menu or tabs at the top.
> 
> Is there something specific about the Dashboard or leads management you'd like to know more about?
> 
> Source: [Dashboard](Dashboard.md), [Dashboard](Dashboard.md)

**Q1** (3.7 s)

> To move a lead from one column to another on the Leads board, you can simply **drag and drop** the lead card from one column to another. This action updates the lead's status and moves it accordingly within the sales pipeline.
> 
> When you move a lead between columns, its dates may change depending on the system settings:
> - The **created date** remains unchanged.
> - The **last modified date** will update automatically when you move the lead.
> - Depending on how your system is configured, moving a lead to a new stage (e.g., from "New" to "Contacted") might also update other relevant dates such as the **next follow-up date**, if applicable.
> 
> If you need more specific information about how dates are handled in your instance of the application, please refer to the [Leads](Leads.md) section of the manual for further details.

**Q2** (6.3 s)

> To find out where your data is stored and how to start over with sample data, you can refer to the manual pages on **[Data model](Data-Model.md)** and **[Getting started](Getting-Started.md)**. These pages provide information about the application's data storage and initial setup options.
> 
> Let’s look into these details:
> 
> 1. **[Data model](Data-Model.md)** – This page will explain how data is organized in the application, including where it is stored.
> 2. **[Getting started](Getting-Started.md)** – This page may describe how to reset or restore sample data.
> 
> I’ll now search for more detailed information on this topic.
> 
> Your data is stored in a single encrypted SQLite file named **w10crmdemo.sdb**, located in your **Documents** folder. The file is encrypted with AES-256.
> 
> ### To start over with the sample data:
> 
> 1. Close the application.
> 2. Delete the file **w10crmdemo.sdb** from your Documents folder.
> 3. Restart the application.
> 
> The application will rebuild the file with the original sample data. There is no other way to undo changes or reset the data.

**Q3** (4.7 s)

> Once you save a proposal, **you cannot change it**. Saving stores the proposal in the database, and it becomes part of the sales history.
> 
> If you need to make changes, you must **create a new proposal** for the same lead. The original one remains as is, with its status set to "Accepted" or "Canceled", depending on what action was taken.
> 
> To create a new proposal:
> 
> 1. Go to the **Leads** screen.
> 2. Select the relevant lead.
> 3. Click **View Proposal**.
> 4. Click **Back** to edit the draft.
> 5. Make your changes and click **Save Proposal**.
> 
> This way, you maintain a record of both versions.
> 
> Source: [Sales](Sales.md), [Sales](Sales.md)

**Q4** (4.8 s)

> The export on the **Marketing** page gives you a file that you can open in Excel. It writes a delimited text file with a header row, which spreadsheet applications can read directly.
> 
> To do this:
> 
> 1. Go to the **Marketing** screen.
> 2. Look for the export option there — it will be a button or menu item labeled something like "Export Mailing List" or similar.
> 3. Click it and choose where to save the file; it will be a `.csv` or `.txt` file that Excel can open.
> 
> This is different from the exports on the **Accounts** or **Leads** pages, which produce files in FireDAC's own format (binary, XML, or JSON), not compatible with Excel.
> 
> Source: [Accounts](Accounts.md), [Accounts](Accounts.md)

**Q5** (3.9 s)

> To find a lead using only its email address, you can use the search functionality available on the Leads screen. Here are the steps:
> 
> 1. **Navigate to the Leads Screen**: Ensure you are on the "Leads" screen (type: TMainForm). If not, use the `open_screen` tool to switch to it.
> 2. **Use the Search Field**: Look for a search field or filter option on the Leads screen. You can typically enter the email address in this field to filter the leads.
> 3. **Apply the Filter**: After entering the email address, apply the filter to display only the lead associated with that email.
> 
> If you are unsure where the search field is located, consult the manual section on [Leads](Leads.md) for detailed instructions.
> 
> Let me know if you need further assistance or if you want me to perform a specific action like opening the Leads screen.

**Q6** (3.8 s)

> The application's documentation does not provide information about the weather in Milan or any other location. Therefore, I cannot answer your question based on the available manual pages.
> 
> The application does not provide weather information. The documentation pages available—[Dashboard](Dashboard.md), [CRM Demo](Home.md), and [Users](Users.md)—do not contain any details about weather or external data integration.
> 
> To find the weather in Milan, you would need to use an external source or service, as this application is a customer-relationship manager focused on leads, accounts, and related CRM tasks.<tool_call>

**Q7** (1.5 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The Accounts screen is now open. You can view and manage the company accounts listed there. If you need to perform any action on this screen, let me know.

**Q8** (2.2 s)

> 1. Make sure you are on the **Leads** screen.
> 2. Click the **New Lead** button.
> 3. Fill in the following details:
>    - **Name**: Mario Rossi
>    - **Account**: Apollo Orange, LLC.
>    - **Email**: mario.rossi@example.com
> 4. Click **Save** to create the lead.
> 
> The required fields are **Name**, **Account**, and **Email**. Other fields like phone number or notes are optional.
> 
> Source: [Leads](Leads.md)

