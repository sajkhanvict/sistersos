-- SisterSOS live schema for Neon Postgres.
-- Safe to run more than once. Run with: npm run migrate

CREATE TABLE IF NOT EXISTS users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text NOT NULL,
  password_hash text NOT NULL,
  name text NOT NULL,
  phone text NOT NULL DEFAULT '',
  phone_key text,
  role text NOT NULL DEFAULT 'both',
  mode text NOT NULL DEFAULT 'protect',
  plan text NOT NULL DEFAULT 'free',
  on_watch boolean NOT NULL DEFAULT true,
  color_value bigint NOT NULL DEFAULT 4294925181,
  lat double precision NOT NULL DEFAULT 51.5136,
  lng double precision NOT NULL DEFAULT -0.1365,
  location_label text NOT NULL DEFAULT 'Soho, London',
  accuracy_m double precision NOT NULL DEFAULT 18,
  location_updated_at timestamptz NOT NULL DEFAULT now(),
  settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  joined_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS users_email_unique ON users (lower(email));
CREATE INDEX IF NOT EXISTS users_phone_key_idx ON users (phone_key) WHERE phone_key IS NOT NULL;

CREATE TABLE IF NOT EXISTS sessions (
  token_hash text PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS sessions_user_idx ON sessions (user_id);

CREATE TABLE IF NOT EXISTS circles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  icon_key text NOT NULL DEFAULT 'shield',
  color_value bigint NOT NULL DEFAULT 4294925181,
  invite_code text NOT NULL,
  routing text NOT NULL DEFAULT 'allGuardians',
  created_by uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS circles_invite_code_unique ON circles (upper(invite_code));

CREATE TABLE IF NOT EXISTS circle_members (
  circle_id uuid NOT NULL REFERENCES circles (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  role text NOT NULL DEFAULT 'both',
  is_admin boolean NOT NULL DEFAULT false,
  relationship text NOT NULL DEFAULT '',
  joined_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (circle_id, user_id)
);

CREATE INDEX IF NOT EXISTS circle_members_user_idx ON circle_members (user_id);

-- Circle invitations: sent from a member to a matched contact. The recipient
-- must accept before they join the Circle.
CREATE TABLE IF NOT EXISTS circle_invites (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES circles (id) ON DELETE CASCADE,
  from_user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  to_user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now(),
  responded_at timestamptz
);

CREATE UNIQUE INDEX IF NOT EXISTS circle_invites_pending_unique
  ON circle_invites (circle_id, from_user_id, to_user_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS circle_invites_to_idx ON circle_invites (to_user_id, status);
CREATE INDEX IF NOT EXISTS circle_invites_from_idx ON circle_invites (from_user_id, status);

CREATE TABLE IF NOT EXISTS alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES circles (id) ON DELETE CASCADE,
  triggered_by uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  triggered_by_name text NOT NULL,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz,
  status text NOT NULL DEFAULT 'active',
  silent boolean NOT NULL DEFAULT false,
  kind text NOT NULL DEFAULT 'manual',
  message text NOT NULL DEFAULT '',
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  label text NOT NULL DEFAULT '',
  accuracy_m double precision NOT NULL DEFAULT 20,
  responders jsonb NOT NULL DEFAULT '[]'::jsonb,
  messages jsonb NOT NULL DEFAULT '[]'::jsonb,
  journey_id uuid
);

CREATE INDEX IF NOT EXISTS alerts_circle_idx ON alerts (circle_id, started_at DESC);
CREATE INDEX IF NOT EXISTS alerts_active_idx ON alerts (status) WHERE status = 'active';

CREATE TABLE IF NOT EXISTS journeys (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  traveler_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  traveler_name text NOT NULL,
  title text NOT NULL,
  destination_name text NOT NULL,
  destination_preset_id text NOT NULL DEFAULT '',
  dest_lat double precision NOT NULL,
  dest_lng double precision NOT NULL,
  circle_id uuid NOT NULL REFERENCES circles (id) ON DELETE CASCADE,
  started_at timestamptz NOT NULL DEFAULT now(),
  expected_arrival_at timestamptz NOT NULL,
  check_in_interval_minutes integer NOT NULL DEFAULT 10,
  next_check_in_at timestamptz NOT NULL,
  last_check_in_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'active',
  auto_sos_on_miss boolean NOT NULL DEFAULT false,
  share_route boolean NOT NULL DEFAULT true,
  route jsonb NOT NULL DEFAULT '[]'::jsonb,
  events jsonb NOT NULL DEFAULT '[]'::jsonb,
  missed_count integer NOT NULL DEFAULT 0,
  sos_alert_id uuid,
  ended_at timestamptz
);

CREATE INDEX IF NOT EXISTS journeys_circle_idx ON journeys (circle_id, started_at DESC);
CREATE INDEX IF NOT EXISTS journeys_due_idx ON journeys (next_check_in_at) WHERE status = 'active';

CREATE TABLE IF NOT EXISTS notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  type text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  at timestamptz NOT NULL DEFAULT now(),
  read boolean NOT NULL DEFAULT false,
  severity text NOT NULL DEFAULT 'info',
  alert_id uuid,
  journey_id uuid,
  circle_id uuid
);

CREATE INDEX IF NOT EXISTS notifications_user_idx ON notifications (user_id, at DESC);

-- Saved places for the journey planner (one row per favourite address).
CREATE TABLE IF NOT EXISTS favourite_places (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  name text NOT NULL,
  address text NOT NULL DEFAULT '',
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS favourite_places_user_idx ON favourite_places (user_id, created_at);
