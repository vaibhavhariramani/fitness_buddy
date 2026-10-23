import 'package:cloud_functions/cloud_functions.dart';

/// Talks to the `generateApiKey`/`revokeApiKey` Cloud Functions that back
/// Settings > "Connect an AI assistant" — the personal API key a user gives
/// to an external AI client (Claude, ChatGPT, Grok) so it can log meals and
/// workouts into their Fitness Buddy account via the MCP server / REST API
/// in functions/index.js.
class IntegrationService {
  final FirebaseFunctions _functions;

  IntegrationService({FirebaseFunctions? functions})
    : _functions = functions ?? FirebaseFunctions.instance;

  /// Issues a new API key, revoking any previous one. The raw key is
  /// returned exactly once — the server only ever stores its hash, so it
  /// cannot be fetched again after this call returns.
  Future<String> generateApiKey() async {
    final result = await _functions.httpsCallable('generateApiKey').call();
    return result.data['apiKey'] as String;
  }

  /// Revokes the active API key, if any.
  Future<void> revokeApiKey() async {
    await _functions.httpsCallable('revokeApiKey').call();
  }
}
