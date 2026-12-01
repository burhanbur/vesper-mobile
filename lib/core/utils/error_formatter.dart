import '../network/api_client.dart';

/// Formats an arbitrary error/exception into clean, human-readable Indonesian copy
/// without leaking technical class prefixes like `ApiFailure:` or `Bad state:`.
String formatUserError(
  Object? error, {
  String fallback = 'Terjadi kesalahan. Silakan coba lagi.',
}) {
  if (error == null) return fallback;
  final raw = error is ApiFailure ? error.message : error.toString();
  final cleaned = raw
      .replaceFirst(
        RegExp(
          r'^(ApiFailure|Bad state|StateError|FormatException|ArgumentError|Exception):\s*',
        ),
        '',
      )
      .trim();
  return cleaned.isEmpty ? fallback : cleaned;
}
