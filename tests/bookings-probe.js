// Probe bookings table protections on walja-test (anon key only)
// Run: SUPABASE_URL=... SUPABASE_ANON_KEY=... node tests/bookings-probe.js

const { createClient } = require('@supabase/supabase-js');
const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_ANON_KEY;
if (!url || !key) { console.error('Missing env'); process.exit(1); }
const supabase = createClient(url, key, { realtime: { transport: require('ws') } });

async function probe() {
  console.log('=== Bookings Probe (anon) ===');

  // Try insert with negative price
  const badPrice = {
    business_id: '00000000-0000-0000-0000-000000000001',
    resource_uuid: '00000000-0000-0000-0000-000000000002',
    date: '2026-12-20',
    time_slot: '10:00',
    price: -50,
    status: 'pending'
  };
  const { error: negErr } = await supabase.from('bookings').insert(badPrice);
  console.log('Negative price insert:', negErr ? 'BLOCKED (' + negErr.message + ')' : 'ALLOWED');

  // Try insert with status = confirmed directly
  const confirmed = { ...badPrice, price: 15, status: 'confirmed' };
  const { error: confErr } = await supabase.from('bookings').insert(confirmed);
  console.log('Direct confirmed insert:', confErr ? 'BLOCKED (' + confErr.message + ')' : 'ALLOWED');

  // Try read bookings
  const { data, error: readErr } = await supabase.from('bookings').select('id').limit(1);
  console.log('Anonymous read bookings:', readErr ? 'BLOCKED (' + readErr.message + ')' : 'ALLOWED rows=' + (data?.length || 0));

  console.log('=== Done ===');
}
probe().catch(e => { console.error(e); process.exit(1); });
