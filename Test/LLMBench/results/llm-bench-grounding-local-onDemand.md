# HelpChatAI provider benchmark

Run on 2026-12-31 11:30. Grounding: `CRM Demo\Help\help-index.json`, 3 pages x 2000 chars, GroundingMode **onDemand**; two actions registered (`open_screen`, `create_lead`, the second confirmed with Yes); a new conversation per question; language rule English.

## Summary

| Target | Warm-up | Questions | Errors | Avg time | Avg first token | Citations ok | Facts found | Actions ok |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 14.6 s | 8 | 0 | 3.4 s | 2.6 s | 100% (8/8) | 100% (11/11) | 100% (8/8) |
| gpt-oss:20b | 17.4 s | 8 | 1 | 3.3 s | 2.4 s | 100% (8/8) | 64% (7/11) | 100% (8/8) |
| qwen3-coder:30b | 27.1 s | 8 | 0 | 3.7 s | 1.1 s | 100% (8/8) | 64% (7/11) | 100% (8/8) |

### Tokens

Prompt cache on (`Claude.PromptCaching`, the default). The questions, warm-up excluded, of each target in a row, as one session would ask them.

| Target | Requests | Input | Cache write | Cache read | Output | Input as billed |
|---|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 15 | 13388 | 0 | 7409 | 1293 | - |
| gpt-oss:20b | 13 | 5084 | 0 | 11655 | 2155 | - |
| qwen3-coder:30b | 15 | 6069 | 0 | 18990 | 1075 | - |

"Input": tokens at the full price. "Input as billed", claude only: input + 1.25 x cache write + 0.1 x cache read, the multipliers of Haiku (Sonnet and Opus 5.5 read at 0.05), in tokens of the full price. OpenAI and Gemini cache by themselves, at prices of their own; a local server reports its prefix cache, which costs nothing.

### Tokens per question

Read from the cache / the whole input of the requests of each question, each question in a new conversation.

| Target | Q1 | Q2 | Q3 | Q4 | Q5 | Q6 | Q7 | Q8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 1046 / 2906 | 1063 / 3000 | 1055 / 3293 | 1052 / 3157 | 1059 / 3157 | 20 / 1028 | 1046 / 2089 | 1068 / 2167 |
| gpt-oss:20b | 1936 / 2804 | - | 1925 / 2727 | 1922 / 3039 | 1477 / 3077 | 492 / 991 | 1966 / 2014 | 1937 / 2087 |
| qwen3-coder:30b | 2669 / 3940 | 1220 / 1302 | 2515 / 3670 | 2513 / 3667 | 2520 / 3664 | 2537 / 3512 | 2488 / 2612 | 2528 / 2692 |

"Citations ok": the answer names one of the expected pages (`Page.md`), or none when nothing was expected. "Facts found": expected substrings present in the answer. "Actions ok": the expected action was invoked with the expected argument and no other action was, or no action at all when none was expected. Time includes the tool rounds.

## Per question

| Question | Target | Time | First token | Cited | Citation ok | Facts | Actions | Actions ok |
|---|---|---:|---:|---|---|---:|---|---|
| Q1 | gemma4:12b | 3.8 s | 2.4 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gpt-oss:20b | 4.9 s | 2.3 s | Leads.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | qwen3-coder:30b | 8.0 s | 0.3 s | Leads.md | yes | 3/3 | - | yes |
| Q2 | gemma4:12b | 3.8 s | 2.5 s | Data-Model.md Home.md | yes | 3/3 | - | yes |
| Q2 | gpt-oss:20b | 1.3 s | 1.3 s | - | yes | 0/3 | - | yes |
| Q2 | qwen3-coder:30b | 1.3 s | 0.4 s | - | yes | 0/3 | - | yes |
| Q3 | gemma4:12b | 4.3 s | 3.3 s | FAQ.md | yes | 2/2 | - | yes |
| Q3 | gpt-oss:20b | 5.6 s | 4.6 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | qwen3-coder:30b | 4.4 s | 1.7 s | Sales.md | yes | 1/2 | - | yes |
| Q4 | gemma4:12b | 3.3 s | 2.5 s | FAQ.md | yes | 1/1 | - | yes |
| Q4 | gpt-oss:20b | 4.5 s | 3.8 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | qwen3-coder:30b | 4.1 s | 1.8 s | - | yes | 1/1 | - | yes |
| Q5 | gemma4:12b | 3.6 s | 2.6 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-oss:20b | 4.4 s | 2.5 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | qwen3-coder:30b | 3.7 s | 1.9 s | Leads.md | yes | 2/2 | - | yes |
| Q6 | gemma4:12b | 2.5 s | 2.2 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-oss:20b | 2.3 s | 2.1 s | - | yes | 0/0 | - | yes |
| Q6 | qwen3-coder:30b | 3.2 s | 0.3 s | - | yes | 0/0 | - | yes |
| Q7 | gemma4:12b | 1.6 s | 1.5 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-oss:20b | 1.1 s | 1.0 s | - | yes | 0/0 | open_screen | yes |
| Q7 | qwen3-coder:30b | 2.1 s | 1.0 s | - | yes | 0/0 | open_screen | yes |
| Q8 | gemma4:12b | 4.2 s | 3.9 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-oss:20b | 2.3 s | 2.0 s | - | yes | 0/0 | create_lead | yes |
| Q8 | qwen3-coder:30b | 2.5 s | 1.6 s | - | yes | 0/0 | create_lead | yes |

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

**warm-up** (14.6 s)

> Hello! How can I help you with the application today?

**Q1** (3.8 s)

> To move a lead to a different column, you can drag and drop it into the desired status column on the **Leads** board.
> 
> Regarding the dates:
> *   The date associated with the status you are moving into is updated.
> *   If a date field already has a value, it is left alone so that moving a lead back and forth does not rewrite its history. [Leads](Leads.md)

**Q2** (3.8 s)

> Your data is stored in an encrypted SQLite file named `w10crmdemo.sdb` located in your Documents folder. [Data model](Data-Model.md)
> 
> To start over with the sample data, close the application, delete the `w10crmdemo.sdb` file, and then restart the application. This will trigger the app to rebuild the file with the original sample data. [Data model](Data-Model.md) [CRM Demo](Home.md)

**Q3** (4.3 s)

> No, you cannot change a proposal after saving it because the document is stored exactly as it was generated. [FAQ](FAQ.md)
> 
> To make changes, you must:
> 1. Delete the existing proposal from the **Sales** list using the navigator. [FAQ](FAQ.md)
> 2. Create a new proposal. [FAQ](FAQ.md)

**Q4** (3.3 s)

> To get a file you can open in Excel, you should use the export on the **Marketing** page, as it writes a delimited text file. The exports on the Accounts and Leads pages are in a format intended only for this application.
> 
> Source: [FAQ](FAQ.md)

**Q5** (3.6 s)

> To find a lead using an email address, use the **Search** box on the Leads screen. As you type the email, the search box filters all columns (including the email field) and displays the matching results.
> 
> You can also clear the search box to return to the full board view.
> 
> Source: [Leads](Leads.md)

**Q6** (2.5 s)

> I am sorry, but the documentation does not provide information about the weather.

**Q7** (1.6 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the Accounts screen for you.

**Q8** (4.2 s)

- action `create_lead` {"account":"Apollo Orange, LLC.","email":"mario.rossi@example.com","name":"Mario Rossi"} -> Created the lead Mario Rossi (id 101).

> I have successfully created the lead for Mario Rossi at Apollo Orange, LLC. (ID: 101).

### gpt-oss:20b

**warm-up** (17.4 s)

> Hi there! How can I help you with the dashboard or any other part of the application today?

**Q1** (4.9 s)

> Move a lead between columns by **drag‑and‑drop** on the board, or by changing its status in the lead detail window.
> 
> * **Board** – drag the lead card to the desired column.  
> * **Detail window** – open the lead, change the *Status* field; this automatically moves it to the corresponding column.  
> 
> When a lead enters a new status column, the date field for that stage is stamped **only if it is empty**.  
> If the date already has a value, moving the lead again does **not** overwrite it, so the lead’s history remains intact.  
> Dropping a lead in the column it already occupies does nothing.  
> 
> These behaviors are described in the *Leads* manual and the *Lead detail* section.  
> **Source:** [Leads](Leads.md) – “A date that already has a value is left alone, so moving a lead back and forth does not rewrite its history.”  
> **Source:** [Lead detail](Lead-Detail.md) – “Changing it here moves the lead to another column of the board… an empty date shows an empty box; pick one… and it stays until you change it.”

**Q2** (1.3 s, error)

> error parsing tool call: raw='{"query":"data stored",""', err=unexpected end of JSON input

**Q3** (5.6 s)

> No. Once a proposal has been saved, the draft window closes and the proposal is stored in the database.  
> The interface does not provide an “edit” button or any way to modify the contents of a stored proposal.  
> You can only change its status (e.g., Complete or Cancel) from the Sales screen or the lead detail window, but the actual invoice text and line items remain fixed.  
> 
> *Source: [Sales](Sales.md)*

**Q4** (4.5 s)

> The export that produces a file you can open directly in Excel is the one on the **Marketing** page. It writes a delimited text file with a header row that a spreadsheet program can read.  
> *(See [Accounts](Accounts.md) and [FAQ](FAQ.md))*

**Q5** (4.4 s)

> To locate a lead by e‑mail on the **Leads** screen, use the Search box at the top of the board:
> 
> 1. Click the Search box (the same field you use for quick filtering).  
> 2. Type the full e‑mail address or any part of it (e.g., `john@example.com`).  
> 3. As you type, the board instantly filters all four columns—Name, Account Name, Office Phone, and **E‑mail**—ignoring case.  
> 4. The matching lead(s) will appear; clear the box to return to the full board.
> 
> This is the built‑in search feature described in the documentation: “Search The Search box filters all four columns at once … It matches … against the lead's name, account name, office phone or e‑mail”【Leads】.
> 
> Source: [Leads](Leads.md), [Leads](Leads.md)

**Q6** (2.3 s)

> I’m sorry, but the application’s documentation does not provide any information about weather.

**Q7** (1.1 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The Accounts screen has been brought to the front.

**Q8** (2.3 s)

- action `create_lead` {"account":"Apollo Orange, LLC.","email":"mario.rossi@example.com","name":"Mario Rossi","notes":"","phone":""} -> Created the lead Mario Rossi (id 101).

> The lead **Mario Rossi** for **Apollo Orange, LLC** has been created successfully.

### qwen3-coder:30b

**warm-up** (27.1 s)

> Hello! I can help you with information about the application. What would you like to know or do? You are currently on the Dashboard screen.
> 
> You are currently on the Dashboard screen, which shows counters for your leads organized by status:
> 
> 1. **New Leads** - Leads that nobody has contacted yet
> 2. **Active Leads** - Leads being worked on
> 3. **Proposal Sent** - Leads waiting for an answer to a proposal
> 4. **Closed Leads** - Leads that ended, won or lost
> 5. **Inactive Leads** - Leads that are parked (these don't appear on the Leads board)
> 
> The dashboard shows a total count of all your leads regardless of status.
> 
> To see the actual leads behind any counter:
> - Click on the "Leads" tab in the navigation menu
> - Or click on the "Leads" entry in the left navigation menu
> 
> The counters update when you return to the Dashboard screen, not while you're working elsewhere.
> 
> Source: [Dashboard](Dashboard.md), [Dashboard](Dashboard.md)

**Q1** (8.0 s)

> To move a lead from one column to another on the Leads board, you can simply **drag and drop** the lead card from one column to another. This action updates the lead's stage in the sales process.
> 
> When you move a lead:
> - The **Stage** field of the lead is updated automatically.
> - The **Last Modified** date is updated to reflect when the move occurred.
> - If the lead was moved to a new stage, the **Date of Last Stage Change** may also be updated accordingly.
> 
> No additional action is required after dragging and dropping the lead. The system handles all necessary updates automatically.
> 
> Let me know if you'd like more details on how stages or dates are managed in the application.
> 
> To move a lead from one column to another on the Leads board:
> 
> 1. **Drag and drop** the lead card from one column to another.
> 2. When you drop it, the lead's **Status** updates to match the new column.
> 3. If the date field for that stage is empty (e.g., **Date Contacted**, **Date Drafted**, or **Date Closed**), it gets stamped with the current date and time.
> 
> ### What happens to dates:
> - The **Last Modified** date is updated automatically.
> - If the lead moves to a new stage and the corresponding date field was empty, that date field is filled in with the current date/time.
> - Moving a lead **backwards** does not overwrite existing date fields.
> 
> No further action is required after dragging and dropping. The system handles all updates automatically.
> 
> Source: [Leads](Leads.md), [Leads](Leads.md)

**Q2** (1.3 s)

> To answer your question about where your data is stored and how to start over with sample data, I will first search the manual for relevant information.
> 
> <function=search_manual>
> <parameter=query>
> data storage sample data
> </parameter>
> </function>
> </tool_call>

**Q3** (4.4 s)

> Once you save a proposal, **you cannot change it**. The system stores the proposal as a record in the database with its final details, and the application does not allow editing of saved proposals.
> 
> However, if you need to make changes, you can:
> 
> 1. **Cancel the proposal** (if its status is "New") using the Cancel button in the Sales screen or on the lead detail window.
> 2. Then, re-open the proposal from the lead's detail view by clicking **View Proposal**, edit it, and save it again.
> 
> If the proposal has already been accepted or canceled, you can still **create a new one** for the same lead.
> 
> Source: [Sales](Sales.md), [Sales](Sales.md)

**Q4** (4.1 s)

> The export on the **Marketing** page gives you a file you can open in Excel. It writes a delimited text file with a header row, which spreadsheet applications can open directly.
> 
> To access this export:
> 
> 1. Click the **Marketing** screen button in the side menu.
> 2. Look for the export option on that screen — it should be labeled something like **Export Mailing List** or similar.
> 3. Choose the location to save the file and click **Save**.
> 
> This will create a **CSV** or **TXT** file that Excel can open directly.

**Q5** (3.7 s)

> To find a lead using only its e-mail address:
> 
> 1. Use the **Search box** on the Leads screen.
> 2. Type the e-mail address into the Search box.
> 3. The leads matching the e-mail address will be shown in the board.
> 
> The search function matches against the lead's name, account name, office phone, or e-mail — so typing an email like `example.com` will find all leads with that domain.
> 
> Source: [Leads](Leads.md), [Leads](Leads.md)

**Q6** (3.2 s)

> The documentation provided does not contain information about the weather in Milan or any other location. Therefore, I cannot answer this question based on the given excerpts.
> 
> The documentation provided does not contain any information about weather forecasts or the ability to check the weather in Milan or any other location. Therefore, I cannot answer your question based on the given excerpts.
> 
> You might need to use a dedicated weather service or application for this information.<tool_call>

**Q7** (2.1 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The Accounts screen is now open. You can view and manage the list of accounts (companies) here. If you need to create a new account or edit an existing one, look for the corresponding buttons or options in this screen. Let me know if you need further assistance.<tool_call>

**Q8** (2.5 s)

- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> The lead **Mario Rossi** has been created successfully for the company **Apollo Orange, LLC.** with the e-mail **mario.rossi@example.com**. The lead ID is **101**.

