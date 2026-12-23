-- Smile Dental Clinic assistant: database setup for Supabase.
-- Run this once in the Supabase SQL Editor.

create extension if not exists vector;

-- Vector size 3072 matches the Gemini embedding model used in this project.
-- If you use another embedding model, change the size in the table and the function.
create table if not exists documents (
  id bigserial primary key,
  content text,
  metadata jsonb,
  embedding vector(3072)
);

create or replace function match_documents (
  query_embedding vector(3072),
  match_count int default null,
  filter jsonb default '{}'
) returns table (id bigint, content text, metadata jsonb, similarity float)
language plpgsql
as $$
#variable_conflict use_column
begin
  return query
  select id, content, metadata,
    1 - (documents.embedding <=> query_embedding) as similarity
  from documents
  where metadata @> filter
  order by documents.embedding <=> query_embedding
  limit match_count;
end;
$$;

create table if not exists conversations (
  id bigserial primary key,
  chat_id text,
  user_message text,
  bot_reply text,
  created_at timestamptz default now()
);

create table if not exists error_logs (
  id bigserial primary key,
  workflow_name text,
  node_name text,
  error_message text,
  execution_id text,
  execution_url text,
  created_at timestamptz default now()
);

create table if not exists bookings (
  id bigserial primary key,
  cal_booking_uid text unique,
  chat_id text,
  name text,
  phone text,
  email text,
  service text,
  start_time timestamptz,
  status text default 'booked',
  reminder_day_sent_at timestamptz,
  reminder_2h_sent_at timestamptz,
  created_at timestamptz default now()
);

-- Already have a bookings table from an earlier version? Run these two lines once:
alter table bookings add column if not exists reminder_day_sent_at timestamptz;
alter table bookings add column if not exists reminder_2h_sent_at timestamptz;

-- The chat memory table (n8n_chat_histories) is created automatically by the
-- n8n Postgres Chat Memory node the first time it runs. Nothing to do here.

-- Row Level Security on. Only the service role key used by n8n can access the data.
alter table documents enable row level security;
alter table conversations enable row level security;
alter table error_logs enable row level security;
alter table bookings enable row level security;

grant all on table documents, conversations, error_logs, bookings to service_role;
grant usage, select on all sequences in schema public to service_role;
grant execute on function match_documents to service_role;
