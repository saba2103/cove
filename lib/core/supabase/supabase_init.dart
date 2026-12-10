import 'package:supabase_flutter/supabase_flutter.dart';

const String _kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://dklecfmiccevnkhxnwmo.supabase.co',
);
const String _kSupabaseKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_ZyWIEhlCfe_GkrpnK0T3EQ_YqYW0_Jw',
  ),
);

/// Sets up Supabase once per isolate (the app, the push handler and the
/// background task, `V3.18d`).
Future<void> ensureCoveSupabaseInitialized() async {
  if (_kSupabaseUrl.isEmpty || _kSupabaseKey.isEmpty) return;
  try {
    Supabase.instance.client;
    return;
  } catch (_) {}
  try {
    await Supabase.initialize(
      url: _kSupabaseUrl,
      // ignore: deprecated_member_use
      anonKey: _kSupabaseKey,
    );
  } catch (_) {
    // No Supabase: the client provider stays null and the app works offline.
  }
}
