-- Migration: Add client_id to beach_reports for idempotent offline sync
-- Apply to walja-test only. Do not apply to production yet.

ALTER TABLE beach_reports 
  ADD COLUMN IF NOT EXISTS client_id TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS idx_beach_reports_client_id 
  ON beach_reports(client_id) 
  WHERE client_id IS NOT NULL;

-- Ensure created_at exists for ordering
ALTER TABLE beach_reports 
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT now();

-- RLS: users can insert their own reports, read all for a beach
ALTER TABLE beach_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can insert own reports" ON beach_reports;
CREATE POLICY "Users can insert own reports" ON beach_reports
  FOR INSERT WITH CHECK (auth.uid() = user_id OR user_id IS NULL);

DROP POLICY IF EXISTS "Anyone can read beach reports" ON beach_reports;
CREATE POLICY "Anyone can read beach reports" ON beach_reports
  FOR SELECT USING (true);

-- Prevent updates to others' reports
DROP POLICY IF EXISTS "Users can update own reports" ON beach_reports;
CREATE POLICY "Users can update own reports" ON beach_reports
  FOR UPDATE USING (auth.uid() = user_id);
