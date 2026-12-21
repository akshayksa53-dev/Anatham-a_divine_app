-- ============================================================================
-- ANANTHAM - SMART DIGITAL ASSISTANT FOR POOJA SERVICES
-- Complete Supabase PostgreSQL Schema, RLS Policies, Triggers & Conflict RPC
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. USERS (Devotees, Pandits, Admins)
CREATE TABLE IF NOT EXISTS public.users (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  email TEXT UNIQUE,
  mobile TEXT,
  dob TEXT NOT NULL DEFAULT '1995-01-01',
  address TEXT,
  saved_addresses JSONB NOT NULL DEFAULT '[]'::jsonb,
  favorite_pandits UUID[] NOT NULL DEFAULT '{}'::uuid[],
  role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'pandit', 'admin')),
  fcm_token TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. PANDITS
CREATE TABLE IF NOT EXISTS public.pandits (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  experience INT NOT NULL DEFAULT 1,
  specialization TEXT[] NOT NULL DEFAULT '{}'::text[],
  profile_image TEXT,
  description TEXT,
  hourly_charge NUMERIC(10, 2) NOT NULL DEFAULT 1500.00,
  ratings NUMERIC(3, 2) NOT NULL DEFAULT 5.00,
  review_count INT NOT NULL DEFAULT 0,
  verified_status TEXT NOT NULL DEFAULT 'pending' CHECK (verified_status IN ('pending', 'verified', 'suspended')),
  locality TEXT,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. POOJAS
CREATE TABLE IF NOT EXISTS public.poojas (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  pooja_name TEXT NOT NULL,
  pooja_name_kn TEXT,
  description TEXT NOT NULL,
  duration TEXT NOT NULL,
  image TEXT,
  category TEXT NOT NULL,
  benefits TEXT[] NOT NULL DEFAULT '{}'::text[],
  auspicious_dates DATE[] NOT NULL DEFAULT '{}'::date[],
  samagri_items JSONB NOT NULL DEFAULT '[]'::jsonb,
  base_dakshina NUMERIC(10, 2) NOT NULL DEFAULT 1500.00,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. PANDIT AVAILABILITY SLOTS
CREATE TABLE IF NOT EXISTS public.availability (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  pandit_id UUID NOT NULL REFERENCES public.pandits(id) ON DELETE CASCADE,
  date DATE NOT NULL,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  status TEXT NOT NULL DEFAULT 'available' CHECK (status IN ('available', 'booked', 'blocked')),
  UNIQUE (pandit_id, date, start_time)
);

-- 5. BOOKINGS
CREATE TABLE IF NOT EXISTS public.bookings (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  pandit_id UUID NOT NULL REFERENCES public.pandits(id) ON DELETE CASCADE,
  pooja_id UUID NOT NULL REFERENCES public.poojas(id) ON DELETE RESTRICT,
  booking_date DATE NOT NULL,
  booking_time TEXT NOT NULL,
  venue_address TEXT NOT NULL,
  booking_status TEXT NOT NULL DEFAULT 'pending'
    CHECK (booking_status IN ('pending', 'confirmed', 'rescheduled', 'completed', 'cancelled', 'declined')),
  total_amount NUMERIC(10, 2) NOT NULL,
  sub_purohits INT NOT NULL DEFAULT 0,
  samagri_notes TEXT,
  samagri_arrangement TEXT NOT NULL DEFAULT 'self',
  devotee_name TEXT NOT NULL DEFAULT 'Devotee',
  place TEXT NOT NULL DEFAULT 'Dakshina Kannada',
  place_latitude DOUBLE PRECISION,
  place_longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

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

-- 6. REVIEWS & RATINGS
CREATE TABLE IF NOT EXISTS public.reviews (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id UUID NOT NULL UNIQUE REFERENCES public.bookings(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  pandit_id UUID NOT NULL REFERENCES public.pandits(id) ON DELETE CASCADE,
  rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  review TEXT,
  moderation_status TEXT NOT NULL DEFAULT 'approved' CHECK (moderation_status IN ('approved', 'flagged', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. NOTIFICATIONS
CREATE TABLE IF NOT EXISTS public.notifications (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  notification_type TEXT NOT NULL CHECK (notification_type IN ('confirmation', 'reminder', 'reschedule', 'cancellation', 'system')),
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================================
-- TRIGGER: RECALCULATE PANDIT AVERAGE RATING ON REVIEW CHANGE
-- ============================================================================
CREATE OR REPLACE FUNCTION public.recalculate_pandit_rating()
RETURNS TRIGGER AS $$
BEGIN
  UPDATE public.pandits
  SET
    ratings = COALESCE((
      SELECT ROUND(AVG(rating)::numeric, 2)
      FROM public.reviews
      WHERE pandit_id = COALESCE(NEW.pandit_id, OLD.pandit_id)
        AND moderation_status = 'approved'
    ), 5.00),
    review_count = (
      SELECT COUNT(*)
      FROM public.reviews
      WHERE pandit_id = COALESCE(NEW.pandit_id, OLD.pandit_id)
        AND moderation_status = 'approved'
    )
  WHERE id = COALESCE(NEW.pandit_id, OLD.pandit_id);
  RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_recalculate_pandit_rating ON public.reviews;
CREATE TRIGGER trg_recalculate_pandit_rating
AFTER INSERT OR UPDATE OR DELETE ON public.reviews
FOR EACH ROW EXECUTE FUNCTION public.recalculate_pandit_rating();

-- ============================================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================================
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pandits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.poojas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.availability ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_blocked_dates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_chat_messages ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Poojas readable by all" ON public.poojas FOR SELECT USING (true);
CREATE POLICY "Pandits readable by all" ON public.pandits FOR SELECT USING (true);
CREATE POLICY "Availability readable by all" ON public.availability FOR SELECT USING (true);
CREATE POLICY "Approved reviews readable by all" ON public.reviews FOR SELECT USING (moderation_status = 'approved');

CREATE POLICY "Users view own profile" ON public.users FOR SELECT USING (auth.uid() = id);
CREATE POLICY "Users update own profile" ON public.users FOR UPDATE USING (auth.uid() = id);
CREATE POLICY "Users insert own profile" ON public.users FOR INSERT WITH CHECK (auth.uid() = id);

CREATE POLICY "Users view own bookings" ON public.bookings
  FOR SELECT USING (
    auth.uid() = user_id OR
    EXISTS (SELECT 1 FROM public.pandits p WHERE p.id = pandit_id AND p.user_id = auth.uid()) OR
    EXISTS (SELECT 1 FROM public.users u WHERE u.id = auth.uid() AND u.role = 'admin')
  );

CREATE POLICY "Users insert own bookings" ON public.bookings
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Participants update booking status" ON public.bookings
  FOR UPDATE USING (
    auth.uid() = user_id OR
    EXISTS (SELECT 1 FROM public.pandits p WHERE p.id = pandit_id AND p.user_id = auth.uid()) OR
    EXISTS (SELECT 1 FROM public.users u WHERE u.id = auth.uid() AND u.role = 'admin')
  );

CREATE POLICY "Users view own notifications" ON public.notifications FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Users mark own notifications read" ON public.notifications FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Participants view booking chat" ON public.booking_chat_messages
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE b.id = booking_id AND (
        b.user_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.pandits p WHERE p.id = b.pandit_id AND p.user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.users u WHERE u.id = auth.uid() AND u.role = 'admin')
      )
    )
  );

CREATE POLICY "Participants insert booking chat" ON public.booking_chat_messages
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE b.id = booking_id AND (
        b.user_id = auth.uid() OR
        EXISTS (SELECT 1 FROM public.pandits p WHERE p.id = b.pandit_id AND p.user_id = auth.uid()) OR
        EXISTS (SELECT 1 FROM public.users u WHERE u.id = auth.uid() AND u.role = 'admin')
      )
    )
  );
