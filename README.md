# AI Support and Booking Assistant for a Dental Clinic

A bilingual (Arabic / English) Telegram assistant built with n8n. It answers customer questions from the clinic's own documents (RAG), understands voice notes, books, cancels and reschedules real appointments through Cal.com, sends appointment reminders, hands difficult questions to a human, and alerts the team when something fails.

## Demo video

**[▶ Watch the 2-minute demo](https://drive.google.com/file/d/12iYj00QGuQGnt6lRP9gcTFhq5wwtNled/view?usp=sharing)**

A customer asks questions, books an appointment, and a human takes over a question the bot can't answer. All data is fake.

> The demo shows the first version (questions, booking, handoff). Voice notes, cancel and reschedule, and reminders are newer and are not in the video yet.

## The problem

A small clinic answers the same questions all day (prices, hours, policies), and bookings get lost in chat. This system answers instantly, books real appointments without double booking, reminds customers so fewer people miss their visit, and passes only the hard cases to staff.

## What it does

- **Answers from documents (RAG):** Gemini embeddings, Supabase pgvector, and a Groq model that answers clinic questions only from the search results.
- **Books appointments:** reads free times and creates bookings through the Cal.com API. Cal.com is the source of truth, so double booking is prevented, and it syncs with Google Calendar, where the staff manage the schedule.
- **Confirmation before booking:** the bot sends a summary (service, date, time, name, phone, email) and books only after a clear "yes".
- **Manage your own booking:** a customer can ask for their bookings, cancel one, or move it to another day and time. Changes happen in Cal.com (and Google Calendar), the booking row is updated, and the staff are alerted.
- **Appointment reminders:** a scheduled workflow sends a reminder the evening before and 2 hours before the visit, in Arabic and English, and never sends the same reminder twice.
- **Voice notes:** voice messages are transcribed with Groq Whisper and handled like text. Very long voice notes are declined politely.
- **Bilingual:** replies in Arabic or English, matching the customer's latest message. Fixed messages (busy, please wait, voice failed) follow the same rule.
- **Human handoff:** questions the bot cannot answer go to a staff Telegram bot with the customer's last messages. The bot keeps chatting meanwhile. The staff reply goes back to the customer as a quote of the original message and is saved into the bot's memory.
- **Correct weekdays:** the availability tool returns the weekday itself, so the model never has to calculate it. Friday is the only closed day.
- **Model fallback:** if the primary LLM fails, a second model takes over.
- **Error monitoring:** failures alert the staff and are saved in Supabase. The customer gets a polite message instead of silence.
- **Logging:** every conversation turn and every booking is saved in Supabase.
- **Safe re-runs:** document ingestion deletes the old chunks of a file before inserting new ones.

## Demo

A full booking, from the customer's first message to the clinic calendar.

### 1. Customer books through Telegram

The bot checks live availability, offers start times, and collects the customer's details.

![Booking conversation](docs/screenshots/01-telegram-booking-conversation.png)

### 2. Confirmation before booking

The bot summarizes the booking and waits for a clear "yes". Nothing is booked before that.

![Booking confirmation](docs/screenshots/02-telegram-booking-confirmation.png)

### 3. Staff are notified instantly

After a successful booking, the clinic team gets a Telegram message with all the details.

![Staff notification](docs/screenshots/03-staff-booking-notification.png)

### 4. Booking created in Cal.com

The appointment is created through the Cal.com API and appears in the booking list.

![Cal.com booking](docs/screenshots/04-calcom-booking.png)

### 5. Clinic calendar

The booked slot is blocked on the calendar, so nobody else can take it.

![Calendar view](docs/screenshots/05-calendar.png)

## Architecture

```mermaid
flowchart LR
  C[Customer on Telegram] <-->|messages and replies| W2[2 Chat agent]
  C -->|voice note| W2
  W2 -->|transcribe| WH[Groq Whisper]
  W2 -->|search| DB[(Supabase pgvector)]
  W2 -->|save chats| CV[(conversations table)]
  W2 -.->|LLM and embeddings| AI[Groq and Gemini]
  W2 -.->|chat memory| PG[(Postgres memory)]
  W2 -->|free times| W4a[4a Check availability] --> CAL[Cal.com]
  W2 -->|book| W4b[4b Book appointment] --> CAL
  W2 -->|my booking, cancel, reschedule| W4c[4c Manage booking] --> CAL
  CAL --> GC[Google Calendar]
  W4b --> BK[(bookings table)]
  W4c --> BK
  W4b -->|new booking| S[Staff bot]
  W4c -->|cancelled or rescheduled| S
  W2 -->|HANDOFF| S
  S -->|staff reply| W3[3 Human handoff] --> C
  W3 -.->|saved to memory| PG
  W6[6 Appointment reminders] -->|every 30 min| BK
  W6 -->|reminder| C
  W1[1 Document ingestion] --> DB
  ERR[5 Error alert] -.->|any failure| S
  ERR -.-> EL[(error_logs table)]
```

## Workflows

| File                                       | Purpose                                                                                                                  |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------ |
| `workflows/1 - Document Ingestion.json`    | Upload form for documents, split into chunks, embed with Gemini, save to Supabase                                         |
| `workflows/2 - Chat Agent.json`            | The customer chat agent: Telegram trigger, voice notes, memory, tools, handoff routing, conversation log                  |
| `workflows/3 - Human Handoff.json`         | Staff replies to a help request. The answer is sent to the customer as a quote and saved to the bot's memory              |
| `workflows/4a - Check Availability.json`   | Tool: maps the service to a Cal.com event type and returns free start times for a day, with the weekday                   |
| `workflows/4b - Book Appointment.json`     | Tool: validates input, creates the booking, saves it, alerts the staff                                                    |
| `workflows/4c - Manage Booking.json`       | Tool: lists, cancels or reschedules the customer's own booking in Cal.com, updates the row, alerts the staff              |
| `workflows/5 - Error Alert.json`           | Global error workflow: Telegram alert plus an `error_logs` record                                                         |
| `workflows/6 - Appointment Reminders.json` | Runs every 30 minutes: sends the day-before and 2-hour reminders and marks them as sent                                   |

The agent's prompt is in [`system-prompt.md`](system-prompt.md). Each workflow has sticky notes that explain its sections.

## Knowledge base

The `knowledge-base/` folder holds the sample documents used for RAG (fictional clinic data):

- `services-and-prices.md`
- `booking-policy.md`

Only the clinic documents go here. The test file is kept separately in `tests/` so it never ends up in the bot's knowledge.

Upload them through workflow 1. Uploading a file with the same name replaces its old chunks, so you can update content safely.

## Tech stack

n8n (self-hosted), Telegram Bot API (two bots), Supabase (Postgres and pgvector), Postgres chat memory, Google Gemini embeddings, Groq LLMs (`gpt-oss-120b` primary, `gpt-oss-20b` fallback) and Groq Whisper for voice notes, Cal.com API v2, Google Calendar (synced through Cal.com).

## Setup

1. **Supabase:** create a project and run [`sql/setup.sql`](sql/setup.sql) in the SQL Editor. It creates the `documents` table, the `match_documents` function, `conversations`, `bookings` (with the reminder columns), and `error_logs`, with Row Level Security on. The vector size is 3072 to match `gemini-embedding-001`. If you use another embedding model, change the size in the file. The chat memory table `n8n_chat_histories` is created by n8n on first use.
2. **Cal.com:**
   - Create one event type per service with these slugs: `teeth-whitening`, `check-up`, `cleaning`, `filling`, `root-canal`, `tooth-extraction`, `dental-crown`, `braces-consultation`.
   - Set your availability and time zone, and connect Google Calendar.
   - In each event type's booking form, make the phone number required and the email optional.
   - Create an API key.
3. **Telegram:** create two bots with @BotFather, one for customers and one for staff. Get your staff chat ID from @userinfobot.
4. **n8n credentials:** Supabase, Postgres (for chat memory), Google Gemini (PaLM), Groq (chat and Whisper), Telegram (two), and Header Auth for Cal.com (`Authorization: Bearer <key>`).
5. **Import** the workflows in this order: 4a, 4b, 4c, 5, 3, 1, 2, 6.
6. **Replace placeholders** in the nodes (search for `YOUR_` in the workflow files to see them all):
   - `YOUR_STAFF_CHAT_ID`: your Telegram chat ID
   - `YOUR_CALCOM_USERNAME`: your Cal.com username
   - `YOUR_SUPABASE_PROJECT`: your Supabase project in the URL (workflows 1, 2, 3, 4c and 6)
7. In workflow 2, select the sub-workflows `4a`, `4b` and `4c` again in the three tool nodes (workflow IDs change when you import).
8. In workflows 1, 2, 3, 4a, 4b, 4c and 6, set **Settings, Error Workflow** to `5 - Error Alert`.
9. Upload the files from `knowledge-base/` with workflow 1, then activate workflows 1, 2, 3, 5 and 6. The tool workflows (4a, 4b, 4c) must also be active.

## Design decisions

- **Tools are the only source of truth.** The prompt forbids stating prices, times or bookings that did not come from a tool. A booking exists only when the tool returns `Booked:`, and a change only when it returns `Cancelled:` or `Rescheduled:`.
- **Cal.com checks conflicts**, so there is no custom booking lock to maintain.
- **The workflow returns the weekday**, because models make mistakes calculating it.
- **Cairo time to UTC in code**, including daylight saving, because the Cal.com API needs UTC.
- **Different `cal-api-version` headers** per endpoint (`2024-09-04` for slots, `2026-02-25` for bookings, cancel and reschedule).
- **Input validation before booking:** service, date, time, name, email, and Egyptian phone numbers are normalized to international format (`01xxxxxxxxx` becomes `+201xxxxxxxxx`).
- **Customers only see their own bookings:** 4c always filters by the customer's Telegram chat ID, which comes from the workflow and not from the model.
- **Cal.com first, database second:** a cancel or reschedule changes the booking row only after Cal.com confirms it.
- **Date context in the prompt:** each run receives today's date and a 14-day calendar, so "tomorrow" or "Saturday" turns into the correct date.
- **A short prompt and a small memory window** (last 10 messages) keep the token use low and avoid rate limits.
- **Human handoff is a last resort.** Unclear messages get one clarifying question, not a handoff. After a handoff the bot keeps chatting, and the staff reply is saved in its memory so it knows what was said.
- **Staff replies are accepted only from the staff chat** and only when they use Reply on a help request.
- **Reminders are marked as sent** on the booking row, so a late or repeated run never sends one twice.
- **Separate embedding and chat models**, so one can be changed without rebuilding the database.

## Testing

[`tests/test-questions.md`](tests/test-questions.md) is the test plan, with the expected answer for each case: information questions, Arabic and spelling mistakes, human handoff, safety (prompt injection, discounts), full booking flows and edge cases, managing bookings, voice notes, reminders, staff replies, and failure handling.

## Known limitations

- Free-tier model limits (tokens per minute) can slow replies.
- LLM answers can vary between runs, and the handoff uses a special word in the reply.
- Text and voice only. Photos and stickers are not handled yet. Staff replies must be text.
- Reminders show Arabic and English together, because the customer's language is not stored.
- The bot and the reminders run only while n8n is running and has internet. If n8n is offline, customers get no reply and reminders are late.
- The staff chat ID is repeated in several nodes, because n8n Variables are not available in the Community edition.

## What I would improve

- A `request_human_help` tool instead of the HANDOFF word.
- An always-on deployment (Docker on a VPS).
- Reminders in the customer's own language.
- A daily summary for the staff, and a review request after the visit.
- A `services` table, so services and durations live in one place.
- One central config for the staff chat ID.
- WhatsApp support and a staff dashboard.

## Privacy

All demo data is fake. A real deployment needs a privacy policy and customer consent for names and phone numbers. API keys are stored only in n8n credentials and are never committed.
