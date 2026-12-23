/// Adres projektu Supabase i jego klucz publiczny (publishable albo anon).
/// Wartości są w supabase/public.json.
///
/// Klucz publiczny może być jawny: dostępu pilnują reguły w supabase/migrations.
/// Klucza secret ani service_role nigdy tu nie wpisuj.
/// Dopóki pola są puste, aplikacja działa bez kont i ocen.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_KEY');
