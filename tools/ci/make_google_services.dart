// Writes android/app/google-services.json from lib/firebase_options.dart, so
// CI can build an APK without a second secret.
//
//   dart tools/ci/make_google_services.dart
//
// The result has no OAuth clients: everything works except Google sign-in on
// Android, which needs the real file from the Firebase console.
import 'dart:convert';
import 'dart:io';

const _packageName = 'com.fitnessbuddy.fitness_buddy';

void main() {
  final source = File('lib/firebase_options.dart').readAsStringSync();
  final block = RegExp(
    r'FirebaseOptions\s+android\s*=\s*FirebaseOptions\((.*?)\);',
    dotAll: true,
  ).firstMatch(source)?.group(1);
  if (block == null) {
    stderr.writeln('No android options in lib/firebase_options.dart');
    exit(1);
  }

  String option(String name) {
    final value = RegExp(
      "$name:\\s*['\"]([^'\"]+)['\"]",
    ).firstMatch(block)?.group(1);
    if (value == null) {
      stderr.writeln('android options have no $name');
      exit(1);
    }
    return value;
  }

  final json = {
    'project_info': {
      'project_number': option('messagingSenderId'),
      'project_id': option('projectId'),
      'storage_bucket': option('storageBucket'),
    },
    'client': [
      {
        'client_info': {
          'mobilesdk_app_id': option('appId'),
          'android_client_info': {'package_name': _packageName},
        },
        'oauth_client': <Object>[],
        'api_key': [
          {'current_key': option('apiKey')},
        ],
        'services': <String, Object>{},
      },
    ],
    'configuration_version': '1',
  };
  File(
    'android/app/google-services.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(json));
}
