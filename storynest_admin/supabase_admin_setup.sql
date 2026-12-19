-- StoryNest Admin & Shared Moderation Schema Migration
-- Run once in Supabase Dashboard -> SQL Editor (Project: voxngdnfdoiixwskuvye)

-- 1. Parent account suspension & graduated bad-prompt flag controls
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS is_suspended boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS suspended_reason text,
  ADD COLUMN IF NOT EXISTS suspended_at timestamptz,
  ADD COLUMN IF NOT EXISTS is_flagged boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS bad_prompt_count integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS flag_level text NOT NULL DEFAULT 'none',
  ADD COLUMN IF NOT EXISTS last_flagged_at timestamptz,
  ADD COLUMN IF NOT EXISTS last_flag_reason text,
  ADD COLUMN IF NOT EXISTS is_deactivated boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS deactivated_at timestamptz;

CREATE INDEX IF NOT EXISTS idx_profiles_flagged_true
  ON public.profiles (bad_prompt_count DESC)
  WHERE is_flagged = true;

CREATE INDEX IF NOT EXISTS idx_profiles_suspended_true
  ON public.profiles (id)
  WHERE is_suspended = true;

-- 2. Persistent story moderation status & pipeline source telemetry
ALTER TABLE public.stories
  ADD COLUMN IF NOT EXISTS moderation_status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS moderated_at timestamptz,
  ADD COLUMN IF NOT EXISTS moderated_by text,
  ADD COLUMN IF NOT EXISTS generation_source text;

CREATE INDEX IF NOT EXISTS idx_stories_created_at_desc
  ON public.stories (created_at DESC);

-- 3. Dynamic blocked keywords (managed in Admin, enforced live in StoryNest app)
CREATE TABLE IF NOT EXISTS public.blocked_keywords (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  word text NOT NULL,
  category text NOT NULL DEFAULT 'Custom Blocked Keyword',
  severity text NOT NULL DEFAULT 'HIGH' CHECK (severity IN ('HIGH', 'MEDIUM')),
  is_active boolean NOT NULL DEFAULT true,
  created_by text,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_blocked_keywords_word_lower
  ON public.blocked_keywords (lower(btrim(word)));

ALTER TABLE public.blocked_keywords ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.blocked_keywords TO authenticated;

-- 4. Persistent Admin incident & health alert inbox
CREATE TABLE IF NOT EXISTS public.admin_incidents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  stage text NOT NULL,
  severity text NOT NULL CHECK (severity IN ('critical', 'warning', 'info')),
  title text NOT NULL,
  message text NOT NULL,
  suggestion text NOT NULL DEFAULT '',
  acknowledged boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_admin_incidents_created_at_desc
  ON public.admin_incidents (created_at DESC);

ALTER TABLE public.admin_incidents ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.admin_incidents TO authenticated;

-- 5. Real-time bad-prompt safety flags submitted from StoryNest app (per user)
CREATE TABLE IF NOT EXISTS public.prompt_flags (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  parent_id uuid NOT NULL,
  child_id text,
  user_email text,
  prompt_excerpt text NOT NULL,
  reason text NOT NULL,
  categories jsonb NOT NULL DEFAULT '[]'::jsonb,
  detector text NOT NULL DEFAULT 'OpenAI Moderation API',
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'reviewed', 'dismissed')),
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_prompt_flags_parent_created
  ON public.prompt_flags (parent_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_prompt_flags_created_at_desc
  ON public.prompt_flags (created_at DESC);

ALTER TABLE public.prompt_flags ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.prompt_flags TO authenticated;

-- 6. Admin & shared authenticated RLS policies (Admin restricted to umerjadoon7007@gmail.com)
DROP POLICY IF EXISTS "Admin can view all profiles" ON public.profiles;
CREATE POLICY "Admin can view all profiles"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can update all profiles" ON public.profiles;
CREATE POLICY "Admin can update all profiles"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com')
  WITH CHECK (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all children" ON public.children;
CREATE POLICY "Admin can view all children"
  ON public.children FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all preferences" ON public.preferences;
CREATE POLICY "Admin can view all preferences"
  ON public.preferences FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all stories" ON public.stories;
CREATE POLICY "Admin can view all stories"
  ON public.stories FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can update all stories" ON public.stories;
CREATE POLICY "Admin can update all stories"
  ON public.stories FOR UPDATE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com')
  WITH CHECK (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can delete all stories" ON public.stories;
DROP POLICY IF EXISTS "Admin can delete stories" ON public.stories;
CREATE POLICY "Admin can delete stories"
  ON public.stories FOR DELETE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all story character voices" ON public.story_character_voices;
CREATE POLICY "Admin can view all story character voices"
  ON public.story_character_voices FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Authenticated can view blocked keywords" ON public.blocked_keywords;
CREATE POLICY "Authenticated can view blocked keywords"
  ON public.blocked_keywords FOR SELECT
  TO authenticated
  USING (
    is_active = true
    OR lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com'
  );

DROP POLICY IF EXISTS "Admin can insert blocked keywords" ON public.blocked_keywords;
CREATE POLICY "Admin can insert blocked keywords"
  ON public.blocked_keywords FOR INSERT
  TO authenticated
  WITH CHECK (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can update blocked keywords" ON public.blocked_keywords;
CREATE POLICY "Admin can update blocked keywords"
  ON public.blocked_keywords FOR UPDATE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com')
  WITH CHECK (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can delete blocked keywords" ON public.blocked_keywords;
CREATE POLICY "Admin can delete blocked keywords"
  ON public.blocked_keywords FOR DELETE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can manage all incidents" ON public.admin_incidents;
DROP POLICY IF EXISTS "Users can report prompt safety flags" ON public.admin_incidents;
DROP POLICY IF EXISTS "Admin can view all incidents" ON public.admin_incidents;
DROP POLICY IF EXISTS "Admin can update all incidents" ON public.admin_incidents;
DROP POLICY IF EXISTS "Admin can delete all incidents" ON public.admin_incidents;
DROP POLICY IF EXISTS "Authenticated can insert incidents" ON public.admin_incidents;

CREATE POLICY "Admin can view all incidents"
  ON public.admin_incidents FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

CREATE POLICY "Authenticated can insert incidents"
  ON public.admin_incidents FOR INSERT
  TO authenticated
  WITH CHECK (
    stage = 'Prompt Safety Flag'
    OR lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com'
  );

CREATE POLICY "Admin can update all incidents"
  ON public.admin_incidents FOR UPDATE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com')
  WITH CHECK (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

CREATE POLICY "Admin can delete all incidents"
  ON public.admin_incidents FOR DELETE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Users can insert own prompt flags" ON public.prompt_flags;
DROP POLICY IF EXISTS "Admin can manage all prompt flags" ON public.prompt_flags;
DROP POLICY IF EXISTS "Users can view own prompt flags" ON public.prompt_flags;
DROP POLICY IF EXISTS "Authenticated can view prompt flags" ON public.prompt_flags;
DROP POLICY IF EXISTS "Authenticated can insert prompt flags" ON public.prompt_flags;
DROP POLICY IF EXISTS "Admin can update prompt flags" ON public.prompt_flags;
DROP POLICY IF EXISTS "Admin can delete prompt flags" ON public.prompt_flags;

CREATE POLICY "Authenticated can view prompt flags"
  ON public.prompt_flags FOR SELECT
  TO authenticated
  USING (
    (SELECT auth.uid()) = parent_id
    OR lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com'
  );

CREATE POLICY "Authenticated can insert prompt flags"
  ON public.prompt_flags FOR INSERT
  TO authenticated
  WITH CHECK (
    (SELECT auth.uid()) = parent_id
    OR lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com'
  );

CREATE POLICY "Admin can update prompt flags"
  ON public.prompt_flags FOR UPDATE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com')
  WITH CHECK (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

CREATE POLICY "Admin can delete prompt flags"
  ON public.prompt_flags FOR DELETE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt()) ->> 'email', '')) = 'umerjadoon7007@gmail.com');

-- Enable Supabase Realtime events for instant Admin bad-prompt alerts
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'prompt_flags'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.prompt_flags;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'admin_incidents'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.admin_incidents;
  END IF;
END $$;
