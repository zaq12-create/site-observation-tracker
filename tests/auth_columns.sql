-- Test use only (never in Supabase): gives the stand-in auth.users the real Supabase columns and adds auth.identities,
-- copied from the Supabase Auth migrations, so employee ID sign-ins are checked against the real table shape.
alter table auth.users add column if not exists instance_id uuid, add column if not exists aud varchar(255), add column if not exists role varchar(255),
  add column if not exists email_confirmed_at timestamptz, add column if not exists confirmation_token varchar(255), add column if not exists recovery_token varchar(255),
  add column if not exists email_change_token_new varchar(255), add column if not exists email_change varchar(255), add column if not exists raw_app_meta_data jsonb,
  add column if not exists created_at timestamptz, add column if not exists phone_change text default '', add column if not exists phone_change_token varchar(255) default '',
  add column if not exists email_change_token_current varchar(255) default '', add column if not exists reauthentication_token varchar(255) default '',
  add column if not exists is_sso_user boolean not null default false, add column if not exists is_anonymous boolean not null default false;
alter table auth.users alter column email type varchar(255), alter column encrypted_password type varchar(255);
create table if not exists auth.identities (provider_id text not null, user_id uuid not null references auth.users(id) on delete cascade, identity_data jsonb not null,
  provider text not null, last_sign_in_at timestamptz, created_at timestamptz, updated_at timestamptz,
  email text generated always as (lower(identity_data ->> 'email')) stored, id uuid default gen_random_uuid() primary key, unique (provider_id, provider));
create unique index if not exists users_email_partial_key on auth.users (email) where is_sso_user = false;
