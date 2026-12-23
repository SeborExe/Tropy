/// Adres projektu Supabase i jego klucz publiczny (publishable albo anon).
/// Wartości są w supabase/public.json.
///
/// Klucz publiczny może być jawny: dostępu pilnują reguły w supabase/migrations.
/// Klucza secret ani service_role nigdy tu nie wpisuj.
/// Dopóki pola są puste, aplikacja działa bez kont i ocen.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

/// Identyfikator klienta typu „Web application” z Google Cloud. Też jest jawny.
/// Dopóki jest pusty, nie ma przycisku logowania Google.
const googleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
