-- Update Supabase RLS policies so ONLY umerjadoon7007@gmail.com has admin visibility
-- and can delete flagged stories in StoryNest Admin.

DROP POLICY IF EXISTS "Admin can view all profiles" ON public.profiles;
CREATE POLICY "Admin can view all profiles"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt() ->> 'email'), '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all children" ON public.children;
CREATE POLICY "Admin can view all children"
  ON public.children
  FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt() ->> 'email'), '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all stories" ON public.stories;
CREATE POLICY "Admin can view all stories"
  ON public.stories
  FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt() ->> 'email'), '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can delete stories" ON public.stories;
CREATE POLICY "Admin can delete stories"
  ON public.stories
  FOR DELETE
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt() ->> 'email'), '')) = 'umerjadoon7007@gmail.com');

DROP POLICY IF EXISTS "Admin can view all preferences" ON public.preferences;
CREATE POLICY "Admin can view all preferences"
  ON public.preferences
  FOR SELECT
  TO authenticated
  USING (lower(coalesce((SELECT auth.jwt() ->> 'email'), '')) = 'umerjadoon7007@gmail.com');
