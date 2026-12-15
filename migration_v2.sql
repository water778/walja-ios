-- Walja Migration v2: Merge existing and new schema
-- Safe to re-run (idempotent)
-- Preserves all existing tables and data

-- ============================================
-- 1. PROFILES: Add photo_url if missing
-- ============================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'profiles' AND column_name = 'photo_url'
  ) THEN
    ALTER TABLE profiles ADD COLUMN photo_url TEXT;
  END IF;
END $$;

-- ============================================
-- 2. BEACH REPORTS: New table (separate from chat reports)
-- ============================================
CREATE TABLE IF NOT EXISTS beach_reports (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id),
  beach TEXT NOT NULL,
  answers JSONB,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE beach_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view beach reports" ON beach_reports;
CREATE POLICY "Anyone can view beach reports" ON beach_reports 
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Authenticated users can create beach reports" ON beach_reports;
CREATE POLICY "Authenticated users can create beach reports" ON beach_reports 
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- ============================================
-- 3. BUSINESSES: Partners table
-- ============================================
CREATE TABLE IF NOT EXISTS businesses (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  owner_id UUID REFERENCES auth.users(id),
  type TEXT NOT NULL,
  name TEXT NOT NULL,
  beach TEXT NOT NULL,
  country TEXT NOT NULL,
  price DECIMAL(10,2),
  active BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE businesses ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view active businesses" ON businesses;
CREATE POLICY "Anyone can view active businesses" ON businesses 
  FOR SELECT USING (active = true);

DROP POLICY IF EXISTS "Owners can manage own businesses" ON businesses;
CREATE POLICY "Owners can manage own businesses" ON businesses 
  FOR ALL USING (auth.uid() = owner_id);

-- ============================================
-- 4. BOOKINGS: With conflict prevention
-- ============================================
CREATE TABLE IF NOT EXISTS bookings (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id),
  business_id UUID REFERENCES businesses(id),
  service TEXT NOT NULL,
  price DECIMAL(10,2) NOT NULL,
  date DATE,
  time_slot TEXT,
  beach TEXT,
  status TEXT DEFAULT 'pending',
  payment_id TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Add time_slot if table exists but column missing
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'bookings' AND column_name = 'time_slot'
  ) THEN
    ALTER TABLE bookings ADD COLUMN time_slot TEXT;
  END IF;
END $$;

ALTER TABLE bookings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own bookings" ON bookings;
CREATE POLICY "Users can view own bookings" ON bookings 
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can create bookings" ON bookings;
CREATE POLICY "Users can create bookings" ON bookings 
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- Prevent double booking: same business + date + time_slot
DROP INDEX IF EXISTS idx_booking_conflict;
CREATE UNIQUE INDEX idx_booking_conflict 
  ON bookings (business_id, date, time_slot) 
  WHERE status IN ('pending', 'confirmed') AND time_slot IS NOT NULL;

-- ============================================
-- 5. REALTIME: Enable for new tables
-- ============================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND tablename = 'bookings'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE bookings;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables 
    WHERE pubname = 'supabase_realtime' AND tablename = 'beach_reports'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE beach_reports;
  END IF;
END $$;

-- ============================================
-- 6. PRICE PROTECTION: Trigger to prevent client price manipulation
-- ============================================
CREATE OR REPLACE FUNCTION protect_booking_price()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF OLD.price IS DISTINCT FROM NEW.price THEN
      RAISE EXCEPTION 'Price cannot be modified after booking creation';
    END IF;
    IF OLD.payment_id IS NOT NULL AND OLD.payment_id IS DISTINCT FROM NEW.payment_id THEN
      RAISE EXCEPTION 'Payment ID cannot be modified';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_protect_booking ON bookings;
CREATE TRIGGER trg_protect_booking
  BEFORE UPDATE ON bookings
  FOR EACH ROW EXECUTE FUNCTION protect_booking_price();

-- ============================================
-- DONE: Migration complete
-- ============================================
SELECT 'Migration v2 complete' AS status;
