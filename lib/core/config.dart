// Réglages publics (adresse du serveur : kServer dans lib/api.dart) de l'application (aucun secret ici). L'adresse et la clé PUBLIQUE de Supabase
// sont les mêmes que celles du site (déjà visibles dans chaque navigateur) ; on peut les remplacer
// à la compilation : --dart-define=SUPABASE_URL=… --dart-define=SUPABASE_PUBLISHABLE_KEY=…
const String kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://algkyzwpjdjeplbmnufm.supabase.co',
);

const String kSupabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_31fPC8t-THSQ_3Vg5XwFag_kke1qcyJ',
);

/// Fuseau de référence de CORABEILLE (dates affichées), comme le site.
const String kTimeZone = 'Africa/Porto-Novo';

/// Retour dans l'application après la connexion Google (à déclarer dans Supabase › Auth ›
/// URL Configuration › Redirect URLs).
const String kAuthRedirect = 'com.corabeille.app://login-callback';
