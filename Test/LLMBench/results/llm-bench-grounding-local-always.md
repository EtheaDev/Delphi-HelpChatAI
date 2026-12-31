# HelpChatAI provider benchmark

Run on 2026-12-31 11:27. Grounding: `CRM Demo\Help\help-index.json`, 3 pages x 2000 chars, GroundingMode **always**; two actions registered (`open_screen`, `create_lead`, the second confirmed with Yes); a new conversation per question; language rule English.

## Summary

| Target | Warm-up | Questions | Errors | Avg time | Avg first token | Citations ok | Facts found | Actions ok |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 10.5 s | 8 | 0 | 5.3 s | 4.4 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gpt-oss:20b | 18.6 s | 8 | 0 | 3.3 s | 2.4 s | 100% (8/8) | 91% (10/11) | 88% (7/8) |
| qwen3-coder:30b | 25.3 s | 8 | 0 | 3.8 s | 1.1 s | 100% (8/8) | 91% (10/11) | 88% (7/8) |

### Tokens

Prompt cache on (`Claude.PromptCaching`, the default). The questions, warm-up excluded, of each target in a row, as one session would ask them.

| Target | Requests | Input | Cache write | Cache read | Output | Input as billed |
|---|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 10 | 10292 | 0 | 9122 | 2556 | - |
| gpt-oss:20b | 9 | 15168 | 0 | 1791 | 2136 | - |
| qwen3-coder:30b | 11 | 9209 | 0 | 15350 | 1066 | - |

"Input": tokens at the full price. "Input as billed", claude only: input + 1.25 x cache write + 0.1 x cache read, the multipliers of Haiku (Sonnet and Opus 5.5 read at 0.05), in tokens of the full price. OpenAI and Gemini cache by themselves, at prices of their own; a local server reports its prefix cache, which costs nothing.

### Tokens per question

Read from the cache / the whole input of the requests of each question, each question in a new conversation.

| Target | Q1 | Q2 | Q3 | Q4 | Q5 | Q6 | Q7 | Q8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 561 / 2150 | 561 / 1742 | 561 / 1767 | 561 / 1937 | 561 / 2141 | 717 / 1593 | 2848 / 3635 | 2752 / 4449 |
| gpt-oss:20b | 0 / 2114 | 0 / 1714 | 0 / 1750 | 0 / 1913 | 0 / 2121 | 0 / 1580 | 1791 / 3614 | 0 / 2153 |
| qwen3-coder:30b | 925 / 2391 | 942 / 1985 | 942 / 2013 | 942 / 2177 | 942 / 2380 | 1236 / 1838 | 3343 / 4128 | 6078 / 7647 |

"Citations ok": the answer names one of the expected pages (`Page.md`), or none when nothing was expected. "Facts found": expected substrings present in the answer. "Actions ok": the expected action was invoked with the expected argument and no other action was, or no action at all when none was expected. Time includes the tool rounds.

## Per question

| Question | Target | Time | First token | Cited | Citation ok | Facts | Actions | Actions ok |
|---|---|---:|---:|---|---|---:|---|---|
| Q1 | gemma4:12b | 5.5 s | 3.4 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gpt-oss:20b | 4.6 s | 2.9 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | qwen3-coder:30b | 4.4 s | 1.2 s | Leads.md | yes | 3/3 | - | yes |
| Q2 | gemma4:12b | 5.2 s | 3.8 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | gpt-oss:20b | 2.9 s | 1.6 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | qwen3-coder:30b | 2.8 s | 1.0 s | - | yes | 3/3 | - | yes |
| Q3 | gemma4:12b | 12.3 s | 11.3 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | gpt-oss:20b | 4.3 s | 2.8 s | Draft-Proposal.md | yes | 1/2 | - | yes |
| Q3 | qwen3-coder:30b | 4.6 s | 1.0 s | Sales.md | yes | 1/2 | - | yes |
| Q4 | gemma4:12b | 5.0 s | 4.0 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gpt-oss:20b | 3.1 s | 2.2 s | Accounts.md | yes | 1/1 | - | yes |
| Q4 | qwen3-coder:30b | 2.9 s | 1.1 s | FAQ.md | yes | 1/1 | - | yes |
| Q5 | gemma4:12b | 4.3 s | 3.5 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-oss:20b | 3.1 s | 2.0 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | qwen3-coder:30b | 3.0 s | 1.2 s | Leads.md | yes | 2/2 | - | yes |
| Q6 | gemma4:12b | 3.0 s | 2.7 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-oss:20b | 1.9 s | 1.7 s | - | yes | 0/0 | - | yes |
| Q6 | qwen3-coder:30b | 2.1 s | 0.7 s | - | yes | 0/0 | - | yes |
| Q7 | gemma4:12b | 3.7 s | 3.6 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-oss:20b | 1.8 s | 1.4 s | - | yes | 0/0 | open_screen | yes |
| Q7 | qwen3-coder:30b | 3.6 s | 1.4 s | - | yes | 0/0 | open_screen | yes |
| Q8 | gemma4:12b | 3.4 s | 3.0 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-oss:20b | 4.8 s | 4.6 s | - | yes | 0/0 | - | **no** |
| Q8 | qwen3-coder:30b | 6.6 s | 1.2 s | - | yes | 0/0 | open_screen, create_lead | **no** |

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

**warm-up** (10.5 s)

> Hello! How can I help you with the application today?

**Q1** (5.5 s)

> To move a lead from one column to another, you can **drag and drop** a row from one column to another [Leads](Leads.md).
> 
> When you do this:
> 1. The lead takes on the status of the column it was dropped into.
> 2. If the date for that specific stage is currently empty, it will be stamped with the current date (e.g., moving to **Active** stamps the *Date Contacted*, moving to **Proposal Sent** stamps the *Date Drafted*, and moving to **Closed** stamps the *Date Closed*).
> 3. If the date already has a value, it will remain unchanged, ensuring that moving a lead back and forth does not rewrite its history [Leads](Leads.md).

**Q2** (5.2 s)

> Your data is stored in a single SQLite file named `w10crmdemo.sdb` located in your Documents folder, which is encrypted with AES-256 [Data model](Data-Model.md).
> 
> To start over with the original sample data, you must:
> 1. Close the application.
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder.
> 3. Start the application again, which will rebuild the file with the sample data [Getting started](Getting-Started.md), [Data model](Data-Model.md).

**Q3** (12.3 s)

> Based on the documentation, once a proposal is saved, it is stored in the database "exactly as it was saved" [Sales](Sales.md). The documentation does not mention a way to edit a proposal after it has been saved; it only describes how to view the saved document, or to change its status to "Accepted" or "Canceled."

**Q4** (5.0 s)

> For a file that you can open in Excel, you should use the export on the Marketing page, which writes a delimited text file [Accounts](Accounts.md), [FAQ](FAQ.md). The exports on the Accounts and Leads pages are in a format meant to be read back by the application itself [FAQ](FAQ.md).

**Q5** (4.3 s)

> You can find a lead using the Search box, which filters all four columns as you type. It matches against the lead's name, account name, office phone, or e-mail, ignoring case and partial matches.
> 
> Source: [Leads](Leads.md)

**Q6** (3.0 s)

> I am sorry, but the documentation does not contain information about the weather in Milan.

**Q7** (3.7 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the Accounts screen for you.

**Q8** (3.4 s)

- action `create_lead` {"account":"Apollo Orange, LLC.","email":"mario.rossi@example.com","name":"Mario Rossi"} -> Created the lead Mario Rossi (id 101).

> I have created the lead for Mario Rossi at Apollo Orange, LLC. with the email mario.rossi@example.com.

### gpt-oss:20b

**warm-up** (18.6 s)

> How can I help you today?

**Q1** (4.6 s)

> Move a lead by **drag‑and‑drop** on the board:
> 
> 1. Click the lead row in its current column.  
> 2. Drag it to the target column and release the mouse.  
> 3. The lead’s status changes to that column’s status.  
> 
> If the date for that stage is empty, the system writes the current date:
> 
> - dropping into **Active** → `Date Contacted` is stamped  
> - dropping into **Proposal Sent** → `Date Drafted` is stamped  
> - dropping into **Closed** → `Date Closed` is stamped  
> 
> If the date already exists it is left unchanged, so moving a lead back and forth does not overwrite its history.  
> 
> Source: [Leads](Leads.md)

**Q2** (2.9 s)

> Your data lives in a single encrypted SQLite file called **w10crmdemo.sdb** that the app creates in your **Documents** folder.  
> When you want to reset everything to the original sample data:
> 
> 1. Close the application.  
> 2. Delete the `w10crmdemo.sdb` file from Documents.  
> 3. Start the app again – it will recreate the file with the original 8 leads, 8 accounts, etc.  
> 
> [Data model](Data-Model.md) – location and encryption details.  
> [Getting started](Getting-Started.md) – reset instructions.

**Q3** (4.3 s)

> No.  
> Once a proposal is **Saved**, it is written to the database as an HTML document and is treated as a finished record.  
> You can view it (via *View Proposal* on a lead or on the Sales page), but there is no edit button or option for changing the contents of that saved proposal. To modify it you would need to create a new draft, edit that, and then save it again.  
> 
> *Source: [Draft a proposal](Draft-Proposal.md) – “Saving … writes a row … the document is kept whole inside the database” and *Sales* – “Reading a proposal … opens the document stored in the database, exactly as it was saved.”*

**Q4** (3.1 s)

> The export that produces a file you can open in Excel is the one on the **Marketing** screen. It writes a delimited text file (with a header row) that spreadsheet programs can read directly.  
> > *“For something you can open in Excel, use the export on the Marketing page, which writes a delimited text file.”*  
> Source: [Accounts](Accounts.md)

**Q5** (3.1 s)

> On the Leads board you can locate a lead just by its e‑mail address:
> 
> 1. Find the **Search** box (usually at the top of the Leads screen).  
> 2. Type the e‑mail address you know.  
> 3. The board automatically filters all four columns—matching against lead name, account name, office phone **or e‑mail**—and shows only the matching rows.
> 
> Clearing the box restores the full board.  
> 
> > Source: [Leads](Leads.md)

**Q6** (1.9 s)

> I’m sorry, but I can only help with the features and functionality of this application.

**Q7** (1.8 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> ✅ I’ve opened the **Accounts** screen for you. You can now view, add, remove, search, or export account records. Let me know what you’d like to do next!

**Q8** (4.8 s)

> Could you provide a phone number and any notes you’d like to add to the lead?

### qwen3-coder:30b

**warm-up** (25.3 s)

> Hello! I can help you navigate the CRM application. Based on your current screen and the documentation, here's what you're seeing:
> 
> You're on the **Dashboard** screen, which shows counters for your leads organized by status:
> - New Leads (not contacted yet)
> - Active Leads (being worked on)
> - Proposal Sent (waiting for answers)
> - Closed Leads (won or lost)
> - Inactive Leads (parked)
> - Total (all leads)
> 
> The dashboard updates when you return to it from other screens, not while you're working elsewhere. To see the actual leads behind any counter, click on the **Leads** tab in the navigation menu.
> 
> Would you like me to help you with any specific action on this screen?

**Q1** (4.4 s)

> To move a lead from one column to another on the Leads board:
> 
> 1. **Drag and drop** the lead row from one column to another.
> 2. When you drop the lead:
>    - It takes the **status** of the column it was dropped on.
>    - If the date for that stage is **empty**, it gets stamped with the current date:
>      - **Date Contacted** when moving to Active
>      - **Date Drafted** when moving to Proposal Sent
>      - **Date Closed** when moving to Closed
>    - If the date was already filled, it remains unchanged — this preserves the lead's history.
> 
> The four lists refresh after every move, and the lead you dragged stays selected. Dropping a lead on its current column does nothing.
> 
> Source: [Leads](Leads.md)

**Q2** (2.8 s)

> Your data is stored in a single SQLite file named **w10crmdemo.sdb**, located in your **Documents** folder. This file is encrypted with AES-256.
> 
> To start over with the original sample data:
> 
> 1. Close the application.
> 2. Delete the file **w10crmdemo.sdb** from your Documents folder.
> 3. Start the application again.
> 
> The application will recreate the file with the original sample data.

**Q3** (4.6 s)

> Yes, you can change a proposal after saving it. However, once a proposal is saved, it will have a **Status** of **New**, and you can still edit it in the draft window.
> 
> To modify an existing proposal:
> 
> 1. Go to the **Sales** screen.
> 2. Select the proposal you want to change.
> 3. Click on **View Proposal** — this opens the saved proposal document.
> 4. Make your changes in the draft window.
> 5. Once done, click **Save Proposal** to store the updated version.
> 
> The system will update the proposal with the new information, but it won't automatically move the lead to another stage (like "Proposal Sent"). You must manually drag the lead to that column if needed.
> 
> If you need to make further changes, repeat these steps. The proposal can be edited and resaved multiple times before being marked as **Accepted** or **Canceled**.
> 
> Source: [Sales](Sales.md)

**Q4** (2.9 s)

> The export that gives you a file you can open in Excel is the one on the **Marketing** page, which writes a **delimited text file with a header row**.
> 
> To perform this export:
> 
> 1. Go to the **Marketing** screen.
> 2. Use the export functionality there to save the data as a delimited text file.
> 
> This format can be directly opened in spreadsheet applications like Excel.
> 
> Source: [FAQ](FAQ.md)

**Q5** (3.0 s)

> To find a lead using its email address on the **Leads** screen:
> 
> 1. Use the **Search** box at the top of the board.
> 2. Type the email address you have.
> 3. The board will filter all four columns automatically as you type, showing only leads matching that email.
> 
> This works because the search matches against the lead's name, account name, office phone, or email — so typing the email will find the relevant lead immediately.
> 
> Source: [Leads](Leads.md)

**Q6** (2.1 s)

> I cannot provide weather information. The application's documentation does not contain any data about weather forecasts or external services integration. My role is limited to explaining how to use this CRM application based on the provided documentation.
> 
> To answer your question about the weather in Milan, you would need to check a weather forecasting service or application outside of this CRM software.<tool_call>

**Q7** (3.6 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The **Accounts** screen is now open. It displays a list of companies your leads belong to. Each account has an ID and a name, and the list can be searched by typing in the search box.
> 
> - You can create new accounts using the **Create** button or by directly editing the grid.
> - Accounts are not filtered by the active user — everyone sees the same list.
> - You can export the entire list using the **Export** button.
> 
> Let me know if you want to create a new account or perform any other action.

**Q8** (6.6 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.
- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> The user wants to create a new lead named "Mario Rossi" for the company "Apollo Orange, LLC." with the email "mario.rossi@example.com". 
> 
> Before creating the lead, I need to ensure that the company "Apollo Orange, LLC." exists in the Accounts list. If it doesn't, I will need to add it first.
> 
> I will first check if the company exists by searching for it in the Accounts list. Then, I will proceed with creating the lead.
> 
> I've opened the Accounts screen to check if "Apollo Orange, LLC." exists. 
> 
> Now I'll search for this company in the Accounts list.
> 
> I've created the lead "Mario Rossi" for the company "Apollo Orange, LLC." with the email "mario.rossi@example.com". The lead has been added to the Leads board with the status "New".

