# AI Support and Booking Assistant for a Dental Clinic

A bilingual (Arabic / English) Telegram assistant built with n8n. It answers customer questions from the clinic's own documents (RAG), books real appointments through Cal.com, hands difficult questions to a human, and alerts the team when something fails.

## Demo video

[![Watch the 2-minute demo](docs/screenshots/01-telegram-booking-conversation.png)](docs/video/demo-video.mp4)

**[▶ Watch the 2-minute demo](docs/video/demo-video.mp4)**

A customer asks questions, books an appointment, and a human takes over a question the bot can't answer. All data is fake.

## The problem

A small clinic answers the same questions all day (prices, hours, policies), and bookings get lost in chat. This system answers instantly, books real appointments without double booking, and passes only the hard cases to staff.

## What it does

- **Answers from documents (RAG):** Gemini embeddings, Supabase pgvector, and a Groq model that answers clinic questions only from the search results.
- **Books appointments:** reads free times and creates bookings through the Cal.com API. Cal.com is the source of truth, so double booking is prevented, and it syncs with Google Calendar, where the staff manage the schedule.
- **Confirmation before booking:** the bot sends a summary (service, date, time, name, phone, email) and books only after a clear "yes".
- **Bilingual:** replies in Arabic or English, matching the customer's latest message.
- **Human handoff:** questions the bot cannot answer go to a staff Telegram bot. The staff reply goes back to the customer.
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
  W2 -->|search| DB[(Supabase pgvector)]
  W2 -->|save chats| CV[(conversations table)]
  W2 -.->|LLM and embeddings| AI[Groq and Gemini]
  W2 -->|free times| W4a[4a Check availability] --> CAL[Cal.com]
  W2 -->|book| W4b[4b Book appointment] --> CAL
  CAL --> GC[Google Calendar]
  W4b --> BK[(bookings table)]
  W4b -->|new booking| S[Staff bot]
  W2 -->|HANDOFF| S
  S -->|staff reply| W3[3 Human handoff] --> C
  W1[1 Document ingestion] --> DB
  ERR[5 Error alert] -.->|any failure| S
  ERR -.-> EL[(error_logs table)]
```

## Workflows

| File                                   | Purpose                                                                                                             |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `workflows/1-document-ingestion.json`  | Upload form for `.md` / `.txt`, split into chunks (500 characters, 50 overlap), embed with Gemini, save to Supabase |
| `workflows/2-chat-agent.json`          | The customer chat agent: Telegram trigger, memory, tools, handoff routing, conversation log                         |
| `workflows/3-human-handoff.json`       | Staff replies to a help request and the answer is forwarded to the customer (staff chat only)                       |
| `workflows/4a-check-availability.json` | Tool: maps the service to a Cal.com event type and returns free start times for a day                               |
| `workflows/4b-book-appointment.json`   | Tool: validates input, creates the booking, saves it, alerts the staff                                              |
| `workflows/5-error-alert.json`         | Global error workflow: Telegram alert plus an `error_logs` record                                                   |

The agent's prompt is in [`system-prompt.md`](system-prompt.md).

## Knowledge base

The `knowledge-base/` folder holds the sample documents used for RAG (fictional clinic data):

- `services-and-prices.md`
- `booking-policy.md`

Only the clinic documents go here. The test file is kept separately in `tests/` so it never ends up in the bot's knowledge.

Upload them through the form in workflow 1. Uploading a file with the same name replaces its old chunks, so you can update content safely.

## Tech stack

n8n (self-hosted), Telegram Bot API (two bots), Supabase (Postgres and pgvector), Google Gemini embeddings, Groq LLMs (`gpt-oss-120b` primary, Qwen fallback), Cal.com API v2, Google Calendar (synced through Cal.com).

## Setup

1. **Supabase:** create a project and run [`sql/setup.sql`](sql/setup.sql) in the SQL Editor. It creates the `documents` table, the `match_documents` function, `conversations`, `bookings`, and `error_logs`, with Row Level Security on. The vector size is 3072 to match `gemini-embedding-001`. If you use another embedding model, change the size in the file.
2. **Cal.com:**
   - Create one event type per service with these slugs: `teeth-whitening`, `check-up`, `cleaning`, `filling`, `root-canal`, `tooth-extraction`, `dental-crown`, `braces-consultation`.
   - Set your availability and time zone, and connect Google Calendar.
   - In each event type's booking form, make the phone number required and the email optional.
   - Create an API key.
3. **Telegram:** create two bots with @BotFather, one for customers and one for staff. Get your staff chat ID from @userinfobot.
4. **n8n credentials:** Supabase, Google Gemini (PaLM), Groq, Telegram (two), and Header Auth for Cal.com (`Authorization: Bearer <key>`).
5. **Import** the workflows in this order: 4a, 4b, 5, 3, 1, 2.
6. **Replace placeholders** in the nodes (search for `YOUR_` in the workflow files to see them all):
   - `YOUR_STAFF_CHAT_ID`: your Telegram chat ID
   - `YOUR_CALCOM_USERNAME`: your Cal.com username
   - `YOUR_SUPABASE_PROJECT`: your Supabase project in the URL (workflow 1)
7. In workflow 2, select the sub-workflows `4a` and `4b` again in the two tool nodes (workflow IDs change when you import).
8. In workflows 1, 2, 3, 4a and 4b, set **Settings, Error Workflow** to `5 - Error Alert`.
9. Upload the files from `knowledge-base/` with workflow 1, then activate workflows 1, 2, 3 and 5.

## Design decisions

- **Tools are the only source of truth.** The prompt forbids stating prices, times or bookings that did not come from a tool. A booking exists only when the tool returns `Booked:`.
- **Cal.com checks conflicts**, so there is no custom booking lock to maintain.
- **Cairo time to UTC in code**, including daylight saving, because the Cal.com API needs UTC.
- **Different `cal-api-version` headers** per endpoint (`2024-09-04` for slots, `2026-02-25` for bookings).
- **Input validation before booking:** service, date, time, name, email, and Egyptian phone numbers are normalized to international format (`01xxxxxxxxx` becomes `+201xxxxxxxxx`).
- **Date context in the prompt:** each run receives today's date and a 14-day calendar, so "tomorrow" or "Saturday" turns into the correct date.
- **Human handoff is a last resort.** Unclear messages get one clarifying question, not a handoff.
- **Staff replies are accepted only from the staff chat** and only when they use Reply on a help request.
- **Separate embedding and chat models**, so one can be changed without rebuilding the database.

## Testing

[`tests/test-questions.md`](tests/test-questions.md) is the test plan, with the expected answer for each case: information questions, Arabic and spelling mistakes, human handoff, safety (prompt injection, discounts), full booking flows and edge cases, staff replies, and failure handling.

## Known limitations

- Free-tier model limits (tokens per minute) can slow replies.
- LLM answers can vary between runs, and the handoff uses a special word in the reply.
- No cancel or reschedule. These requests go to the staff.
- Simple Memory (last 6 messages) lives in n8n RAM and resets when n8n restarts.
- Text messages only. The bot runs only while n8n is running and reachable.

## What I would improve

- A `request_human_help` tool instead of the HANDOFF word.
- Postgres chat memory and an always-on deployment (Docker on a VPS).
- A `services` table, so services and durations live in one place.
- Cancel and reschedule through the Cal.com API.
- WhatsApp support and a staff dashboard.

## Privacy

All demo data is fake. A real deployment needs a privacy policy and customer consent for names and phone numbers. API keys are stored only in n8n credentials and are never committed.
