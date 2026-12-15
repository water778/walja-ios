// Authenticated RLS and booking tests for walja-test
// Requires: SUPABASE_URL, SUPABASE_ANON_KEY, TEST_USER_A_PASSWORD, TEST_USER_B_PASSWORD
// Run after test users are created and confirmed

const { createClient } = require('@supabase/supabase-js');

const url = process.env.SUPABASE_URL;
const anon = process.env.SUPABASE_ANON_KEY;
const passA = process.env.TEST_USER_A_PASSWORD;
const passB = process.env.TEST_USER_B_PASSWORD;

if (!url || !anon || !passA || !passB) {
  console.error('Missing required env vars');
  process.exit(1);
}

async function login(email, password) {
  const client = createClient(url, anon, { realtime: { transport: require('ws') } });
  const { data, error } = await client.auth.signInWithPassword({ email, password });
  if (error) throw new Error(email + ' login failed: ' + error.message);
  return client;
}

async function run() {
  console.log('=== Authenticated Tests ===');

  const clientA = await login('testa@example.com', passA);
  const clientB = await login('testb@example.com', passB);
  console.log('Both users logged in');

  // User A tries to read own reports (should succeed or return empty)
  const { data: aReports, error: aErr } = await clientA.from('beach_reports').select('client_id').limit(5);
  console.log('User A read beach_reports:', aErr ? 'BLOCKED ' + aErr.message : 'OK rows=' + (aReports?.length || 0));

  // User B tries to read User A's data (should be isolated)
  const { data: bReports, error: bErr } = await clientB.from('beach_reports').select('client_id').limit(5);
  console.log('User B read beach_reports:', bErr ? 'BLOCKED ' + bErr.message : 'OK rows=' + (bReports?.length || 0));

  // Try negative price booking as User A
  const { error: negErr } = await clientA.from('bookings').insert({
    business_id: '00000000-0000-0000-0000-000000000001',
    date: '2026-12-25',
    time_slot: '12:00',
    price: -10,
    status: 'pending'
  });
  console.log('Negative price booking:', negErr ? 'BLOCKED ' + negErr.message : 'ALLOWED');

  await clientA.auth.signOut();
  await clientB.auth.signOut();
  console.log('=== Done ===');
}

run().catch(e => { console.error(e.message); process.exit(1); });
