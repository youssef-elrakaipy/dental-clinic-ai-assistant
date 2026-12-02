# AI Appointment Assistant for a Dental Clinic (n8n)

A Telegram chatbot built with **n8n** that answers clinic questions from a knowledge base (RAG), checks real availability, books appointments, and hands difficult conversations to a human. It replies in **Arabic or English** automatically.

## Features

- **RAG knowledge base**: upload `.md` / `.txt` documents; the bot answers prices, services and policies from them
- **Live availability and booking** through the Cal.com API (Cairo timezone, daylight saving safe)
- **Confirmation step**: the bot summarizes the booking and waits for a clear "yes"
- **Human handoff**: staff get a Telegram message and reply directly to the customer
- **Model fallback**: if the primary LLM fails, a second model takes over
- **Error alerts**: failures are sent to staff on Telegram and logged in Supabase
- **Conversation and booking logs** stored in Supabase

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

```text
Customer (Telegram)
        |
        v
 [2 - Chat Agent] --tool--> clinic_documents (Supabase vector store)
        |          --tool--> [4a - Check Availability] --> Cal.com slots
        |          --tool--> [4b - Book Appointment]   --> Cal.com + Supabase + staff alert
        |
        +-- reply "HANDOFF" --> notify staff --> [3 - Human Handoff] --> answer to customer

[1 - Document Ingestion]: form upload -> split -> Gemini embeddings -> Supabase
[5 - Error Alert]: any workflow error -> Telegram + error_logs table
```

## Workflows

| # | File | Purpose |
|---|------|---------|
| 1 | `workflows/1-document-ingestion.json` | Upload form, chunk (500/50), embed with Gemini, store in Supabase. Re-uploading a file replaces its old chunks. |
| 2 | `workflows/2-chat-agent.json` | Telegram trigger, AI agent with memory and tools, handoff routing, conversation logging |
| 3 | `workflows/3-human-handoff.json` | Staff replies to a help request and the answer is forwarded to the customer |
| 4a | `workflows/4a-check-availability.json` | Maps service to Cal.com event type, returns free start times |
| 4b | `workflows/4b-book-appointment.json` | Validates input, normalizes Egyptian phone numbers, creates the booking, saves it, notifies staff |
| 5 | `workflows/5-error-alert.json` | Global error workflow: alert plus log |

The agent's prompt is in [`system-prompt.md`](system-prompt.md).

## Knowledge base

The `knowledge-base/` folder holds the sample documents used for RAG (fictional clinic data):

- `services-and-prices.md`
- `booking-policy.md`

Upload them through the form in workflow 1. Re-uploading a file with the same name replaces its old chunks, so you can update the content safely.

## Tech stack

n8n, Groq (`gpt-oss-120b` primary, Qwen fallback), Google Gemini embeddings, Supabase (pgvector + tables), Cal.com API v2, Telegram Bot API.

## Setup

1. **Supabase**: create a project, enable the `vector` extension, and create:
   - `documents` table and `match_documents` function (use n8n's Supabase vector store setup SQL)
   - `conversations` (`chat_id`, `user_message`, `bot_reply`)
   - `bookings` (`cal_booking_uid`, `chat_id`, `name`, `phone`, `email`, `service`, `start_time`)
   - `error_logs` (`workflow_name`, `node_name`, `error_message`, `execution_id`, `execution_url`)
2. **Cal.com**: create 8 event types with these slugs: `teeth-whitening`, `check-up`, `cleaning`, `filling`, `root-canal`, `tooth-extraction`, `dental-crown`, `braces-consultation`. Set your availability.
3. **Telegram**: create two bots with @BotFather, one for customers and one for staff. Get your staff chat ID from @userinfobot.
4. **n8n credentials**: Supabase, Google Gemini (PaLM), Groq, Telegram (x2), Header Auth for Cal.com (`Authorization: Bearer <key>`).
5. **Import** the workflows in this order: 4a, 4b, 5, 3, 1, 2.
6. **Replace placeholders** in the imported nodes:
   - `YOUR_STAFF_CHAT_ID` with your Telegram chat ID
   - `YOUR_CALCOM_USERNAME` with your Cal.com username
   - `YOUR_SUPABASE_PROJECT` in the Supabase URL (workflow 1)
   - In workflow 2, re-select the sub-workflows for the `check_availability` and `book_appointment` tools
7. In workflow 2 settings, set **Error Workflow** to workflow 5 (do the same for 3, 4a and 4b).
8. Upload the documents from `knowledge-base/` through the form in workflow 1, then activate workflows 1, 2 and 3.

## Notes

- All credentials and personal IDs were removed before publishing. Never commit API keys.
- Built as a portfolio project; the clinic and its data are fictional.
