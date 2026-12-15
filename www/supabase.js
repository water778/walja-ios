// Supabase Configuration
// Set these in your environment or deployment platform (Vercel, etc.)
// DO NOT commit actual keys to the repository

const SUPABASE_URL = window.SUPABASE_URL || '';
const SUPABASE_ANON_KEY = window.SUPABASE_ANON_KEY || '';

let supabaseClient = null;

function initSupabase() {
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
    console.warn('Supabase not configured. Using local storage fallback.');
    return null;
  }
  if (typeof supabase !== 'undefined') {
    supabaseClient = supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
    return supabaseClient;
  }
  return null;
}

async function supabaseSignUp(email, password, nickname) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.auth.signUp({
    email,
    password,
    options: { data: { nickname } }
  });
  return { data, error };
}

async function supabaseSignIn(email, password) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.auth.signInWithPassword({ email, password });
  return { data, error };
}

async function supabaseSignOut() {
  if (!supabaseClient) return;
  await supabaseClient.auth.signOut();
}

async function supabaseGetUser() {
  if (!supabaseClient) return null;
  const { data: { user } } = await supabaseClient.auth.getUser();
  return user;
}

async function supabaseSaveBooking(booking) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.from('bookings').insert(booking).select();
  return { data, error };
}

async function supabaseGetBookings(userId) {
  if (!supabaseClient) return { data: [], error: null };
  const { data, error } = await supabaseClient.from('bookings').select('*').eq('user_id', userId);
  return { data, error };
}

async function supabaseSaveBusiness(business) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.from('businesses').insert(business).select();
  return { data, error };
}

async function supabaseGetBusinesses() {
  if (!supabaseClient) return { data: [], error: null };
  const { data, error } = await supabaseClient.from('businesses').select('*').eq('active', true);
  return { data, error };
}

async function supabaseSendMessage(message) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.from('beach_live_messages').insert(message).select();
  return { data, error };
}

async function supabaseResetPassword(email) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.auth.resetPasswordForEmail(email);
  return { data, error };
}

function supabaseSubscribeChat(beach, callback) {
  if (!supabaseClient) return null;
  return supabaseClient
    .channel('chat-' + beach)
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'beach_live_messages', filter: `beach=eq.${beach}` }, callback)
    .subscribe();
}

async function supabaseCheckBookingConflict(service, beach, date) {
  if (!supabaseClient) return { conflict: false };
  const { data } = await supabaseClient.from('bookings').select('id').eq('service', service).eq('beach', beach).eq('date', date).eq('status', 'confirmed').limit(1);
  return { conflict: data && data.length > 0 };
}

async function supabaseSaveBeachReport(report) {
  if (!supabaseClient) return { error: 'Supabase not configured' };
  const payload = {
    beach: report.beach,
    client_id: report.client_id,
    answers: report.answers,
    user_id: report.user_id || null
  };
  const { data, error } = await supabaseClient.from('beach_reports').insert([payload]).select();
  if (error && error.code === '23505') {
    const { data: existing } = await supabaseClient.from('beach_reports').select('beach, answers, user_id').eq('client_id', report.client_id).single();
    if (existing && deepEqual(existing.answers, report.answers) && existing.beach === report.beach && existing.user_id === (report.user_id || null)) {
      return { data: null, error: null, duplicate: true };
    }
    return { data: null, error: { message: 'client_id conflict with different content', code: '23505' }, duplicate: false };
  }
  return { data, error };
}

function deepEqual(a, b) {
  if (a === b) return true;
  if (typeof a !== 'object' || typeof b !== 'object' || !a || !b) return false;
  const keysA = Object.keys(a).sort();
  const keysB = Object.keys(b).sort();
  if (keysA.length !== keysB.length) return false;
  return keysA.every((k, i) => k === keysB[i] && deepEqual(a[k], b[k]));
}

async function supabaseGetBeachReports(beach) {
  if (!supabaseClient) return { data: [], error: 'Supabase not configured' };
  const { data, error } = await supabaseClient.from('beach_reports').select('*').eq('beach', beach).order('created_at', { ascending: false }).limit(50);
  return { data: data || [], error };
}
