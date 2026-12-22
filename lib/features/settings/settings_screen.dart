import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme_mode_controller.dart';
import '../../core/providers.dart';
import '../../core/utils/calculations.dart';
import '../../models/user_profile.dart';
import '../auth/providers/auth_controller.dart';
import '../../services/health_service.dart';
import '../data_export/export_data_tile.dart';
import '../tracking/workouts/rest_timer_default_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _displayNameController = TextEditingController();
  final _weightController = TextEditingController();
  final _targetWeightController = TextEditingController();
  final _heightController = TextEditingController();
  String? _prefilledForUid;

  @override
  void dispose() {
    _displayNameController.dispose();
    _weightController.dispose();
    _targetWeightController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  void _prefillIfNeeded(UserProfile profile) {
    if (_prefilledForUid == profile.uid) return;
    _prefilledForUid = profile.uid;
    _displayNameController.text = profile.displayName;
    _weightController.text = profile.currentWeightKg.toStringAsFixed(1);
    _targetWeightController.text = profile.targetWeightKg.toStringAsFixed(1);
    _heightController.text = profile.heightCm.toStringAsFixed(1);
  }

  Future<void> _saveDisplayName(UserProfile profile) async {
    final displayName = _displayNameController.text.trim();
    if (displayName.isEmpty || displayName == profile.displayName) return;

    await ref
        .read(userRepoProvider)
        .updateDisplayName(profile.uid, displayName);
    await ref.read(authServiceProvider).updateDisplayName(displayName);

    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Name updated')));
    }
  }

  Future<void> _saveProfile(UserProfile profile) async {
    final weight =
        double.tryParse(_weightController.text) ?? profile.currentWeightKg;
    final target =
        double.tryParse(_targetWeightController.text) ?? profile.targetWeightKg;
    final height = double.tryParse(_heightController.text) ?? profile.heightCm;

    final bmi = FitnessCalculations.bmi(weightKg: weight, heightCm: height);
    final tdee = FitnessCalculations.tdee(
      weightKg: weight,
      heightCm: height,
      age: profile.age,
      gender: profile.gender,
      activityLevel: profile.activityLevel,
    );
    final calorieTargets = FitnessCalculations.calorieTargets(tdee);
    final macros = FitnessCalculations.macros(
      calorieTarget: calorieTargets.maintenance,
      weightKg: weight,
    );

    await ref.read(userRepoProvider).updateProfile(profile.uid, {
      'currentWeightKg': weight,
      'targetWeightKg': target,
      'heightCm': height,
      'bmi': bmi,
      'bmiCategory': FitnessCalculations.bmiCategory(bmi).name,
      'tdee': tdee,
      'calorieTargets': calorieTargets.toJson(),
      'macros': macros.toJson(),
    });

    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile updated')));
    }
  }

  Future<void> _updatePrivacy(UserProfile profile, PrivacySettings privacy) {
    return ref.read(userRepoProvider).updateProfile(profile.uid, {
      'privacy': privacy.toJson(),
    });
  }

  Future<void> _updateReminders(
    UserProfile profile,
    ReminderSettings reminders,
  ) {
    return ref.read(userRepoProvider).updateProfile(profile.uid, {
      'reminders': reminders.toJson(),
    });
  }

  Future<void> _pickReminderTime(
    UserProfile profile,
    int currentMinutes,
    ValueChanged<int> onPicked,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: currentMinutes ~/ 60,
        minute: currentMinutes % 60,
      ),
    );
    if (picked != null) onPicked(picked.hour * 60 + picked.minute);
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete account?'),
            content: const Text(
              'This permanently deletes your account and all of your data — '
              'profile, weight/meal/workout history, photos, friends, and '
              'chats. This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(authControllerProvider.notifier).deleteAccount();
    final state = ref.read(authControllerProvider);
    if (state.hasError && mounted) {
      final error = state.error;
      final message =
          error is FirebaseFunctionsException
              ? (error.message ?? error.code)
              : 'Something went wrong. Please try again.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Couldn\'t open $url')));
    }
  }

  static const _mcpUrl =
      'https://us-central1-expense-tracker-71917.cloudfunctions.net/mcp';
  static const _openApiUrl =
      'https://us-central1-expense-tracker-71917.cloudfunctions.net/openapiSpec';

  static const _chatGptSteps = [
    'Go to chatgpt.com > My GPTs > Create a GPT (or edit one you already '
        'have).',
    'Open the Configure tab, scroll down to Actions, and tap Create new '
        'action.',
    'Tap Import from URL and paste: $_openApiUrl',
    'Under Authentication, choose API Key, set Auth Type to Bearer, and '
        'paste the key above into the API Key field.',
    'Save your GPT, then try it: "I ate a spice bag for lunch" or "I did '
        '200 skips".',
  ];

  Future<void> _generateApiKey() async {
    try {
      final key = await ref.read(integrationServiceProvider).generateApiKey();
      if (mounted) await _showApiKeyDialog(key);
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Could not generate a key.')),
        );
      }
    }
  }

  Future<void> _regenerateApiKey() async {
    await ref.read(integrationServiceProvider).revokeApiKey();
    await _generateApiKey();
  }

  Future<void> _disconnectApiKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Disconnect AI assistant?'),
            content: const Text(
              'Any AI assistant using this key will no longer be able to '
              'log meals or workouts to your account.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Disconnect'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    await ref.read(integrationServiceProvider).revokeApiKey();
  }

  Future<void> _showApiKeyDialog(String apiKey) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            title: const Text('Your API key'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Copy this now — you won't be able to see it again. "
                    'Paste it as a Bearer token when connecting an AI '
                    'assistant.',
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            apiKey,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, size: 18),
                          tooltip: 'Copy',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: apiKey));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Copied')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Server URL (Claude / other MCP clients)',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  const SelectableText(
                    _mcpUrl,
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'ChatGPT (Custom GPT Actions)',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  ..._chatGptSteps.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry.key + 1}. ',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Expanded(
                            child: SelectableText(
                              entry.value,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Done, I've saved it"),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).valueOrNull;

    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    _prefillIfNeeded(profile);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Profile', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _displayNameController,
            decoration: InputDecoration(
              labelText: 'Display name',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: const Icon(Icons.check),
                onPressed: () => _saveDisplayName(profile),
              ),
            ),
            onSubmitted: (_) => _saveDisplayName(profile),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _weightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Current weight (kg)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _targetWeightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Target weight (kg)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _heightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Height (cm)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _saveProfile(profile),
            child: const Text('Save profile'),
          ),
          const SizedBox(height: 32),
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text('System'),
                icon: Icon(Icons.brightness_auto),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text('Light'),
                icon: Icon(Icons.light_mode),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text('Dark'),
                icon: Icon(Icons.dark_mode),
              ),
            ],
            selected: {ref.watch(themeModeProvider)},
            onSelectionChanged:
                (selection) => ref
                    .read(themeModeProvider.notifier)
                    .setThemeMode(selection.first),
          ),
          const SizedBox(height: 32),
          Text('Workouts', style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            title: const Text('Rest timer on by default'),
            subtitle: const Text(
              'Off by default — starts the countdown after every completed '
              'set on newly added exercises. Can still be toggled per '
              'exercise from its menu during a workout.',
            ),
            value: ref.watch(restTimerDefaultProvider),
            onChanged:
                (v) =>
                    ref.read(restTimerDefaultProvider.notifier).setEnabled(v),
          ),
          const SizedBox(height: 32),
          Text('Health', style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            title: const Text('Apple Health'),
            subtitle: const Text(
              'Show today\'s steps and last night\'s sleep on your dashboard. '
              'Read on this device only — never uploaded.',
            ),
            value: ref.watch(healthConnectedProvider).valueOrNull ?? true,
            onChanged: (v) async {
              final service = ref.read(healthServiceProvider);
              if (v) {
                await service.connect();
              } else {
                await service.disconnect();
              }
              ref.invalidate(healthConnectedProvider);
              ref.invalidate(healthSummaryProvider);
            },
          ),
          const SizedBox(height: 32),
          Text(
            'Privacy — what friends can see',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SwitchListTile(
            title: const Text('Share weight trend'),
            value: profile.privacy.shareWeight,
            onChanged:
                (v) => _updatePrivacy(
                  profile,
                  PrivacySettings(
                    shareWeight: v,
                    shareWorkouts: profile.privacy.shareWorkouts,
                    shareStreak: profile.privacy.shareStreak,
                    shareMeals: profile.privacy.shareMeals,
                    shareStories: profile.privacy.shareStories,
                  ),
                ),
          ),
          SwitchListTile(
            title: const Text('Share workouts'),
            value: profile.privacy.shareWorkouts,
            onChanged:
                (v) => _updatePrivacy(
                  profile,
                  PrivacySettings(
                    shareWeight: profile.privacy.shareWeight,
                    shareWorkouts: v,
                    shareStreak: profile.privacy.shareStreak,
                    shareMeals: profile.privacy.shareMeals,
                    shareStories: profile.privacy.shareStories,
                  ),
                ),
          ),
          SwitchListTile(
            title: const Text('Share streak'),
            value: profile.privacy.shareStreak,
            onChanged:
                (v) => _updatePrivacy(
                  profile,
                  PrivacySettings(
                    shareWeight: profile.privacy.shareWeight,
                    shareWorkouts: profile.privacy.shareWorkouts,
                    shareStreak: v,
                    shareMeals: profile.privacy.shareMeals,
                    shareStories: profile.privacy.shareStories,
                  ),
                ),
          ),
          SwitchListTile(
            title: const Text("Share today's meal photos"),
            subtitle: const Text(
              'On by default — turn off to keep your meal photos private',
            ),
            value: profile.privacy.shareMeals,
            onChanged:
                (v) => _updatePrivacy(
                  profile,
                  PrivacySettings(
                    shareWeight: profile.privacy.shareWeight,
                    shareWorkouts: profile.privacy.shareWorkouts,
                    shareStreak: profile.privacy.shareStreak,
                    shareMeals: v,
                    shareStories: profile.privacy.shareStories,
                  ),
                ),
          ),
          SwitchListTile(
            title: const Text('Share my story'),
            subtitle: const Text(
              'On by default — lets friends see your 24h weight/meal photo '
              'stories and daily summary. Turn off to keep them private.',
            ),
            value: profile.privacy.shareStories,
            onChanged:
                (v) => _updatePrivacy(
                  profile,
                  PrivacySettings(
                    shareWeight: profile.privacy.shareWeight,
                    shareWorkouts: profile.privacy.shareWorkouts,
                    shareStreak: profile.privacy.shareStreak,
                    shareMeals: profile.privacy.shareMeals,
                    shareStories: v,
                  ),
                ),
          ),
          const SizedBox(height: 32),
          Text(
            'Connect an AI assistant',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Let Claude, ChatGPT, or Grok log meals and workouts to your '
            'account by chatting naturally — e.g. "I ate a spice bag for '
            'lunch" or "I did 200 skips".',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.smart_toy_outlined),
            title: Text(
              profile.hasApiKey ? 'API access enabled' : 'Not connected',
            ),
            subtitle:
                profile.hasApiKey && profile.apiKeyCreatedAt != null
                    ? Text(
                      'Since ${DateFormat.yMMMd().format(profile.apiKeyCreatedAt!)}',
                    )
                    : null,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!profile.hasApiKey)
                FilledButton.icon(
                  onPressed: _generateApiKey,
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: const Text('Generate API key'),
                )
              else ...[
                OutlinedButton(
                  onPressed: _regenerateApiKey,
                  child: const Text('Regenerate key'),
                ),
                OutlinedButton(
                  onPressed: _disconnectApiKey,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  child: const Text('Disconnect'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 32),
          Text('Reminders', style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            title: const Text('Meal & workout reminders'),
            subtitle: const Text(
              'Get nudged to log breakfast, lunch, a workout, and dinner',
            ),
            value: profile.reminders.enabled,
            onChanged:
                (v) => _updateReminders(
                  profile,
                  profile.reminders.copyWith(enabled: v),
                ),
          ),
          if (profile.reminders.enabled) ...[
            _ReminderTimeTile(
              label: 'Breakfast',
              minutes: profile.reminders.breakfastMinutes,
              onTap:
                  () => _pickReminderTime(
                    profile,
                    profile.reminders.breakfastMinutes,
                    (m) => _updateReminders(
                      profile,
                      profile.reminders.copyWith(breakfastMinutes: m),
                    ),
                  ),
            ),
            _ReminderTimeTile(
              label: 'Lunch',
              minutes: profile.reminders.lunchMinutes,
              onTap:
                  () => _pickReminderTime(
                    profile,
                    profile.reminders.lunchMinutes,
                    (m) => _updateReminders(
                      profile,
                      profile.reminders.copyWith(lunchMinutes: m),
                    ),
                  ),
            ),
            _ReminderTimeTile(
              label: 'Workout',
              minutes: profile.reminders.workoutMinutes,
              onTap:
                  () => _pickReminderTime(
                    profile,
                    profile.reminders.workoutMinutes,
                    (m) => _updateReminders(
                      profile,
                      profile.reminders.copyWith(workoutMinutes: m),
                    ),
                  ),
            ),
            _ReminderTimeTile(
              label: 'Dinner',
              minutes: profile.reminders.dinnerMinutes,
              onTap:
                  () => _pickReminderTime(
                    profile,
                    profile.reminders.dinnerMinutes,
                    (m) => _updateReminders(
                      profile,
                      profile.reminders.copyWith(dinnerMinutes: m),
                    ),
                  ),
            ),
            SwitchListTile(
              title: const Text('Playful snack nudges'),
              subtitle: const Text(
                'A couple of lighthearted "skip the junk food" pings a day',
              ),
              value: profile.reminders.junkFoodNudgesEnabled,
              onChanged:
                  (v) => _updateReminders(
                    profile,
                    profile.reminders.copyWith(junkFoodNudgesEnabled: v),
                  ),
            ),
          ],
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.self_improvement_outlined),
            title: const Text('Wellness reminders'),
            subtitle: const Text(
              'Medicine, yoga, meditation, or anything else',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/wellness-reminders'),
          ),
          const SizedBox(height: 8),
          const ExportDataTile(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy Policy'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => _openUrl('https://fitness-buddy.web.app/privacy.html'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of Service'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => _openUrl('https://fitness-buddy.web.app/terms.html'),
          ),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            onPressed:
                () => ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _confirmDeleteAccount,
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              side: BorderSide(color: Theme.of(context).colorScheme.error),
            ),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete account'),
          ),
        ],
      ),
    );
  }
}

class _ReminderTimeTile extends StatelessWidget {
  final String label;
  final int minutes;
  final VoidCallback onTap;

  const _ReminderTimeTile({
    required this.label,
    required this.minutes,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: TextButton(onPressed: onTap, child: Text(time.format(context))),
    );
  }
}
