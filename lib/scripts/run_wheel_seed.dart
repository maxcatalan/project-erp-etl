import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../shared/config/supabase_config.dart';
import 'seed_wheel_building_data.dart';

/// Quick script to seed wheel building demo data
/// Run with: flutter run lib/scripts/run_wheel_seed.dart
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

  // Sign in
  print('🔐 Signing in with supplied seed account...');
  await Supabase.instance.client.auth.signInWithPassword(
    email: seedEmail,
    password: seedPassword,
  );

  print('✅ Signed in successfully');

  // Run the seed
  await seedWheelBuildingData();

  print('');
  print('🎉 All done! You can close this now.');
}
