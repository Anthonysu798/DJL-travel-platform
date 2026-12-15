import 'core/app_config.dart';
import 'features/checkout/data/internal_payments.dart';
import 'standalone.dart';

/// Separate entry point for the debug-only simulator and emulator packages.
/// The internal build also omits the native card plugin before registration.
void main() {
  if (!internalMockBuild) {
    throw StateError('The internal launcher requires the mock profile.');
  }
  launchTravel(InternalMockPayments.new);
}
