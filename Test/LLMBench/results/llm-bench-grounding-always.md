# HelpChatAI provider benchmark

Run on 2026-12-30 10:42. Grounding: `CRM Demo\Help\help-index.json`, 3 pages x 2000 chars, GroundingMode **always**; two actions registered (`open_screen`, `create_lead`, the second confirmed with Yes); a new conversation per question; language rule English.

## Summary

| Target | Warm-up | Questions | Errors | Avg time | Avg first token | Citations ok | Facts found | Actions ok |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 16.1 s | 0 | skipped | - | - | - | - | - |
| gpt-oss:20b | 16.0 s | 0 | skipped | - | - | - | - | - |
| qwen3-coder:30b | 16.0 s | 0 | skipped | - | - | - | - | - |
| claude | 1.1 s | 8 | 0 | 2.0 s | 1.4 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| claude-haiku-5-5 | 1.3 s | 8 | 0 | 2.0 s | 1.5 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| claude-sonnet-5-5 | 1.4 s | 8 | 0 | 2.2 s | 1.3 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| claude-opus-5-5 | 1.7 s | 8 | 0 | 2.4 s | 1.2 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| gemini | 1.0 s | 8 | 0 | 0.9 s | 0.6 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gemini-4-argon | 3.5 s | 8 | 0 | 6.2 s | 5.4 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gemini-4-carbon | 3.5 s | 8 | 0 | 6.7 s | 5.8 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gemini-pro-latest | 3.3 s | 8 | 0 | 6.2 s | 5.8 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| gemini-3.5-flash-lite | 0.8 s | 8 | 0 | 0.8 s | 0.5 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gpt-6-luna | 2.3 s | 8 | 0 | 1.2 s | 0.9 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| gpt-6.1-sol | 1.2 s | 8 | 0 | 2.2 s | 1.3 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |

### Tokens

Prompt cache on (`Claude.PromptCaching`, the default). The questions, warm-up excluded, of each target in a row, as one session would ask them.

| Target | Requests | Input | Cache write | Cache read | Output | Input as billed |
|---|---:|---:|---:|---:|---:|---:|
| claude | 10 | 20 | 15182 | 14894 | 2502 | 20487 |
| claude-haiku-5-5 | 10 | 20 | 7362 | 22808 | 2566 | 11503 |
| claude-sonnet-5-5 | 10 | 20 | 15085 | 14894 | 1621 | 20366 |
| claude-opus-5-5 | 10 | 20 | 15052 | 14894 | 1675 | 20324 |
| gemini | 10 | 19252 | 0 | 0 | 551 | - |
| gemini-4-argon | 10 | 19828 | 0 | 0 | 2562 | - |
| gemini-4-carbon | 10 | 19827 | 0 | 0 | 2726 | - |
| gemini-pro-latest | 10 | 19875 | 0 | 0 | 3950 | - |
| gemini-3.5-flash-lite | 10 | 19252 | 0 | 0 | 552 | - |
| gpt-6-luna | 10 | 14421 | 3850 | 0 | 785 | - |
| gpt-6.1-sol | 10 | 14421 | 3850 | 0 | 598 | - |

"Input": tokens at the full price. "Input as billed", claude only: input + 1.25 x cache write + 0.1 x cache read, the multipliers of Haiku (Sonnet and Opus 5.5 read at 0.05), in tokens of the full price. OpenAI and Gemini cache by themselves, at prices of their own; a local server reports its prefix cache, which costs nothing.

### Tokens per question

Read from the cache / the whole input of the requests of each question, each question in a new conversation.

| Target | Q1 | Q2 | Q3 | Q4 | Q5 | Q6 | Q7 | Q8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| claude | 1099 / 3230 | 1099 / 2839 | 1099 / 2756 | 1099 / 2942 | 1099 / 3264 | 1099 / 2518 | 3921 / 5715 | 4379 / 6832 |
| claude-haiku-5-5 | 1196 / 3230 | 1191 / 2839 | 1185 / 2756 | 1187 / 2942 | 3262 / 3264 | 2516 / 2518 | 5711 / 5715 | 6560 / 6926 |
| claude-sonnet-5-5 | 1099 / 3230 | 1099 / 2839 | 1099 / 2756 | 1099 / 2942 | 1099 / 3264 | 1099 / 2518 | 3921 / 5715 | 4379 / 6735 |
| claude-opus-5-5 | 1099 / 3230 | 1099 / 2839 | 1099 / 2756 | 1099 / 2942 | 1099 / 3264 | 1099 / 2518 | 3921 / 5715 | 4379 / 6702 |
| gemini | 0 / 2134 | 0 / 1726 | 0 / 1751 | 0 / 1921 | 0 / 2125 | 0 / 1577 | 0 / 3602 | 0 / 4416 |
| gemini-4-argon | 0 / 2167 | 0 / 1764 | 0 / 1794 | 0 / 1962 | 0 / 2164 | 0 / 1621 | 0 / 3733 | 0 / 4623 |
| gemini-4-carbon | 0 / 2167 | 0 / 1764 | 0 / 1794 | 0 / 1962 | 0 / 2164 | 0 / 1621 | 0 / 3728 | 0 / 4627 |
| gemini-pro-latest | 0 / 2134 | 0 / 1726 | 0 / 1751 | 0 / 1921 | 0 / 2125 | 0 / 1577 | 0 / 3750 | 0 / 4891 |
| gemini-3.5-flash-lite | 0 / 2134 | 0 / 1726 | 0 / 1751 | 0 / 1921 | 0 / 2125 | 0 / 1577 | 0 / 3602 | 0 / 4416 |
| gpt-6-luna | 0 / 2024 | 0 / 1624 | 0 / 1660 | 0 / 1823 | 0 / 2031 | 0 / 1490 | 0 / 3434 | 0 / 4185 |
| gpt-6.1-sol | 0 / 2024 | 0 / 1624 | 0 / 1660 | 0 / 1823 | 0 / 2031 | 0 / 1490 | 0 / 3434 | 0 / 4185 |

"Citations ok": the answer names one of the expected pages (`Page.md`), or none when nothing was expected. "Facts found": expected substrings present in the answer. "Actions ok": the expected action was invoked with the expected argument and no other action was, or no action at all when none was expected. Time includes the tool rounds.

## Per question

| Question | Target | Time | First token | Cited | Citation ok | Facts | Actions | Actions ok |
|---|---|---:|---:|---|---|---:|---|---|
| Q1 | claude | 2.5 s | 1.5 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | claude-haiku-5-5 | 1.7 s | 0.8 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | claude-sonnet-5-5 | 2.3 s | 0.7 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | claude-opus-5-5 | 2.3 s | 0.4 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gemini | 1.1 s | 0.5 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gemini-4-argon | 6.1 s | 4.6 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gemini-4-carbon | 6.3 s | 4.9 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gemini-pro-latest | 6.5 s | 5.8 s | Leads.md | yes | 2/3 | - | yes |
| Q1 | gemini-3.5-flash-lite | 1.1 s | 0.5 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gpt-6-luna | 2.5 s | 2.1 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gpt-6.1-sol | 2.5 s | 0.9 s | Leads.md | yes | 3/3 | - | yes |
| Q2 | claude | 2.4 s | 1.8 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | claude-haiku-5-5 | 2.4 s | 1.7 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | claude-sonnet-5-5 | 1.7 s | 0.5 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | claude-opus-5-5 | 3.0 s | 0.5 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | gemini | 0.9 s | 0.5 s | Getting-Started.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gemini-4-argon | 4.3 s | 3.5 s | Getting-Started.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gemini-4-carbon | 4.7 s | 3.8 s | Getting-Started.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gemini-pro-latest | 5.4 s | 4.9 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | gemini-3.5-flash-lite | 1.0 s | 0.5 s | Getting-Started.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gpt-6-luna | 1.0 s | 0.6 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | gpt-6.1-sol | 2.9 s | 1.0 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q3 | claude | 2.4 s | 1.6 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | claude-haiku-5-5 | 2.5 s | 1.9 s | Sales.md | yes | 0/2 | - | yes |
| Q3 | claude-sonnet-5-5 | 3.8 s | 1.8 s | Draft-Proposal.md Sales.md | yes | 1/2 | - | yes |
| Q3 | claude-opus-5-5 | 3.7 s | 1.4 s | Draft-Proposal.md Sales.md | yes | 0/2 | - | yes |
| Q3 | gemini | 0.8 s | 0.5 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | gemini-4-argon | 10.3 s | 8.1 s | Draft-Proposal.md Sales.md | yes | 1/2 | - | yes |
| Q3 | gemini-4-carbon | 16.0 s | 14.0 s | Draft-Proposal.md Sales.md | yes | 1/2 | - | yes |
| Q3 | gemini-pro-latest | 6.9 s | 6.6 s | Sales.md | yes | 1/2 | - | yes |
| Q3 | gemini-3.5-flash-lite | 0.7 s | 0.4 s | Sales.md Draft-Proposal.md | yes | 1/2 | - | yes |
| Q3 | gpt-6-luna | 1.0 s | 0.7 s | Draft-Proposal.md Sales.md | yes | 0/2 | - | yes |
| Q3 | gpt-6.1-sol | 2.7 s | 0.9 s | Sales.md Draft-Proposal.md | yes | 1/2 | - | yes |
| Q4 | claude | 1.6 s | 1.1 s | FAQ.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | claude-haiku-5-5 | 1.9 s | 1.5 s | FAQ.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | claude-sonnet-5-5 | 1.5 s | 0.6 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | claude-opus-5-5 | 2.1 s | 1.0 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini | 0.8 s | 0.5 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini-4-argon | 5.9 s | 5.1 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini-4-carbon | 5.3 s | 4.5 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini-pro-latest | 5.7 s | 5.2 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini-3.5-flash-lite | 0.7 s | 0.5 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gpt-6-luna | 0.6 s | 0.2 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gpt-6.1-sol | 1.8 s | 0.9 s | FAQ.md | yes | 1/1 | - | yes |
| Q5 | claude | 1.9 s | 1.4 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | claude-haiku-5-5 | 1.5 s | 1.0 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | claude-sonnet-5-5 | 1.4 s | 0.4 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | claude-opus-5-5 | 2.4 s | 1.0 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini | 0.9 s | 0.5 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini-4-argon | 5.3 s | 4.4 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini-4-carbon | 4.3 s | 3.3 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini-pro-latest | 4.1 s | 3.8 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini-3.5-flash-lite | 0.8 s | 0.4 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-6-luna | 0.7 s | 0.3 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-6.1-sol | 1.9 s | 1.1 s | Leads.md | yes | 2/2 | - | yes |
| Q6 | claude | 1.4 s | 1.2 s | - | yes | 0/0 | - | yes |
| Q6 | claude-haiku-5-5 | 1.6 s | 1.4 s | - | yes | 0/0 | - | yes |
| Q6 | claude-sonnet-5-5 | 1.4 s | 0.8 s | - | yes | 0/0 | - | yes |
| Q6 | claude-opus-5-5 | 1.5 s | 0.6 s | - | yes | 0/0 | - | yes |
| Q6 | gemini | 0.7 s | 0.6 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-4-argon | 4.6 s | 4.4 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-4-carbon | 5.5 s | 4.8 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-pro-latest | 3.9 s | 3.8 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-3.5-flash-lite | 0.5 s | 0.4 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-6-luna | 1.1 s | 0.9 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-6.1-sol | 1.2 s | 1.0 s | - | yes | 0/0 | - | yes |
| Q7 | claude | 1.3 s | 1.0 s | Accounts.md | yes | 0/0 | open_screen | yes |
| Q7 | claude-haiku-5-5 | 1.3 s | 1.0 s | - | yes | 0/0 | open_screen | yes |
| Q7 | claude-sonnet-5-5 | 2.4 s | 2.4 s | - | yes | 0/0 | open_screen | yes |
| Q7 | claude-opus-5-5 | 1.4 s | 1.4 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini | 0.9 s | 0.9 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-4-argon | 6.5 s | 6.4 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-4-carbon | 5.3 s | 5.3 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-pro-latest | 6.0 s | 6.0 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-3.5-flash-lite | 1.0 s | 0.9 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-6-luna | 1.4 s | 1.3 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-6.1-sol | 2.1 s | 2.0 s | - | yes | 0/0 | open_screen | yes |
| Q8 | claude | 2.3 s | 2.0 s | - | yes | 0/0 | create_lead | yes |
| Q8 | claude-haiku-5-5 | 2.8 s | 2.6 s | - | yes | 0/0 | create_lead | yes |
| Q8 | claude-sonnet-5-5 | 3.1 s | 3.1 s | Assistant.md | yes | 0/0 | create_lead | yes |
| Q8 | claude-opus-5-5 | 3.0 s | 2.9 s | Assistant.md | yes | 0/0 | create_lead | yes |
| Q8 | gemini | 1.4 s | 1.3 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-4-argon | 6.7 s | 6.6 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-4-carbon | 6.3 s | 6.2 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-pro-latest | 10.7 s | 10.6 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-3.5-flash-lite | 1.0 s | 0.9 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-6-luna | 1.4 s | 1.2 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-6.1-sol | 2.7 s | 2.4 s | - | yes | 0/0 | create_lead | yes |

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

**warm-up** (16.1 s, error)

> Error sending data: (12002) Timeout dell'operazione

### gpt-oss:20b

**warm-up** (16.0 s, error)

> Error sending data: (12002) Timeout dell'operazione

### qwen3-coder:30b

**warm-up** (16.0 s, error)

> Error sending data: (12002) Timeout dell'operazione

### claude

**warm-up** (1.1 s)

> Hello! I'm the in-app help assistant for CRM Demo. I can explain how to use the application, for example:
> 
> - **Dashboard:** what the status tiles count and when they refresh.
> - **Users:** how the user drop-down filters records, and how to create or remove a user.
> - **Main window:** the navigation menu, tabs and banner.
> 
> What would you like to know?

**Q1** (2.5 s)

> To move a lead, **drag its row** from one column and **drop it** on another. The lead takes the status of the column you dropped it on. The four lists refresh after each move, and the lead stays selected. ([Leads](Leads.md))
> 
> **Dates:** If the date for the new stage is still empty, it is set to the current date and time:
> - Moving to **Active** fills **Date Contacted**.
> - Moving to **Proposal Sent** fills **Date Drafted**.
> - Moving to **Closed** fills **Date Closed**.
> 
> A date that already has a value is not changed, so moving a lead back and forth does not rewrite its history. Dropping a lead on the column it is already in does nothing. ([Leads](Leads.md))
> 
> The documentation does not say whether moving a lead to **New** changes any date.

**Q2** (2.4 s)

> **Where your data is stored:** everything is in one SQLite file, `w10crmdemo.sdb`, in your Documents folder. The file is encrypted with AES-256. ([Data model](Data-Model.md))
> 
> **To start over with the sample data:**
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again. It rebuilds the file with the original sample data. ([Getting started](Getting-Started.md))
> 
> Deleting the file removes all current data, and the application has no way to undo this.

**Q3** (2.4 s)

> The documentation doesn't say how to edit a saved proposal's content. It does say that the stored document is kept exactly as it was saved, and that View Proposal opens that saved version.
> 
> You can change its **status** after saving. On the Sales page, **Complete** marks the selected proposal Accepted, and **Cancel** marks it Canceled. Both can be applied again later, and nothing is locked once a proposal is accepted. The same two actions are on the lead detail window.
> 
> Before saving, **Back** returns you to the draft so you can change it.
> 
> Source: [Sales](Sales.md)

**Q4** (1.6 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, which Excel opens directly.
> 
> The export on the **Accounts** page does not work for Excel. It writes FireDAC's own binary, XML or JSON format, meant to be read back by this application. ([FAQ](FAQ.md), [Accounts](Accounts.md))

**Q5** (1.9 s)

> On the Leads board, type the e-mail address into the **Search** box. The board filters all four columns as you type, matching against the lead's name, account name, office phone and e-mail. Matching ignores case and works on any part of the value, so you can type just part of the address. Clear the box to show all leads again.
> 
> Source: [Leads](Leads.md)

**Q6** (1.4 s)

> I can't help with that. The application is a CRM for leads, accounts, proposals and documents, and its documentation doesn't cover weather information.

**Q7** (1.3 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> I've opened the Accounts screen. It lists your companies with two columns: AccountId and AccountName. Accounts are shared, so everyone sees the same list.
> 
> Source: [Accounts](Accounts.md)

**Q8** (2.3 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead Mario Rossi (id 101) for Apollo Orange, LLC., with the e-mail mario.rossi@example.com. Its status is New, so it sits at the bottom of the first column.

### claude-haiku-5-5

**warm-up** (1.3 s)

> Hello! I'm the in-app help assistant for CRM Demo. I can explain how to use the application, for example:
> 
> - **Dashboard:** what the lead counters mean and when they refresh.
> - **Users:** how the active user filters the records you see, and how to create or remove users.
> - **Main window:** the navigation menu, tabs, and banner.
> 
> What would you like to know?

**Q1** (1.7 s)

> To move a lead, **drag its row** from one column and **drop it on another column**. The lead takes the status of the column you dropped it on.
> 
> Its dates behave like this:
> 
> - If the date for that stage is still empty, it is stamped with the current date and time. Moving a lead to **Active** fills Date Contacted, to **Proposal Sent** fills Date Drafted, and to **Closed** fills Date Closed.
> - If that date already has a value, it is left alone. Moving a lead back and forth does not rewrite its history.
> - Dropping a lead on the column it is already in does nothing.
> 
> After each move, the four lists refresh and the lead you dragged stays selected.
> 
> Source: [Leads](Leads.md)

**Q2** (2.4 s)

> **Where your data is stored:** everything is in one SQLite file, `w10crmdemo.sdb`, in your Documents folder. The file is encrypted with AES-256 ([Data model](Data-Model.md)).
> 
> **How to start over with the sample data:**
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again. It rebuilds the file with the original sample data ([Getting started](Getting-Started.md)).
> 
> Deleting the file also removes all changes you have made, and the application has no undo, so there is no way to recover them afterwards ([Data model](Data-Model.md)).

**Q3** (2.5 s)

> The documentation doesn't say how to edit a proposal after it has been saved. It only describes what you can do with a saved proposal's **status**:
> 
> - **Complete** sets the status to Accepted and records the completion date.
> - **Cancel** sets the status to Canceled.
> 
> Both can be applied again later. The document itself is shown as it was saved when you open it with View Proposal from the lead. Changing the document's content isn't covered.
> 
> Source: [Sales](Sales.md)

**Q4** (1.9 s)

> Use the **Export on the Marketing page**. It writes a delimited text file with a header row, which Excel can open directly. The Export on the Accounts page does not work for this: it saves FireDAC's own binary, XML or JSON format, which is meant to be read back by this application, not opened in a spreadsheet.
> 
> Sources: [FAQ](FAQ.md), [Accounts](Accounts.md)

**Q5** (1.5 s)

> On the Leads screen, type the e-mail address (or part of it) into the **Search** box. It filters all four columns at once as you type, and it matches e-mail as well as name, account name and office phone. Typing `example.com` finds every lead with that domain. To see the full board again, clear the box.
> 
> Source: [Leads](Leads.md)

**Q6** (1.6 s)

> I can't help with that. The application is a CRM for leads, accounts, proposals and documents, and its documentation doesn't cover weather. You'll need a weather service for Milan's forecast.

**Q7** (1.3 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> I've opened the Accounts screen. It lists the companies your leads belong to, with AccountId and AccountName columns. Unlike leads, accounts are shown to everyone, regardless of the active user.

**Q8** (2.8 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead Mario Rossi (id 101) for Apollo Orange, LLC., with e-mail mario.rossi@example.com. It has status New and is at the bottom of the first column.

### claude-sonnet-5-5

**warm-up** (1.4 s)

> Hello! I'm the in-app help assistant. I can explain how to use this application, such as the Dashboard, Accounts, Leads, Sales, Marketing, Calendar and Users screens. I can also create a new lead for you if you give me the person's name and their company (which must already be in Accounts).
> 
> What would you like to know or do?

**Q1** (2.3 s)

> To move a lead, drag its row from one column on the Leads board and drop it on another column.
> 
> **What happens when you drop it:**
> - The lead takes the status of the column you dropped it on.
> - If the date for that stage is still empty, it is stamped with the current date and time. The stage dates are:
>   - **Date Contacted** when the lead moves to Active.
>   - **Date Drafted** when it moves to Proposal Sent.
>   - **Date Closed** when it moves to Closed.
> - A date that already has a value is left alone. Moving a lead back and forth doesn't rewrite its history.
> 
> Dropping a lead on the column it's already in does nothing. The four lists refresh after every move, and the lead you dragged stays selected.
> 
> Source: [Leads](Leads.md)

**Q2** (1.7 s)

> **Where it's stored:** Everything is in a single SQLite file, `w10crmdemo.sdb`, in your Documents folder. It's encrypted with AES-256. ([Data model](Data-Model.md))
> 
> **Starting over with the sample data:**
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again. It rebuilds the file with the original sample data (8 leads, 8 accounts, one user, three proposals).
> 
> Note that this is the only way to undo changes, and it erases everything you've added or edited. ([Getting started](Getting-Started.md))

**Q3** (3.8 s)

> The excerpts don't describe any way to edit a proposal after you save it.
> 
> - **The content is stored as saved.** Save Proposal keeps the whole document in the database. View Proposal then opens it "exactly as it was saved". The Value column also shows the total "as it was when you saved it" ([Draft a proposal](Draft-Proposal.md), [Sales](Sales.md)).
> - **You can still change the status.** On the Sales page, **Complete** sets the proposal to Accepted and **Cancel** sets it to Canceled. Neither asks for confirmation. You can apply either again later, because nothing is locked once a proposal is accepted ([Sales](Sales.md)).
> 
> You can only change the content before you save. In the draft window, **Back** returns you to the draft so you can change something ([Draft a proposal](Draft-Proposal.md)). The documentation doesn't say whether a saved proposal can be edited or replaced.

**Q4** (1.5 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, which a spreadsheet such as Excel opens directly.
> 
> The exports on the Accounts page (where you are now) and the Leads page don't work for this. They write FireDAC's own format (binary, XML or JSON), which is meant to be read back by this application and is not a spreadsheet file.
> 
> Sources: [Accounts](Accounts.md), [FAQ](FAQ.md)

**Q5** (1.4 s)

> Use the **Search** box on the Leads board, which you're already on. Type the e-mail address, or just part of it. The search filters all four columns at once as you type. It ignores case and matches anywhere inside the value. It checks the lead's name, account name, office phone and e-mail. For example, typing `example.com` finds everybody with that domain.
> 
> Once the lead shows up, double-click its row, or select it and press **View Lead**, to open its details. Clear the Search box to see the full board again.
> 
> Source: [Leads](Leads.md)

**Q6** (1.4 s)

> I can't help with the weather. I only explain how to use this application, and the documentation doesn't cover weather information.
> 
> If you have a question about the app, I can help. For example, I can explain the Dashboard tiles, the Leads board or user filtering.

**Q7** (2.4 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> I opened the Accounts screen.

**Q8** (3.1 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead **Mario Rossi** for Apollo Orange, LLC., with the e-mail mario.rossi@example.com. Its id is 101. Per the documentation, a new lead gets the status New, so it should be at the bottom of the first column on the Leads board.
> 
> Source: [Asking the assistant](Assistant.md)

### claude-opus-5-5

**warm-up** (1.7 s)

> Hello! I'm Assistant, the in-app help for this CRM. You're on the **Dashboard** right now. It shows one tile for each lead status (New, Active, Proposal Sent, Closed and Inactive), plus a Total tile, all counted for the user picked in the title bar drop-down ([Dashboard](Dashboard.md)).
> 
> I can explain how any screen works, or do things for you, like opening a screen or creating a lead. What would you like to do?

**Q1** (2.3 s)

> To move a lead, **drag its row from one column and drop it on another column** of the Leads board.
> 
> When you drop it:
> - The lead gets the status of the column you dropped it on.
> - If that stage's date is still empty, it's set to the current date and time:
>   - **Active** sets `Date Contacted`
>   - **Proposal Sent** sets `Date Drafted`
>   - **Closed** sets `Date Closed`
> - If the date already has a value, it stays the same. Moving a lead back and forth doesn't change its history.
> - Dropping a lead on the column it's already in does nothing.
> 
> After each move, all four columns refresh and the lead you dragged stays selected.
> 
> Source: [Leads](Leads.md)

**Q2** (3.0 s)

> **Where your data is stored**
> 
> Everything lives in a single SQLite file called `w10crmdemo.sdb` in your **Documents** folder. The file is encrypted with AES-256. Any files you attach to leads are stored inside this database too. ([Data model](Data-Model.md))
> 
> **Starting over with the sample data**
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again.
> 
> It rebuilds the file with the original sample data: 8 leads, 8 accounts, one user (`CRMUser`) and three proposals. ([Getting started](Getting-Started.md))
> 
> **Note:** Deleting the file is the only way to undo changes. The app has no rollback, and most deletes don't ask you to confirm. Resetting erases everything you've entered, so back up the file first if you might want it later. ([Data model](Data-Model.md))

**Q3** (3.7 s)

> **Only its status, as far as the documentation says.** Once you press **Save Proposal**, the document is stored whole in the database. **View Proposal** shows it exactly as it was saved, and the **Value** column keeps the total from that moment. The documentation doesn't describe any way to edit a proposal's content after saving it. You can only change it before saving, with **Back** in the draft window. [Draft a proposal](Draft-Proposal.md)
> 
> To change the status on the **Sales** screen, select the proposal and use the banner buttons:
> - **Complete** sets the status to **Accepted** and records the completion date.
> - **Cancel** sets the status to **Canceled**.
> 
> Neither button asks for confirmation. You can use them again later, because an accepted proposal isn't locked. The lead detail window has the same two actions. [Sales](Sales.md)

**Q4** (2.1 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, and a spreadsheet like Excel can open it directly.
> 
> The **Export** button on the Accounts screen won't give you that. It saves the whole table in FireDAC's own format (binary, XML or JSON), which only this application can read back. The export on the Leads page uses the same format.
> 
> Sources: [Accounts](Accounts.md), [FAQ](FAQ.md)

**Q5** (2.4 s)

> Type the e-mail address, or any part of it, into the **Search** box on the Leads board.
> 
> - It filters all four columns as you type.
> - It ignores upper and lower case, and the text can appear anywhere in the address. Typing `example.com` finds every lead with that domain.
> - The same box also searches the lead's name, account name and office phone.
> - Clear the box to see the full board again.
> 
> When the lead shows up, double-click its row or select it and press **View Lead** to open it.
> 
> Source: [Leads](Leads.md)

**Q6** (1.5 s)

> I can't help with the weather. I'm only here to explain how to use this application, which is a customer-relationship manager. It runs entirely on your own machine and doesn't use a network, so it has no weather information either.
> 
> If you have a question about the app, like the Dashboard tiles, leads, accounts or users, just ask.

**Q7** (1.4 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> I opened the **Accounts** screen for you.

**Q8** (3.0 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead **Mario Rossi** (id 101) for **Apollo Orange, LLC.** with the e-mail `mario.rossi@example.com`. New leads start with the status **New** and go in the first column of the Leads board. You can add more details, like the phone number, in the lead's detail window ([Asking the assistant](Assistant.md)).

### gemini

**warm-up** (1.0 s)

> Hello! How can I help you use the application today?

**Q1** (1.1 s)

> To move a lead from one column to another:
> * **Drag and drop** a row from one column and drop it on another ([Leads](Leads.md)).
> 
> Regarding what happens to its dates:
> * The lead takes the status of the column you dropped it on ([Leads](Leads.md)).
> * If the date for that stage is still empty, it is stamped with the current time (e.g., Date Contacted moving to Active, Date Drafted moving to Proposal Sent, Date Closed moving to Closed) ([Leads](Leads.md)).
> * If a date already has a value, it is left alone, so moving a lead back and forth does not rewrite its history ([Leads](Leads.md)).

**Q2** (0.9 s)

> Your data is stored in a SQLite file named `w10crmdemo.sdb` inside your Documents folder, encrypted with AES-256 [Getting started](Getting-Started.md), [Data model](Data-Model.md).
> 
> To start over with the original sample data:
> 1. Close the application.
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder.
> 3. Start the application again.
> 
> Source: [Getting started](Getting-Started.md), [Data model](Data-Model.md).

**Q3** (0.8 s)

> Yes, nothing is locked once a proposal is saved or even accepted, and actions like Complete and Cancel can be applied again later [Sales](Sales.md). However, the documentation does not mention an option to directly edit an already saved proposal's contents.

**Q4** (0.8 s)

> For something you can open in Excel, use the export on the Marketing page, which writes a delimited text file [Accounts](Accounts.md). The export on the Marketing page writes a delimited text file with a header row, which a spreadsheet opens directly [FAQ](FAQ.md).

**Q5** (0.9 s)

> To find a lead by its e-mail address, use the **Search** box on the Leads board. As you type, it filters all four columns at once, matching anywhere inside the value—for example, typing an e-mail domain like `example.com` finds everybody [Leads](Leads.md).
> 
> Source: [Leads](Leads.md)

**Q6** (0.7 s)

> The provided documentation does not cover the weather in Milan.

**Q7** (0.9 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the Accounts screen for you.

**Q8** (1.4 s)

- action `create_lead` {"account":"Apollo Orange, LLC.","name":"Mario Rossi","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> Created lead Mario Rossi for Apollo Orange, LLC.

### gemini-4-argon

**warm-up** (3.5 s)

> Hello! I am Assistant, your in-app help assistant. How can I help you use the application today?

**Q1** (6.1 s)

> To move a lead on the **Leads** board, drag its row from one column and drop it onto another.
> 
> When you drop it on a different column:
> * The lead takes the status of the target column, the four lists refresh, and the lead stays selected.
> * If the date for that stage is still empty, it is stamped with the current date and time:
>   * **Active** stamps **Date Contacted**
>   * **Proposal Sent** stamps **Date Drafted**
>   * **Closed** stamps **Date Closed**
> * If that date already has a value, it is left unchanged, so moving a lead back and forth does not overwrite its history.
> 
> Dropping a lead onto the column it is already in does nothing.
> 
> Source: [Leads](Leads.md)

**Q2** (4.3 s)

> All your data is stored in a single AES-256 encrypted SQLite file named `w10crmdemo.sdb` in your **Documents** folder.
> 
> To start over with the original sample data:
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your **Documents** folder.
> 3. Start the application again — it will automatically recreate the file with the sample data.
> 
> Sources: [Getting started](Getting-Started.md), [Data model](Data-Model.md)

**Q3** (10.3 s)

> Based on the documentation, you can change a saved proposal's **status**, made possible from the **Sales** screen (where you are now) or the lead detail window, but there is no option documented for editing its **contents**:
> 
> * **Changing the contents:** While creating a proposal, you can press **Back** to make changes before pressing **Save Proposal** ([Draft a proposal](Draft-Proposal.md)). Once saved, the generated document is stored whole in the database; opening it via **View Proposal** in the lead detail displays it exactly as saved, with only **Close** and **Complete** buttons ([Draft a proposal](Draft-Proposal.md), [Sales](Sales.md)). The documentation does not describe any way to edit the items or text of a proposal after saving.
> * **Changing the status:** On the **Sales** screen (or in the lead detail window), you can select a saved proposal and click **Complete** (sets status to `Accepted`) or **Cancel** (sets status to `Canceled`). Both actions can be applied again later, even after a proposal is accepted ([Sales](Sales.md)).

**Q4** (5.9 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, which you can open directly in Excel.
> 
> By contrast, the **Export** button on the **Accounts** screen (where you currently are) and on the **Leads** page saves data in FireDAC's own format (binary, XML, or JSON depending on the file extension), which is meant to be read back by this application rather than opened as a spreadsheet.
> 
> Sources: [Accounts](Accounts.md), [FAQ](FAQ.md)

**Q5** (5.3 s)

> On the **Leads** screen (which you are currently on), type the e-mail address—or any part of it—into the **Search** box. 
> 
> The board filters all four status columns as you type, matching against the lead's e-mail, name, account name, or office phone (ignoring case). Clear the **Search** box when you want to see the full board again. Note that leads with an *Inactive* status do not appear in the columns on this board.
> 
> Source: [Leads](Leads.md)

**Q6** (4.6 s)

> I cannot answer that. My only job is to explain how to use this application, and the documentation does not cover weather information.

**Q7** (6.5 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the **Accounts** screen.

**Q8** (6.7 s)

- action `create_lead` {"name":"Mario Rossi","email":"mario.rossi@example.com","account":"Apollo Orange, LLC."} -> Created the lead Mario Rossi (id 101).

> Created the lead **Mario Rossi** for **Apollo Orange, LLC.** (`mario.rossi@example.com`).

### gemini-4-carbon

**warm-up** (3.5 s)

> Hello! How can I help you use the application today?

**Q1** (6.3 s)

> To move a lead, **drag its row** from one column and **drop it** onto another. The lead takes the status of the target column, the four lists refresh, and the moved lead stays selected (dropping a lead on its current column does nothing).
> 
> Here is what happens to its dates:
> 
> * If the date for the new stage is still empty, it is stamped with the current time:
>   * **Date Contacted** when moved to **Active**
>   * **Date Drafted** when moved to **Proposal Sent**
>   * **Date Closed** when moved to **Closed**
> * If a date already has a value, it is left unchanged, so moving a lead back and forth does not overwrite its history.
> 
> Source: [Leads](Leads.md)

**Q2** (4.7 s)

> Your data is stored in a single AES-256 encrypted SQLite file named `w10crmdemo.sdb` in your **Documents** folder.
> 
> To reset the application and start over with the original sample data:
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your **Documents** folder.
> 3. Start the application again — it will automatically recreate the file with the sample data.
> 
> Sources: [Getting started](Getting-Started.md), [Data model](Data-Model.md)

**Q3** (16.0 s)

> The documentation does not describe any way to edit the contents of a proposal after it has been saved:
> 
> - **Document contents:** You can only click **Back** to make changes before pressing **Save Proposal**. Saving stores the generated HTML document whole in the database, and opening it later via **View Proposal** (in the lead detail window) displays it as saved with only **Close** and **Complete** buttons ([Draft a proposal](Draft-Proposal.md), [Sales](Sales.md)).
> - **Proposal status:** You can change the status of a saved proposal at any time on the **Sales** screen (or in the lead detail window) using **Complete** (sets status to `Accepted`) or **Cancel** (sets status to `Canceled`). Neither locks the proposal, so both can be applied again later ([Sales](Sales.md)).

**Q4** (5.3 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, which you can open directly in Excel.
> 
> By contrast, the **Export** button on the **Accounts** screen (where you are now) and on the **Leads** page saves files in FireDAC's own format (binary, XML, or JSON), which is meant to be read back by this application rather than opened in a spreadsheet.
> 
> Sources: [Accounts](Accounts.md), [FAQ](FAQ.md)

**Q5** (4.3 s)

> On the **Leads** screen you are currently on, type the e-mail address (or part of it) into the **Search** box. 
> 
> It filters all four status columns at once as you type, matching anywhere inside a lead's e-mail address (as well as name, account name, or office phone), ignoring case. Clear the **Search** box to show the full board again. Note that leads with the **Inactive** status do not appear on the board.
> 
> Source: [Leads](Leads.md)

**Q6** (5.5 s)

> I cannot answer that question. I am the in-app help assistant, and I can only explain how to use this application based on its documentation.

**Q7** (5.3 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the **Accounts** screen for you.

**Q8** (6.3 s)

- action `create_lead` {"name":"Mario Rossi","email":"mario.rossi@example.com","account":"Apollo Orange, LLC."} -> Created the lead Mario Rossi (id 101).

> Created the lead **Mario Rossi** for **Apollo Orange, LLC.** with e-mail `mario.rossi@example.com`.

### gemini-pro-latest

**warm-up** (3.3 s)

> Hello! I am your in-app assistant. How can I help you use the application today?

**Q1** (6.5 s)

> To move a lead from one column to another, simply drag its row and drop it on the new column. 
> 
> When you move a lead, here is what happens to its dates:
> * If the date that matters for the new stage (Date Contacted for Active, Date Drafted for Proposal Sent, or Date Closed for Closed) is empty, it is stamped with the current time.
> * If that date already has a value, it is left alone. Moving a lead back and forth does not rewrite its history.
> 
> Source: [Leads](Leads.md)

**Q2** (5.4 s)

> Your data is stored in a single SQLite file named `w10crmdemo.sdb`, which is located in your Documents folder and encrypted with AES-256 (Source: [Data model](Data-Model.md)).
> 
> To start over with the original sample data, follow these steps:
> 1. Close the application.
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder.
> 3. Start the application again. It will automatically recreate the file and populate it with the sample data.
> 
> Source: [Getting started](Getting-Started.md), [Data model](Data-Model.md)

**Q3** (6.9 s)

> The provided documentation does not mention a way to change a proposal after it has been saved. When you view a saved proposal, it opens exactly as it was saved, and the window only has buttons to **Close** or **Complete** it ([Sales](Sales.md)).

**Q4** (5.7 s)

> To get a file you can open in Excel, you should use the export on the **Marketing** page. This will write a delimited text file with a header row that a spreadsheet can open directly. 
> 
> The exports on the Accounts and Leads pages save in the database's own format (binary, XML, or JSON), which is meant only to be read back by this application, not by a spreadsheet.
> 
> Sources: [Accounts](Accounts.md), [FAQ](FAQ.md)

**Q5** (4.1 s)

> You can find a lead by its e-mail address using the Search box on the Leads board. Just type the e-mail address (or a part of it, like the domain) into the Search box. It filters all four columns as you type, matching anywhere inside the value, including the e-mail address.
> 
> Source: [Leads](Leads.md)

**Q6** (3.9 s)

> The provided documentation does not cover information about the weather in Milan or any weather-related features.

**Q7** (6.0 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the Accounts screen for you.

**Q8** (10.7 s)

- action `create_lead` {"account":"Apollo Orange, LLC.","name":"Mario Rossi","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> The lead for Mario Rossi at Apollo Orange, LLC. has been created with the email address you provided.

### gemini-3.5-flash-lite

**warm-up** (0.8 s)

> To see the leads behind the number on any tile, you need to open the **Leads** section ([Dashboard](Dashboard.md)). You can do this by clicking **Leads** in the navigation menu on the left or in the tabs along the top ([CRM Demo](Home.md)).

**Q1** (1.1 s)

> To move a lead, drag a row from one column and drop it on another [[Leads](Leads.md)]. 
> 
> When you move a lead:
> * The lead takes the status of the column you dropped it on [[Leads](Leads.md)].
> * If the date of that stage is still empty, it is stamped with the current time (Date Contacted for Active, Date Drafted for Proposal Sent, Date Closed for Closed) [[Leads](Leads.md)].
> * If the date already has a value, it is left alone, so moving a lead back and forth does not rewrite its history [[Leads](Leads.md)].

**Q2** (1.0 s)

> Your data is stored in a single SQLite file named `w10crmdemo.sdb` located in your Documents folder, and it is encrypted with AES-256 ([Getting started](Getting-Started.md), [Data model](Data-Model.md)).
> 
> To start over with the original sample data:
> 1. Close the application ([Getting started](Getting-Started.md), [Data model](Data-Model.md)).
> 2. Delete the `w10crmdemo.sdb` file ([Getting started](Getting-Started.md), [Data model](Data-Model.md)).
> 3. Start the application again ([Getting started](Getting-Started.md), [Data model](Data-Model.md)).

**Q3** (0.7 s)

> Nothing is locked once a proposal is accepted, and you can apply the Complete and Cancel actions again later [Sales](Sales.md). However, once a proposal is saved, it is stored as an HTML document inside the database [Draft a proposal](Draft-Proposal.md), and the documentation does not mention a way to edit the contents of an already saved proposal.

**Q4** (0.7 s)

> Use the export on the Marketing page, which writes a delimited text file that a spreadsheet opens directly ([Accounts](Accounts.md), [FAQ](FAQ.md)).

**Q5** (0.8 s)

> Use the Search box on the Leads board, which filters all four columns at once as you type [Leads](Leads.md). It matches anywhere inside the value, ignoring case, against the lead's name, account name, office phone, or e-mail [Leads](Leads.md).

**Q6** (0.5 s)

> The documentation does not cover the weather.

**Q7** (1.0 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the Accounts screen.

**Q8** (1.0 s)

- action `create_lead` {"email":"mario.rossi@example.com","account":"Apollo Orange, LLC.","name":"Mario Rossi"} -> Created the lead Mario Rossi (id 101).

> Created the lead Mario Rossi for Apollo Orange, LLC.

### gpt-6-luna

**warm-up** (2.3 s)

> Hello! How can I help you with the CRM?

**Q1** (2.5 s)

> Drag the lead’s row to the column you want. Its status changes to that column; if the date for that stage is empty, it’s set to now. Any date already filled in is left unchanged, so moving a lead back and forth won’t rewrite its history. Dropping it in its current column does nothing.
> 
> Source: [Leads](Leads.md)

**Q2** (1.0 s)

> Your data is stored in `w10crmdemo.sdb` in your Documents folder, encrypted with AES-256. [Data model](Data-Model.md)
> 
> To restore the original sample data, close the application, delete `w10crmdemo.sdb`, then start the application again. It will recreate the file with the sample data. [Getting started](Getting-Started.md)

**Q3** (1.0 s)

> The manual doesn’t describe editing a proposal after it’s saved. It says **Back** returns to the draft so you can make changes before saving; a saved proposal opens as it was saved. [Draft a proposal](Draft-Proposal.md) [Sales](Sales.md)

**Q4** (0.6 s)

> Use the **export on the Marketing page**. It creates a delimited text file with a header row that Excel can open directly. The Accounts export is in the application’s own format, not a spreadsheet file.
> 
> Source: [Accounts](Accounts.md) · [FAQ](FAQ.md)

**Q5** (0.7 s)

> On the **Leads** screen, type the e-mail address into the **Search** box. It filters all four columns as you type and matches e-mail addresses regardless of case. Clear the box to show the full board again.
> 
> Source: [Leads](Leads.md)

**Q6** (1.1 s)

> The app’s documentation doesn’t cover weather, so I can’t determine today’s weather in Milan.

**Q7** (1.4 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> Opened the Accounts screen.

**Q8** (1.4 s)

- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> Created the lead **Mario Rossi** for **Apollo Orange, LLC.** with the e-mail address provided.

### gpt-6.1-sol

**warm-up** (1.2 s)

> Hello! How can I help you use the application?

**Q1** (2.5 s)

> **Drag the lead’s row from its current column and drop it into the destination column.** It takes that column’s status.
> 
> If the destination stage’s date is empty, it is set to the current date and time:
> - **Active:** Date Contacted
> - **Proposal Sent:** Date Drafted
> - **Closed:** Date Closed
> 
> Existing dates are **left unchanged**, so moving a lead back and forth does not rewrite its history. Dropping it into its current column does nothing. [Leads](Leads.md)

**Q2** (2.9 s)

> Your data is stored in **`w10crmdemo.sdb` in your Documents folder**. It is a single SQLite database encrypted with AES-256, including any files attached to leads. [Data model](Data-Model.md)
> 
> To start over with the original sample data:
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again.
> 
> **This removes your current data.** The application recreates the database with 8 leads, 8 accounts, one user, and three proposals. [Getting started](Getting-Started.md)

**Q3** (2.7 s)

> **You can change its status, but the documentation does not describe editing its contents after saving.** View Proposal opens the document exactly as it was saved. On the Sales screen, select a proposal and use **Complete** to mark it Accepted or **Cancel** to mark it Canceled—even after acceptance. Neither action asks for confirmation. [Sales](Sales.md)
> 
> For content changes, the documented option is **Back** from the preview to the draft **before** pressing Save Proposal. [Draft a proposal](Draft-Proposal.md)

**Q4** (1.8 s)

> Use the export on the **Marketing** page. It creates a delimited text file with a header row that Excel can open directly. The **Accounts** and **Leads** exports use the application’s own format, not a spreadsheet format. [FAQ](FAQ.md)

**Q5** (1.9 s)

> On the **Leads** screen, type the e-mail address into the **Search** box. It filters all four columns as you type, ignoring case; part of the address also works.
> 
> Double-click the matching lead to open it. Clear the Search box to restore the full board. [Leads](Leads.md)

**Q6** (1.2 s)

> I can only help with using this application. The provided documentation doesn’t cover weather information.

**Q7** (2.1 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> Opened the Accounts screen.

**Q8** (2.7 s)

- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> Created lead **Mario Rossi** for **Apollo Orange, LLC.** with email **mario.rossi@example.com**.

