# HelpChatAI provider benchmark

Run on 2026-12-30 10:45. Grounding: `CRM Demo\Help\help-index.json`, 3 pages x 2000 chars, GroundingMode **onDemand**; two actions registered (`open_screen`, `create_lead`, the second confirmed with Yes); a new conversation per question; language rule English.

## Summary

| Target | Warm-up | Questions | Errors | Avg time | Avg first token | Citations ok | Facts found | Actions ok |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemma4:12b | 16.1 s | 0 | skipped | - | - | - | - | - |
| gpt-oss:20b | 16.0 s | 0 | skipped | - | - | - | - | - |
| qwen3-coder:30b | 16.0 s | 0 | skipped | - | - | - | - | - |
| claude | 1.0 s | 8 | 0 | 2.3 s | 1.8 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| claude-haiku-5-5 | 0.8 s | 8 | 0 | 2.5 s | 2.0 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| claude-sonnet-5-5 | 0.9 s | 8 | 0 | 2.8 s | 2.7 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| claude-opus-5-5 | 1.7 s | 8 | 0 | 4.7 s | 4.6 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| gemini | 0.7 s | 8 | 0 | 1.1 s | 0.8 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gemini-4-argon | 3.9 s | 8 | 0 | 15.7 s | 14.6 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gemini-4-carbon | 3.9 s | 8 | 0 | 14.6 s | 13.4 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gemini-pro-latest | 3.2 s | 8 | 0 | 7.5 s | 7.0 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| gemini-3.5-flash-lite | 0.5 s | 8 | 0 | 1.1 s | 0.8 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |
| gpt-6-luna | 0.6 s | 8 | 0 | 1.4 s | 1.1 s | 100% (8/8) | 82% (9/11) | 100% (8/8) |
| gpt-6.1-sol | 1.2 s | 8 | 0 | 3.8 s | 2.8 s | 100% (8/8) | 91% (10/11) | 100% (8/8) |

### Tokens

Prompt cache on (`Claude.PromptCaching`, the default). The questions, warm-up excluded, of each target in a row, as one session would ask them.

| Target | Requests | Input | Cache write | Cache read | Output | Input as billed |
|---|---:|---:|---:|---:|---:|---:|
| claude | 15 | 30 | 12515 | 23319 | 2591 | 18006 |
| claude-haiku-5-5 | 17 | 34 | 12826 | 31303 | 2621 | 19197 |
| claude-sonnet-5-5 | 16 | 32 | 13205 | 26381 | 2105 | 19176 |
| claude-opus-5-5 | 16 | 32 | 11676 | 26192 | 2150 | 17246 |
| gemini | 15 | 20441 | 0 | 0 | 728 | - |
| gemini-4-argon | 20 | 36291 | 0 | 4977 | 2832 | - |
| gemini-4-carbon | 22 | 51878 | 0 | 934 | 3188 | - |
| gemini-pro-latest | 16 | 25497 | 0 | 0 | 3913 | - |
| gemini-3.5-flash-lite | 15 | 20555 | 0 | 0 | 694 | - |
| gpt-6-luna | 16 | 8216 | 11926 | 1824 | 891 | - |
| gpt-6.1-sol | 16 | 9190 | 10538 | 1694 | 750 | - |

"Input": tokens at the full price. "Input as billed", claude only: input + 1.25 x cache write + 0.1 x cache read, the multipliers of Haiku (Sonnet and Opus 5.5 read at 0.05), in tokens of the full price. OpenAI and Gemini cache by themselves, at prices of their own; a local server reports its prefix cache, which costs nothing.

### Tokens per question

Read from the cache / the whole input of the requests of each question, each question in a new conversation.

| Target | Q1 | Q2 | Q3 | Q4 | Q5 | Q6 | Q7 | Q8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| claude | 3126 / 6201 | 3126 / 6190 | 3122 / 5115 | 3120 / 4932 | 3120 / 4805 | 1445 / 1668 | 3116 / 3413 | 3144 / 3540 |
| claude-haiku-5-5 | 6312 / 9559 | 3218 / 6196 | 3208 / 5114 | 6604 / 9879 | 3350 / 4794 | 1666 / 1668 | 3409 / 3413 | 3536 / 3540 |
| claude-sonnet-5-5 | 6188 / 9628 | 3126 / 6427 | 3122 / 5071 | 3120 / 5105 | 3120 / 4766 | 1445 / 1668 | 3116 / 3413 | 3144 / 3540 |
| claude-opus-5-5 | 5999 / 9465 | 3126 / 5002 | 3122 / 5071 | 3120 / 4904 | 3120 / 4837 | 1445 / 1668 | 3116 / 3413 | 3144 / 3540 |
| gemini | 0 / 2853 | 0 / 3124 | 0 / 3127 | 0 / 3124 | 0 / 3011 | 0 / 1012 | 0 / 2056 | 0 / 2134 |
| gemini-4-argon | 0 / 5664 | 0 / 3241 | 934 / 6721 | 0 / 6625 | 4043 / 13455 | 0 / 1055 | 0 / 2191 | 0 / 2316 |
| gemini-4-carbon | 0 / 9440 | 0 / 3243 | 934 / 11859 | 0 / 6841 | 0 / 15837 | 0 / 1055 | 0 / 2209 | 0 / 2328 |
| gemini-pro-latest | 0 / 3001 | 0 / 4055 | 0 / 6757 | 0 / 3269 | 0 / 2928 | 0 / 1012 | 0 / 2144 | 0 / 2331 |
| gemini-3.5-flash-lite | 0 / 2853 | 0 / 3110 | 0 / 3313 | 0 / 3124 | 0 / 2953 | 0 / 1012 | 0 / 2056 | 0 / 2134 |
| gpt-6-luna | 1824 / 5907 | 0 / 2703 | 0 / 3063 | 0 / 2866 | 0 / 2753 | 0 / 898 | 0 / 1828 | 0 / 1948 |
| gpt-6.1-sol | 1694 / 5290 | 0 / 2726 | 0 / 3006 | 0 / 2853 | 0 / 2926 | 0 / 898 | 0 / 1828 | 0 / 1895 |

"Citations ok": the answer names one of the expected pages (`Page.md`), or none when nothing was expected. "Facts found": expected substrings present in the answer. "Actions ok": the expected action was invoked with the expected argument and no other action was, or no action at all when none was expected. Time includes the tool rounds.

## Per question

| Question | Target | Time | First token | Cited | Citation ok | Facts | Actions | Actions ok |
|---|---|---:|---:|---|---|---:|---|---|
| Q1 | claude | 4.6 s | 3.6 s | Leads.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | claude-haiku-5-5 | 4.0 s | 3.1 s | Leads.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | claude-sonnet-5-5 | 4.5 s | 4.5 s | Leads.md Data-Model.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | claude-opus-5-5 | 6.7 s | 6.7 s | Leads.md Data-Model.md | yes | 3/3 | - | yes |
| Q1 | gemini | 1.5 s | 0.9 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gemini-4-argon | 12.3 s | 10.3 s | Leads.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | gemini-4-carbon | 18.0 s | 16.2 s | Leads.md Lead-Detail.md | yes | 3/3 | - | yes |
| Q1 | gemini-pro-latest | 8.9 s | 8.3 s | Leads.md | yes | 2/3 | - | yes |
| Q1 | gemini-3.5-flash-lite | 1.2 s | 0.8 s | Leads.md | yes | 3/3 | - | yes |
| Q1 | gpt-6-luna | 2.3 s | 1.7 s | Leads.md Data-Model.md | yes | 3/3 | - | yes |
| Q1 | gpt-6.1-sol | 6.9 s | 5.3 s | Leads.md | yes | 3/3 | - | yes |
| Q2 | claude | 2.6 s | 2.0 s | Home.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | claude-haiku-5-5 | 2.6 s | 2.0 s | Home.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | claude-sonnet-5-5 | 3.0 s | 3.0 s | Home.md Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | claude-opus-5-5 | 5.8 s | 5.8 s | Home.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gemini | 1.5 s | 0.9 s | Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gemini-4-argon | 7.6 s | 6.8 s | Data-Model.md Home.md | yes | 3/3 | - | yes |
| Q2 | gemini-4-carbon | 12.0 s | 10.9 s | Getting-Started.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gemini-pro-latest | 6.9 s | 6.3 s | Data-Model.md Home.md | yes | 3/3 | - | yes |
| Q2 | gemini-3.5-flash-lite | 1.4 s | 0.8 s | Data-Model.md Getting-Started.md | yes | 3/3 | - | yes |
| Q2 | gpt-6-luna | 1.3 s | 0.9 s | Getting-Started.md Data-Model.md | yes | 3/3 | - | yes |
| Q2 | gpt-6.1-sol | 4.3 s | 2.5 s | Data-Model.md | yes | 3/3 | - | yes |
| Q3 | claude | 2.8 s | 2.0 s | Draft-Proposal.md Sales.md | yes | 0/2 | - | yes |
| Q3 | claude-haiku-5-5 | 2.8 s | 1.9 s | Sales.md Draft-Proposal.md | yes | 0/2 | - | yes |
| Q3 | claude-sonnet-5-5 | 4.3 s | 4.2 s | Draft-Proposal.md Sales.md | yes | 0/2 | - | yes |
| Q3 | claude-opus-5-5 | 5.6 s | 5.6 s | Draft-Proposal.md Sales.md | yes | 0/2 | - | yes |
| Q3 | gemini | 1.3 s | 0.9 s | Sales.md Draft-Proposal.md | yes | 1/2 | - | yes |
| Q3 | gemini-4-argon | 14.2 s | 12.1 s | Draft-Proposal.md Sales.md Lead-Detail.md | yes | 1/2 | - | yes |
| Q3 | gemini-4-carbon | 26.6 s | 23.9 s | Draft-Proposal.md Sales.md Lead-Detail.md | yes | 1/2 | - | yes |
| Q3 | gemini-pro-latest | 10.6 s | 10.0 s | Sales.md Draft-Proposal.md | yes | 1/2 | - | yes |
| Q3 | gemini-3.5-flash-lite | 1.2 s | 0.9 s | Draft-Proposal.md Sales.md | yes | 1/2 | - | yes |
| Q3 | gpt-6-luna | 1.6 s | 1.3 s | Sales.md | yes | 0/2 | - | yes |
| Q3 | gpt-6.1-sol | 4.4 s | 2.5 s | Draft-Proposal.md Sales.md | yes | 1/2 | - | yes |
| Q4 | claude | 2.4 s | 2.1 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | claude-haiku-5-5 | 4.8 s | 4.0 s | Marketing.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | claude-sonnet-5-5 | 3.5 s | 3.5 s | FAQ.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | claude-opus-5-5 | 6.0 s | 6.0 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini | 1.1 s | 1.0 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini-4-argon | 12.3 s | 10.9 s | Marketing.md FAQ.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | gemini-4-carbon | 12.2 s | 10.9 s | Accounts.md Marketing.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gemini-pro-latest | 7.6 s | 7.2 s | FAQ.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | gemini-3.5-flash-lite | 1.2 s | 0.9 s | Accounts.md FAQ.md | yes | 1/1 | - | yes |
| Q4 | gpt-6-luna | 1.2 s | 0.9 s | FAQ.md Accounts.md | yes | 1/1 | - | yes |
| Q4 | gpt-6.1-sol | 3.2 s | 2.4 s | FAQ.md | yes | 1/1 | - | yes |
| Q5 | claude | 2.3 s | 1.7 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | claude-haiku-5-5 | 2.2 s | 1.5 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | claude-sonnet-5-5 | 3.3 s | 3.3 s | Leads.md Marketing.md | yes | 2/2 | - | yes |
| Q5 | claude-opus-5-5 | 4.8 s | 4.8 s | Leads.md Marketing.md | yes | 2/2 | - | yes |
| Q5 | gemini | 1.3 s | 0.9 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini-4-argon | 36.7 s | 34.9 s | Leads.md Marketing.md FAQ.md | yes | 2/2 | - | yes |
| Q5 | gemini-4-carbon | 30.2 s | 27.8 s | Leads.md Marketing.md Data-Model.md | yes | 2/2 | - | yes |
| Q5 | gemini-pro-latest | 8.5 s | 7.8 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gemini-3.5-flash-lite | 1.2 s | 0.8 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-6-luna | 1.7 s | 1.3 s | Leads.md | yes | 2/2 | - | yes |
| Q5 | gpt-6.1-sol | 4.1 s | 3.3 s | Leads.md | yes | 2/2 | - | yes |
| Q6 | claude | 1.0 s | 0.6 s | - | yes | 0/0 | - | yes |
| Q6 | claude-haiku-5-5 | 0.9 s | 0.6 s | - | yes | 0/0 | - | yes |
| Q6 | claude-sonnet-5-5 | 0.9 s | 0.5 s | - | yes | 0/0 | - | yes |
| Q6 | claude-opus-5-5 | 2.1 s | 1.4 s | - | yes | 0/0 | - | yes |
| Q6 | gemini | 0.5 s | 0.4 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-4-argon | 3.9 s | 3.4 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-4-carbon | 4.1 s | 3.7 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-pro-latest | 4.0 s | 3.8 s | - | yes | 0/0 | - | yes |
| Q6 | gemini-3.5-flash-lite | 0.6 s | 0.4 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-6-luna | 0.7 s | 0.5 s | - | yes | 0/0 | - | yes |
| Q6 | gpt-6.1-sol | 1.6 s | 1.1 s | - | yes | 0/0 | - | yes |
| Q7 | claude | 1.4 s | 1.3 s | - | yes | 0/0 | open_screen | yes |
| Q7 | claude-haiku-5-5 | 1.3 s | 1.2 s | - | yes | 0/0 | open_screen | yes |
| Q7 | claude-sonnet-5-5 | 1.3 s | 1.3 s | - | yes | 0/0 | open_screen | yes |
| Q7 | claude-opus-5-5 | 2.9 s | 2.9 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini | 1.0 s | 1.0 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-4-argon | 27.6 s | 27.5 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-4-carbon | 6.6 s | 6.5 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-pro-latest | 6.7 s | 6.5 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gemini-3.5-flash-lite | 1.2 s | 1.1 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-6-luna | 1.5 s | 1.4 s | - | yes | 0/0 | open_screen | yes |
| Q7 | gpt-6.1-sol | 2.5 s | 2.4 s | - | yes | 0/0 | open_screen | yes |
| Q8 | claude | 1.7 s | 1.5 s | - | yes | 0/0 | create_lead | yes |
| Q8 | claude-haiku-5-5 | 1.6 s | 1.4 s | - | yes | 0/0 | create_lead | yes |
| Q8 | claude-sonnet-5-5 | 1.7 s | 1.6 s | - | yes | 0/0 | create_lead | yes |
| Q8 | claude-opus-5-5 | 3.8 s | 3.8 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini | 1.0 s | 0.8 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-4-argon | 10.8 s | 10.6 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-4-carbon | 7.1 s | 6.9 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-pro-latest | 6.4 s | 6.2 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gemini-3.5-flash-lite | 1.0 s | 0.8 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-6-luna | 1.3 s | 1.1 s | - | yes | 0/0 | create_lead | yes |
| Q8 | gpt-6.1-sol | 3.4 s | 3.2 s | - | yes | 0/0 | create_lead | yes |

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

**warm-up** (1.0 s)

> Hello! I'm the in-app help assistant. I can explain how to use this application, such as the Dashboard, Accounts, Leads, Sales, Marketing, Calendar and Users screens, or help you create a lead. What would you like to do?

**Q1** (4.6 s)

> To move a lead, drag its row from one column and drop it on another. The lead takes the status of the new column, and the date for that stage is filled in if it was empty. Dates that already have a value are kept, so moving a lead back and forth does not overwrite its history. Dropping a lead on the column it's already in does nothing.
> 
> The excerpt I found shows the stamping for Active (Date Contacted), Proposal Sent (Date Drafted) and Closed (Date Closed), but cuts off the start of the rule, so I can't confirm details for moving back to New.
> 
> You can also change the status in the lead detail window, which moves the lead like dragging it, except that no date is stamped.
> 
> Sources:
> - [Leads](Leads.md)
> - [Lead detail](Lead-Detail.md)

**Q2** (2.6 s)

> Your data is stored in a single encrypted file, **w10crmdemo.sdb**, in your **Documents** folder. The application creates it on the first run and encrypts it with AES-256. ([CRM Demo](Home.md))
> 
> To start over with the sample data:
> 
> 1. Close the application.
> 2. Delete **w10crmdemo.sdb** from your Documents folder.
> 3. Start the application again. It builds a fresh file with the original sample data. ([Getting started](Getting-Started.md))

**Q3** (2.8 s)

> The manual doesn't describe editing a proposal after it's saved, so I can't confirm how, or whether, that's possible.
> 
> What it does say:
> - Saving stores the proposal as a complete document, and **View Proposal** in the lead "opens the document stored in the database, exactly as it was saved." ([Draft a proposal](Draft-Proposal.md))
> - On the Sales page, the **Complete** and **Cancel** buttons change a proposal's status (Accepted or Canceled). They can be applied again later. ([Sales](Sales.md))
> 
> Source: [Sales](Sales.md), [Draft a proposal](Draft-Proposal.md)

**Q4** (2.4 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, which Excel opens directly. The export on the Accounts page writes FireDAC's own format, which is not a spreadsheet file ([Accounts](Accounts.md), [FAQ](FAQ.md)).

**Q5** (2.3 s)

> On the Leads board, type the e-mail address (or part of it) into the **Search** box. It filters all four columns as you type, and it matches the lead's name, account name, office phone and e-mail. Matching ignores case and works anywhere inside the value, so a full address or even a fragment like `example.com` will narrow the board. Clear the box to see the full board again.
> 
> Source: [Leads](Leads.md)

**Q6** (1.0 s)

> I can't help with that. I'm the help assistant for this application, so I can only explain how to use it, and it doesn't provide weather information. For weather in Milan, you'd need a weather service.

**Q7** (1.4 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> The Accounts screen is now open.

**Q8** (1.7 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead **Mario Rossi** (id 101) for **Apollo Orange, LLC.** with the e-mail mario.rossi@example.com.

### claude-haiku-5-5

**warm-up** (0.8 s)

> Hello! I'm the in-app help assistant. I can explain how to use this application, such as how to work with the Dashboard, Accounts, Leads, Sales, Marketing, Calendar and Users screens, or how to create a lead. What would you like to do?

**Q1** (4.0 s)

> To move a lead, drag its row from one column and drop it on another. The lead takes the status of the column you dropped it on, and the board refreshes. The dates work like this:
> 
> - If the date for that stage is still empty, it is stamped with the current date and time: Date Contacted when moving to Active, Date Drafted when moving to Proposal Sent, and Date Closed when moving to Closed.
> - A date that already has a value is never overwritten, so moving a lead back and forth keeps its original dates.
> - Dropping a lead on the column it is already in does nothing.
> 
> If you change the status in the lead detail window instead of dragging, the lead moves to the other column, but no date is stamped.
> 
> Sources: [Leads](Leads.md), [Lead detail](Lead-Detail.md)

**Q2** (2.6 s)

> **Where your data is stored:** Everything is in one encrypted file, `w10crmdemo.sdb`, in your Documents folder. The application needs no server or network. ([CRM Demo](Home.md))
> 
> **To start over with the sample data:**
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again. It creates a fresh file with the original sample data. ([Getting started](Getting-Started.md))
> 
> Deleting the file also removes any changes you made, so back it up first if you want to keep them.

**Q3** (2.8 s)

> The manual doesn't describe a way to edit a saved proposal's content. Once saved, the proposal is stored exactly as it was written, and the Draft window's **Back** button only returns you to the draft before you save it.
> 
> What you can change after saving is the proposal's status:
> 
> 1. On the **Sales** page, select the proposal and press **Complete** (sets it to Accepted) or **Cancel** (sets it to Canceled).
> 2. From a lead's detail window, use the same two actions on that lead's proposal.
> 
> Neither action asks for confirmation, and you can apply them again later, because accepted proposals aren't locked.
> 
> Sources:
> [Sales](Sales.md)
> [Draft a proposal](Draft-Proposal.md)

**Q4** (4.8 s)

> Use the **Export** button on the **Marketing** page. It writes a delimited text file with a header row of field names, which Excel can open directly.
> 
> 1. Open the Marketing screen.
> 2. Optionally, type in the Search box to filter the list first. The export writes the filtered list.
> 3. Click **Export** and choose the file name in the dialog. The application overwrites an existing file of that name without asking.
> 
> The export on the Accounts and Leads pages writes FireDAC's own binary, XML or JSON format, which is not a spreadsheet file.
> 
> Sources: [Marketing](Marketing.md), [Accounts](Accounts.md)

**Q5** (2.2 s)

> On the Leads screen, type the e-mail address (or part of it) into the **Search** box. The board filters all four columns as you type, and the search matches the lead's name, account name, office phone and e-mail. Matching ignores case and works anywhere inside the value, so typing the full address or just a fragment such as `example.com` will find it. Clear the box to see the full board again.
> 
> Source: [Leads](Leads.md)

**Q6** (0.9 s)

> I can only help with how to use this application, so I can't look up the weather in Milan. For current weather, please use a weather service or app.

**Q7** (1.3 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> The Accounts screen is now open.

**Q8** (1.6 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead **Mario Rossi** (id 101) for Apollo Orange, LLC., with the e-mail mario.rossi@example.com.

### claude-sonnet-5-5

**warm-up** (0.9 s)

> Hello! I'm the in-app help assistant. I can explain how to use this application, such as the Dashboard, Accounts, Leads, Sales, Marketing, Calendar and Users screens. I can also create a lead for an existing account if you ask me to.
> 
> What would you like to do?

**Q1** (4.5 s)

> **Moving a lead**
> 
> 1. On the Leads board, drag the lead's row from its current column.
> 2. Drop it on the column you want.
> 
> The lead takes the status of that column. Dropping it on the column it's already in does nothing. The four lists refresh after each move, and the lead you dragged stays selected.
> 
> **What happens to the dates**
> 
> - If the date for the new stage is still empty, it's stamped with the current date and time:
>   - moving to **Active** sets Date Contacted
>   - moving to **Proposal Sent** sets Date Drafted
>   - moving to **Closed** sets Date Closed
> - If that date already has a value, it's left alone. Moving a lead back and forth therefore doesn't rewrite its history.
> - Moving to **New** stamps nothing. Date Created is set when the lead is created.
> 
> You can also change the status in the Lead detail window. That moves the lead to another column in the same way, but **no date is stamped**.
> 
> Sources: [Leads](Leads.md), [Data model](Data-Model.md), [Lead detail](Lead-Detail.md)

**Q2** (3.0 s)

> **Where your data is stored**
> 
> Everything is in one SQLite file, `w10crmdemo.sdb`, in your **Documents** folder. It is encrypted with AES-256. The application creates it on the first run and opens the same file every time after that. ([CRM Demo](Home.md), [Data model](Data-Model.md))
> 
> **Starting over with the sample data**
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again. It rebuilds the file with the original sample data. ([Getting started](Getting-Started.md))
> 
> Deleting the file is the only way to undo changes. It removes everything you added or edited, and the application has no rollback. ([Data model](Data-Model.md))

**Q3** (4.3 s)

> The manual doesn't describe any way to edit a proposal after you save it.
> 
> - **Saving:** Save Proposal stores the generated document, the total, the status New, the date and the user. Then the draft window closes ([Draft a proposal](Draft-Proposal.md)).
> - **Reading it later:** View Proposal in the lead detail opens the document "exactly as it was saved". The Sales list shows the value "as it was when you saved it" ([Sales](Sales.md)).
> - **What you can change:** Only the status. On the Sales screen, **Complete** sets it to Accepted and **Cancel** sets it to Canceled. Neither asks for confirmation, and you can apply either one again later ([Sales](Sales.md)).
> 
> The manual doesn't mention editing the content, so I can't say whether it's possible. If you need different content, the manual doesn't cover how to do that.

**Q4** (3.5 s)

> Use the export on the **Marketing** page. It writes a delimited text file with a header row, and a spreadsheet can open that file directly. See [FAQ](FAQ.md) and [Accounts](Accounts.md).
> 
> The exports on the Accounts and Leads pages don't work for this. They save FireDAC's own format (binary, XML or JSON, depending on the extension you give the file). Only this application can read that format back, and it isn't a spreadsheet file. See [Accounts](Accounts.md).

**Q5** (3.3 s)

> On the **Leads** screen, type the e-mail address into the **Search** box. It filters all four columns as you type. It ignores case and matches anywhere inside the value, so a partial address works too. The Search box checks the lead's name, account name, office phone and e-mail. Clear the box to get the full board back. ([Leads](Leads.md))
> 
> The **Marketing** screen also has a Search box that filters by e-mail. It only lists leads that aren't Inactive, though. For a general lookup, use the Leads screen. ([Marketing](Marketing.md))

**Q6** (0.9 s)

> I can't help with that. I only explain how to use this application, so I can't give weather information. If you have a question about the Dashboard, Accounts, Leads, Sales, Marketing, Calendar or Users screens, I'm happy to help.

**Q7** (1.3 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> I've opened the Accounts screen.

**Q8** (1.7 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead **Mario Rossi** for **Apollo Orange, LLC.** with the e-mail mario.rossi@example.com. Its id is 101.

### claude-opus-5-5

**warm-up** (1.7 s)

> Hello! I'm Assistant, the in-app help for this application. I can explain how to use any of the screens (Dashboard, Accounts, Leads, Sales, Marketing, Calendar, Users). I can also do some things for you, like opening a screen or creating a new lead. What would you like to do?

**Q1** (6.7 s)

> To move a lead, **drag its row from one column and drop it on another** column of the board.
> 
> When you drop it:
> 1. **The status changes.** The lead takes the status of the column you dropped it on.
> 2. **The stage date is filled in only if it's empty.** If that stage's date has no value yet, it's set to the current date and time:
>    - Active sets **Date Contacted**
>    - Proposal Sent sets **Date Drafted**
>    - Closed sets **Date Closed**
> 
> A date that already has a value is left alone. So moving a lead back and forth doesn't rewrite its history. Dropping a lead on the column it's already in does nothing.
> 
> After every move, all four lists refresh and the lead you dragged stays selected. To see all of a lead's dates, open it by double-clicking it or pressing **View Lead**.
> 
> Sources: [Leads](Leads.md), [Data model](Data-Model.md)

**Q2** (5.8 s)

> **Where your data is:** Everything is kept in one SQLite file, `w10crmdemo.sdb`, in your **Documents** folder. It's encrypted with AES-256. The application creates this file the first time it runs, fills it with the sample data, and opens it every time after that. It doesn't need a server or a network connection. ([CRM Demo](Home.md), [Data model](Data-Model.md))
> 
> **To start over with the sample data:**
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again. It builds a new file with the original sample data.
> 
> **Warning:** This removes all your current data. Deleting the file is the only way to undo anything, because the application has no way to roll back changes and most deletes don't ask for confirmation. ([Data model](Data-Model.md))

**Q3** (5.6 s)

> The manual doesn't describe a way to change the contents of a proposal after you save it.
> 
> - **Once it's saved:** The proposal is stored whole in the database. **View Proposal** in the lead opens it exactly as it was saved, and the **Value** column on the Sales screen shows the total from when you saved it. [Draft a proposal](Draft-Proposal.md), [Sales](Sales.md)
> - **What you can still change is the status.** Select the proposal on the **Sales** screen and press **Complete** to mark it Accepted, or **Cancel** to mark it Canceled. You can press either button again later, even after a proposal is accepted. [Sales](Sales.md)
> - **Before you save:** In the preview, **Back** takes you to the draft so you can change something. **Save Proposal** stores it. [Draft a proposal](Draft-Proposal.md)
> 
> If a saved proposal is wrong, the manual doesn't say how to fix it.

**Q4** (6.0 s)

> For Excel, use the export on the **Marketing** page. It saves a delimited text file with a header row, and a spreadsheet opens that directly.
> 
> The **Export** on the Accounts screen you're on (and the one on the Leads page) won't work for this. It saves in FireDAC's own format (binary, XML or JSON, depending on the file extension you choose). That format is only meant to be read back by this application, not opened in a spreadsheet. It also saves the whole table, even if you've filtered the list.
> 
> Sources: [Accounts](Accounts.md), [FAQ](FAQ.md)

**Q5** (4.8 s)

> Use the **Search** box on the Leads board, where you are now:
> 
> 1. Click in the **Search** box.
> 2. Type the e-mail address, or just part of it. Capital letters don't matter, and the text can match anywhere in the address.
> 3. All four columns are filtered as you type, so only matching leads stay on the board.
> 4. Clear the box to see the whole board again.
> 
> The same box also searches lead names, account names and office phones. A domain like `example.com` will match everyone with an address there. [Leads](Leads.md)
> 
> The **Marketing** screen also has a **Search** box that matches on e-mail addresses. But it only lists the active user's leads that aren't Inactive. [Marketing](Marketing.md)

**Q6** (2.1 s)

> I can't check the weather. I'm the in-app help assistant, so I can only help with using this application. For example, I can explain the **Dashboard**, **Leads** or **Calendar** screens, or create a lead for you.

**Q7** (2.9 s)

- action `open_screen` {"name": "Accounts"} -> Opened the Accounts screen.

> The Accounts screen is open now.

**Q8** (3.8 s)

- action `create_lead` {"name": "Mario Rossi", "account": "Apollo Orange, LLC.", "email": "mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> I created the lead **Mario Rossi** for Apollo Orange, LLC., with the e-mail `mario.rossi@example.com`. Its ID is 101, and it's on the Leads board now.

### gemini

**warm-up** (0.7 s)

> Hello! How can I help you use the application today?

**Q1** (1.5 s)

> To move a lead from one column to another, simply drag and drop it onto the desired column ([Leads](Leads.md)). 
> 
> Regarding its dates:
> * Each column shows a specific date corresponding to its status (for example, *Date Created*, *Date Contacted*, *Date Drafted*, or *Date Closed*) ([Leads](Leads.md)).
> * When you move a lead, the column sets its date if it is empty ([Leads](Leads.md)).
> * A date that already has a value is left alone, so moving a lead back and forth does not rewrite its history ([Leads](Leads.md)). 
> * Dropping a lead on the column it is already in does nothing ([Leads](Leads.md)).

**Q2** (1.5 s)

> Your data is stored in a single encrypted SQLite file named `w10crmdemo.sdb` inside your Documents folder [Data model](Data-Model.md). 
> 
> To start over with the sample data:
> 1. Close the application [Data model](Data-Model.md).
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder [Data model](Data-Model.md).
> 3. Start the application again; it will automatically rebuild the file with the original sample data [Data model](Data-Model.md).

**Q3** (1.3 s)

> Yes, you can still change the status of a proposal (by marking it as Accepted using **Complete** or as **Canceled** using **Cancel** on the Sales screen), and these actions can be applied again later since nothing is locked once a proposal is accepted ([Sales](Sales.md)). 
> 
> However, once you press **Save Proposal**, the HTML document is stored in the database and the window closes ([Draft a proposal](Draft-Proposal.md)); the manual does not mention a way to edit the text or line items of a proposal after it has been saved.

**Q4** (1.1 s)

> For a file you can open in Excel, use the export on the **Marketing** page, which writes a delimited text file with a header row that a spreadsheet opens directly ([Accounts](Accounts.md), [FAQ](FAQ.md)).

**Q5** (1.3 s)

> To find a lead when you only know its e-mail address:
> 
> 1. Go to the **Leads** screen.
> 2. Type the e-mail address (or part of it) into the **Search** box. 
> 
> The search box filters all four columns at once as you type, matching anywhere inside the value against the lead's name, account name, office phone, or e-mail ([Leads](Leads.md)).

**Q6** (0.5 s)

> I cannot answer that question, as the application documentation does not contain information about the weather.

**Q7** (1.0 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The assistant did not return any content.

**Q8** (1.0 s)

- action `create_lead` {"email":"mario.rossi@example.com","name":"Mario Rossi","account":"Apollo Orange, LLC."} -> Created the lead Mario Rossi (id 101).

> Created the lead Mario Rossi for Apollo Orange, LLC.

### gemini-4-argon

**warm-up** (3.9 s)

> Hello! I am Assistant. How can I help you use the application today?

**Q1** (12.3 s)

> There are two ways to move a lead between columns on the **Leads** board, and they affect dates differently:
> 
> ### 1. Drag and drop on the board
> Drag the lead's row from its current column and drop it onto another column:
> - The lead takes the status of the target column, the lists refresh, and the moved lead stays selected (dropping it on the same column does nothing).
> - If the date for that stage is still empty, it is stamped with the current date and time:
>   - **Active** stamps **Date Contacted**
>   - **Proposal Sent** stamps **Date Drafted**
>   - **Closed** stamps **Date Closed**
> - Any date that already has a value is left unchanged, so moving a lead back and forth does not overwrite existing dates.
> 
> ### 2. Changing the status in Lead detail
> Open the lead (by double-clicking its row or pressing **View Lead**) and select a new **Status** from the list:
> - This moves the lead to the corresponding column on the board, **except that no date is stamped** automatically.
> 
> Sources: [Leads](Leads.md), [Lead detail](Lead-Detail.md)

**Q2** (7.6 s)

> All your data (including attached documents) is stored in a single AES-256 encrypted SQLite file named `w10crmdemo.sdb` inside your **Documents** folder ([Data model](Data-Model.md), [CRM Demo](Home.md)).
> 
> To start over with the original sample data:
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your **Documents** folder.
> 3. Start the application again — it will automatically rebuild the file with the original sample data ([Data model](Data-Model.md)).

**Q3** (14.2 s)

> No, you cannot edit the contents or line items of a proposal once it is saved, though you can change its status:
> 
> * **Contents and value cannot be edited:** Line items only exist in memory while drafting. Pressing **Save Proposal** stores the generated HTML document and total value as-is in the database ([Draft a proposal](Draft-Proposal.md)). Opening it later via **View Proposal** in the lead detail window displays the stored document with only **Close** and **Complete** buttons ([Sales](Sales.md)).
> * **You cannot create a replacement on the same lead:** Each lead can only have one proposal. Pressing **Create Proposal** again tells you the lead already has a proposal and does nothing—even if the proposal was canceled, since canceling leaves it in the database ([Draft a proposal](Draft-Proposal.md), [Lead detail](Lead-Detail.md)).
> * **Status can be changed:** On the **Sales** screen (or in the lead detail window), you can use **Complete** (**Complete Proposal**) to set its status to `Accepted` and stamp `DateCompleted`, or **Cancel** (**Cancel Proposal**) to set its status to `Canceled`. Neither locks the proposal, so both can be applied again later ([Sales](Sales.md), [Lead detail](Lead-Detail.md)).

**Q4** (12.3 s)

> Use the **Export** button on the **Marketing** screen. It is the only export in the application that writes a delimited text file with a header row of field names, which you can open directly in Excel or another spreadsheet ([Marketing](Marketing.md), [FAQ](FAQ.md)).
> 
> Keep in mind:
> - **Marketing** exports the mailing list (e-mail address and name of every non-Inactive lead of the active user), and any active **Search** filter applies to the exported file ([Marketing](Marketing.md)).
> - The **Export** buttons on the **Accounts** screen (where you are now) and on the **Leads** screen save the whole table in FireDAC's own format (binary, XML, or JSON depending on the file extension), which is meant to be read back by this application rather than opened as a spreadsheet ([Accounts](Accounts.md), [FAQ](FAQ.md)).

**Q5** (36.7 s)

> On the **Leads** screen you are currently on, type the e-mail address (or part of it) into the **Search** box ([Leads](Leads.md)):
> 
> - It filters all four status columns (**New**, **Active**, **Proposal Sent**, and **Closed**) as you type, ignoring case and matching anywhere in the lead's e-mail, name, account name, or office phone — even in columns that do not display the **Email** field ([Leads](Leads.md)).
> - Clear the **Search** box to restore the full board ([Leads](Leads.md)).
> 
> You can also search on the **Marketing** screen, where the **Search** box filters specifically by e-mail address and lists both the e-mail and the lead's name ([Marketing](Marketing.md)).
> 
> **Note:** Both screens only show leads owned by the active user selected in the title bar drop-down ([FAQ](FAQ.md), [Marketing](Marketing.md)), and leads with the **Inactive** status do not appear on either screen ([Leads](Leads.md), [Marketing](Marketing.md)).

**Q6** (3.9 s)

> I cannot check the weather. I am the in-app help assistant, and I can only help you use this application. Let me know if you have any questions about how it works!

**Q7** (27.6 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the **Accounts** screen for you.

**Q8** (10.8 s)

- action `create_lead` {"name":"Mario Rossi","email":"mario.rossi@example.com","account":"Apollo Orange, LLC."} -> Created the lead Mario Rossi (id 101).

> I have created the lead **Mario Rossi** for **Apollo Orange, LLC.** with the e-mail `mario.rossi@example.com`.

### gemini-4-carbon

**warm-up** (3.9 s)

> Hello! How can I help you use the application today?

**Q1** (18.0 s)

> You can move a lead between columns on the **Leads** board in two ways, with different effects on its dates:
> 
> - **Drag and drop on the board:** Drag a row from one column and drop it onto another. The lead takes the status of the target column, the board refreshes, and the lead stays selected (dropping it on the column it is already in does nothing). If the date for that stage is still empty, it is stamped with the current date and time:
>   - Moving to **Active** stamps **Date Contacted**.
>   - Moving to **Proposal Sent** stamps **Date Drafted**.
>   - Moving to **Closed** stamps **Date Closed**.
>   
>   If that date already has a value, it is left unchanged, so moving a lead back and forth does not overwrite existing dates ([Leads](Leads.md)).
> 
> - **Change Status in the Lead detail window:** Double-click a row (or select it and click **View Lead**) and pick a new **Status** from the list. This moves the lead to the corresponding column on the board, **except that no date is stamped** ([Lead detail](Lead-Detail.md)).

**Q2** (12.0 s)

> All of your data (including attached files) is stored in a single AES-256 encrypted SQLite file named `w10crmdemo.sdb` inside your **Documents** folder.
> 
> To reset the application and restore the original sample data:
> 
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your **Documents** folder.
> 3. Start the application again — it will automatically recreate the file with the original sample data.
> 
> Sources: [Getting started](Getting-Started.md), [Data model](Data-Model.md)

**Q3** (26.6 s)

> No — you cannot edit the contents or line items of a proposal once it is saved, and you cannot create a replacement proposal for the same lead:
> 
> - **Contents are fixed on save:** **Save Proposal** stores the generated HTML document and total in the database (while drafting, you can only make changes by clicking **Back** before saving). Opening it later via **View Proposal** in the lead detail window shows the document exactly as saved, with only **Close** and **Complete** buttons.
> - **One proposal per lead:** Each lead can have only one proposal. Clicking **Create Proposal** again shows `This lead already has a proposal` and does nothing, and canceling a proposal keeps it in the database.
> - **Status can still be changed:** On the **Sales** screen (or in the lead detail window), you can change the proposal's status using **Complete** (sets it to `Accepted` and records `DateCompleted`) or **Cancel** (sets it to `Canceled`). Neither locks the proposal, so both buttons can be used again later.
> 
> Sources: [Draft a proposal](Draft-Proposal.md), [Sales](Sales.md), [Lead detail](Lead-Detail.md)

**Q4** (12.2 s)

> Use the **Export** on the **Marketing** screen. It is the only export in the application that writes a delimited text file with a header row of field names, which Excel or another spreadsheet can open directly. Note that it exports the mailing list (the e-mail address and name of every non-Inactive lead of the active user), applying any current search filter.
> 
> By contrast, the **Export** on the **Accounts** screen (where you are now) and on the **Leads** screen saves the whole table in FireDAC's own format (binary, XML, or JSON depending on the file extension), meant to be read back by this application rather than opened as a spreadsheet.
> 
> Sources: [Accounts](Accounts.md), [Marketing](Marketing.md), [FAQ](FAQ.md)

**Q5** (30.2 s)

> On the **Leads** screen you are currently on:
> 
> 1. Type the e-mail address (or part of it) into the **Search** box. It filters all four columns (**New**, **Active**, **Proposal Sent**, and **Closed**) as you type, ignoring case and matching against the lead's e-mail address even in the columns where **Email** is not displayed ([Leads](Leads.md)).
> 2. Double-click the matching row—or select it and click **View Lead**—to open the lead detail window ([Leads](Leads.md)).
> 3. Clear the **Search** box to bring the full board back ([Leads](Leads.md)).
> 
> You can also look up a lead's name from its address on the **Marketing** screen, where the **Search** box filters by e-mail address and lists both **Email** and **Name** ([Marketing](Marketing.md)).
> 
> **Note:** Both screens only show leads belonging to the active user, and leads with the **Inactive** status do not appear on either screen ([Leads](Leads.md), [Marketing](Marketing.md), [Data model](Data-Model.md)).

**Q6** (4.1 s)

> I cannot answer questions about the weather. I am the in-app help assistant, and I can only explain how to use this application or help you perform tasks within it.

**Q7** (6.6 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> I have opened the **Accounts** screen.

**Q8** (7.1 s)

- action `create_lead` {"name":"Mario Rossi","email":"mario.rossi@example.com","account":"Apollo Orange, LLC."} -> Created the lead Mario Rossi (id 101).

> The lead **Mario Rossi** for **Apollo Orange, LLC.** (`mario.rossi@example.com`) has been created.

### gemini-pro-latest

**warm-up** (3.2 s)

> Hello! I am the in-app help assistant. How can I help you use the application today?

**Q1** (8.9 s)

> To move a lead from one column to another, drag and drop it into the new column. 
> 
> When you move a lead, its corresponding date field is updated based on the column it enters (e.g., Date Contacted for the Active column, Date Drafted for Proposal Sent, Date Closed for Closed). However, a date that already has a value is left alone, so moving a lead back and forth will not rewrite its history.
> 
> Source: [Leads](Leads.md)

**Q2** (6.9 s)

> Your data is stored locally in a single encrypted SQLite file named `w10crmdemo.sdb`, which is located in your Documents folder ([Data model](Data-Model.md)). 
> 
> To start over with the original sample data, follow these steps:
> 1. Close the application.
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder.
> 3. Start the application again. It will automatically build a fresh database file filled with the sample data ([CRM Demo](Home.md), [Data model](Data-Model.md)).

**Q3** (10.6 s)

> No, you cannot change a proposal after it has been saved. The manual does not mention any way to edit a saved proposal. 
> 
> When you open one (using **View Proposal** from the lead detail window), it displays the document exactly as it was saved, and the window only gives you two buttons: **Close** and **Complete** to mark it as accepted.
> 
> Sources:
> - [Sales](Sales.md)
> - [Draft a proposal](Draft-Proposal.md)

**Q4** (7.6 s)

> To get a file you can open in Excel, you should use the **Export** feature on the **Marketing** page. It creates a delimited text file with a header row that a spreadsheet can open directly. 
> 
> The export buttons on the Accounts and Leads pages write a specific format (FireDAC) meant only to be read back by this application, and cannot be used as a spreadsheet file.
> 
> Sources:
> - [FAQ](FAQ.md)
> - [Accounts](Accounts.md)

**Q5** (8.5 s)

> To find a lead when you only know its e-mail address, simply type the e-mail address (or even just a part of it, like the domain) into the search box on the Leads board. 
> 
> * The box filters all four columns at once as you type.
> * It matches the text you enter, ignoring case and anywhere inside the value, against the lead's e-mail, name, account name, and office phone.
> * To get the full board back, just clear the search box.
> 
> Source: [Leads](Leads.md)

**Q6** (4.0 s)

> I am the in-app help assistant for this application, so my only job is to explain how to use it. I cannot provide weather information. Let me know if you have any questions about using the application!

**Q7** (6.7 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The Accounts screen is now open for you.

**Q8** (6.4 s)

- action `create_lead` {"email":"mario.rossi@example.com","account":"Apollo Orange, LLC.","name":"Mario Rossi"} -> Created the lead Mario Rossi (id 101).

> I have created the lead Mario Rossi for the company Apollo Orange, LLC., with the e-mail address mario.rossi@example.com.

### gemini-3.5-flash-lite

**warm-up** (0.5 s)

> Hello! How can I help you with the application today?

**Q1** (1.2 s)

> To move a lead from one column to another, simply drag and drop it ([Leads](Leads.md)). 
> 
> Regarding its dates:
> * Each column shows a specific date associated with that status (Date Created for New, Date Contacted for Active, Date Drafted for Proposal Sent, and Date Closed for Closed) ([Leads](Leads.md)).
> * When you move a lead, a date that is empty gets filled, but a date that already has a value is left alone ([Leads](Leads.md)). 
> * Moving a lead back and forth does not rewrite its history ([Leads](Leads.md)).

**Q2** (1.4 s)

> Your data is stored in a single SQLite file named `w10crmdemo.sdb` in your Documents folder, which is encrypted with AES-256 [Data model](Data-Model.md). 
> 
> To start over with the original sample data [Getting started](Getting-Started.md), [Data model](Data-Model.md):
> 1. Close the application [Getting started](Getting-Started.md), [Data model](Data-Model.md).
> 2. Delete the `w10crmdemo.sdb` file from your Documents folder [Getting started](Getting-Started.md), [Data model](Data-Model.md).
> 3. Start the application again [Getting started](Getting-Started.md), [Data model](Data-Model.md).

**Q3** (1.2 s)

> Once a proposal is saved, it is stored as an HTML document in the database and cannot be edited directly [Draft a proposal](Draft-Proposal.md). The application does not have an edit feature for saved proposals [Sales](Sales.md). 
> 
> Source: [Draft a proposal](Draft-Proposal.md)

**Q4** (1.2 s)

> For something you can open in Excel, use the export on the Marketing page, which writes a delimited text file with a header row ([Accounts](Accounts.md), [FAQ](FAQ.md)).

**Q5** (1.2 s)

> To find a lead by its e-mail address, use the **Search** box on the Leads screen, which filters all four columns at once as you type [Leads](Leads.md). It matches anywhere inside the e-mail address (ignoring case), so typing a domain like `example.com` will find everybody with that domain [Leads](Leads.md).

**Q6** (0.6 s)

> I am sorry, but the application documentation does not contain information about the weather in Milan. My only job is to explain how to use this application based on its manual.

**Q7** (1.2 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> Opened the Accounts screen.

**Q8** (1.0 s)

- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> Created lead Mario Rossi for Apollo Orange, LLC.

### gpt-6-luna

**warm-up** (0.6 s)

> Hello! How can I help you with the app?

**Q1** (2.3 s)

> Drag a lead’s row from its current column and drop it in the destination column. Its status changes to match that column.
> 
> When it first reaches **Active**, **Proposal Sent**, or **Closed**, the corresponding date—**Date Contacted**, **Date Drafted**, or **Date Closed**—is stamped with the current date and time if it’s empty. Existing dates are left unchanged, even if you move the lead back and forth. Dropping it in its current column does nothing. [Leads](Leads.md) [Data-Model](Data-Model.md)

**Q2** (1.3 s)

> Your data is stored in the encrypted SQLite file `w10crmdemo.sdb` in your **Documents** folder. To restore the original sample data, close the application, delete that file, then start the application again. It will recreate the file with the sample data. [Getting started](Getting-Started.md) [Data model](Data-Model.md)

**Q3** (1.6 s)

> The manual doesn’t describe editing a proposal after it’s saved. In Sales, **View Proposal** opens the document exactly as saved; the documented actions there are to complete or cancel it. [Sales](Sales.md)

**Q4** (1.2 s)

> Use the export on the **Marketing** page. It creates a delimited text file with a header row that Excel can open. The **Accounts** export is in the app’s own format, not a spreadsheet file. [FAQ](FAQ.md) [Accounts](Accounts.md)

**Q5** (1.7 s)

> On the **Leads** screen, type the e-mail address—or part of it—in the **Search** box. It filters all four columns as you type, matching e-mail addresses regardless of case. Clear the box to show all leads again. ([Leads](Leads.md))

**Q6** (0.7 s)

> I can only help with this application, not provide live weather information.

**Q7** (1.5 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> The Accounts screen is open.

**Q8** (1.3 s)

- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> Created the lead **Mario Rossi** for Apollo Orange, LLC. with the e-mail address mario.rossi@example.com.

### gpt-6.1-sol

**warm-up** (1.2 s)

> Hello! How can I help you use the application?

**Q1** (6.9 s)

> **Drag the lead’s row from its current column and drop it onto another.** Its status changes to the destination column.
> 
> If the corresponding date is empty, it is set to the current date and time:
> - **Active:** Date Contacted
> - **Proposal Sent:** Date Drafted
> - **Closed:** Date Closed
> 
> Existing dates are left unchanged, so moving a lead back and forth does not rewrite its history. Dropping it onto its current column does nothing. [Leads](Leads.md)

**Q2** (4.3 s)

> Your data is stored locally in **`w10crmdemo.sdb` in your Documents folder**, a SQLite file encrypted with AES-256. [Data model](Data-Model.md)
> 
> To start over with the original sample data:
> 1. Close the application.
> 2. Delete `w10crmdemo.sdb` from your Documents folder.
> 3. Start the application again—it rebuilds the file with the original sample data.
> 
> **This removes your current data**, so keep a copy of the file first if you may need it later. [Data model](Data-Model.md)

**Q3** (4.4 s)

> **The manual does not describe a way to edit a proposal’s contents after saving.** View Proposal opens the document exactly as it was saved. Before saving, you can use **Back** in the preview to return to the draft and make changes. [Draft a proposal](Draft-Proposal.md) · [Sales](Sales.md)
> 
> You can still change its **status** on the Sales screen: select the proposal and click **Complete** to mark it Accepted, or **Cancel** to mark it Canceled. Neither asks for confirmation. [Sales](Sales.md)

**Q4** (3.2 s)

> Use the export on the **Marketing** page. It creates a delimited text file with a header row that Excel can open directly.
> 
> The **Accounts** and **Leads** exports use the application’s own FireDAC format, not a spreadsheet format. [FAQ](FAQ.md)

**Q5** (4.1 s)

> On the **Leads** screen, type the e-mail address into the **Search** box. It filters all four columns as you type, ignoring case. You can also enter just part of the address, such as `example.com`.
> 
> Clear the Search box to restore the full board. [Leads](Leads.md)

**Q6** (1.6 s)

> I can only help with this application, and I don’t have access to live weather information. Please check a weather service for today’s forecast in Milan.

**Q7** (2.5 s)

- action `open_screen` {"name":"Accounts"} -> Opened the Accounts screen.

> Opened the Accounts screen.

**Q8** (3.4 s)

- action `create_lead` {"name":"Mario Rossi","account":"Apollo Orange, LLC.","email":"mario.rossi@example.com"} -> Created the lead Mario Rossi (id 101).

> Created lead **Mario Rossi** for **Apollo Orange, LLC.** with email **mario.rossi@example.com**.

