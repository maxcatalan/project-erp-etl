import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../shared/config/supabase_config.dart';
import 'seed_bikes_and_wheels.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const seedEmail = String.fromEnvironment('SUPABASE_SEED_EMAIL');
  const seedPassword = String.fromEnvironment('SUPABASE_SEED_PASSWORD');

  if (seedEmail.isEmpty || seedPassword.isEmpty) {
    print('❌ Missing SUPABASE_SEED_EMAIL or SUPABASE_SEED_PASSWORD.');
    print(
        'Run this script with --dart-define=SUPABASE_SEED_EMAIL=... --dart-define=SUPABASE_SEED_PASSWORD=...');
    return;
  }

  // Initialize Supabase
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  print('🔐 Logging in with supplied seed account...');

  // Sign in
  await Supabase.instance.client.auth.signInWithPassword(
    email: seedEmail,
    password: seedPassword,
  );

  print('✅ Logged in successfully');
  print('');

  // Run seed
  try {
    await seedBikesAndWheels();
    print('');
    print('🎉 All done! Press Ctrl+C to exit.');
  } catch (e, stackTrace) {
    print('❌ Error: $e');
    print('Stack trace: $stackTrace');
  }
}
