CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS dob TEXT NOT NULL DEFAULT '1995-01-01';

ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS place TEXT NOT NULL DEFAULT 'Dakshina Kannada',
  ADD COLUMN IF NOT EXISTS place_latitude DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS place_longitude DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS samagri_arrangement TEXT NOT NULL DEFAULT 'self',
  ADD COLUMN IF NOT EXISTS devotee_name TEXT NOT NULL DEFAULT 'Devotee';

ALTER TABLE public.bookings
  DROP CONSTRAINT IF EXISTS bookings_booking_status_check;
ALTER TABLE public.bookings
  ADD CONSTRAINT bookings_booking_status_check
  CHECK (booking_status IN ('pending', 'confirmed', 'rescheduled', 'completed', 'cancelled', 'declined'));

CREATE INDEX IF NOT EXISTS bookings_user_date_idx
  ON public.bookings (user_id, booking_date DESC);
CREATE INDEX IF NOT EXISTS bookings_pandit_date_idx
  ON public.bookings (pandit_id, booking_date DESC);

CREATE TABLE IF NOT EXISTS public.booking_blocked_dates (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  pandit_id UUID NOT NULL REFERENCES public.pandits(id) ON DELETE CASCADE,
  date DATE NOT NULL,
  reason TEXT NOT NULL DEFAULT 'Busy / Unavailable',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (pandit_id, date)
);

CREATE TABLE IF NOT EXISTS public.booking_chat_messages (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
  sender_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  sender_role TEXT NOT NULL CHECK (sender_role IN ('client', 'pandith')),
  sender_name TEXT NOT NULL,
  message TEXT NOT NULL CHECK (length(message) BETWEEN 1 AND 2000),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS booking_chat_messages_booking_idx
  ON public.booking_chat_messages (booking_id, created_at);

ALTER TABLE public.booking_blocked_dates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_chat_messages ENABLE ROW LEVEL SECURITY;
