CREATE TABLE IF NOT EXISTS public.pandit_login_codes (
  pandit_id UUID PRIMARY KEY REFERENCES public.pandits(id) ON DELETE CASCADE,
  code_digest TEXT NOT NULL UNIQUE
    CHECK (code_digest ~ '^[0-9a-f]{64}$'),
  enabled BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.pandit_login_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.pandit_login_codes FROM anon, authenticated;
