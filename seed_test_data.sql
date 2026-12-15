-- Seed data for walja-test only
-- Run this in walja-test SQL Editor
-- Creates test businesses and resources for booking tests

-- Test business for Revere Beach
INSERT INTO businesses (id, type, name, beach, country, price, active)
VALUES 
  ('11111111-1111-1111-1111-111111111111', 'chairs', 'Revere Beach Chairs', 'Revere Beach', 'USA', 15.00, true),
  ('22222222-2222-2222-2222-222222222222', 'umbrellas', 'Revere Beach Umbrellas', 'Revere Beach', 'USA', 25.00, true),
  ('33333333-3333-3333-3333-333333333333', 'jetski', 'Revere Beach Jet Ski', 'Revere Beach', 'USA', 80.00, true)
ON CONFLICT (id) DO NOTHING;

-- Resources for each business
INSERT INTO resources (id, business_id, type, name, active)
VALUES 
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'chair', 'Chair A1', true),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '11111111-1111-1111-1111-111111111111', 'chair', 'Chair A2', true),
  ('cccccccc-cccc-cccc-cccc-cccccccccccc', '22222222-2222-2222-2222-222222222222', 'umbrella', 'Umbrella B1', true),
  ('dddddddd-dddd-dddd-dddd-dddddddddddd', '22222222-2222-2222-2222-222222222222', 'umbrella', 'Umbrella B2', true),
  ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', '33333333-3333-3333-3333-333333333333', 'jetski', 'Jet Ski C1', true)
ON CONFLICT (id) DO NOTHING;

SELECT 'Seed data created' AS status;
