import 'package:material_ui/material_ui.dart';

import '../services/push.dart';
import '../services/updater.dart';
import 'widgets.dart';

/// Offers a newer version of the app and shows the download progress.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Updater.available, Updater.progress]),
        builder: (context, _) {
          final version = Updater.available.value;
          final progress = Updater.progress.value;

          if (version == null) return const SizedBox.shrink();

          return Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              leading: const Icon(Icons.system_update),
              title: Text('Version $version is ready'),
              subtitle: progress == null
                  ? null
                  : LinearProgressIndicator(value: progress),
              trailing: FilledButton(
                onPressed: progress == null
                    ? () => guard(context, Updater.install)
                    : null,
                child: Text(
                  progress == null ? 'Update' : '${(progress * 100).round()}%',
                ),
              ),
            ),
          );
        },
      );
}

/// Explains which notifications work on this phone.
class NotificationStatus extends StatelessWidget {
  const NotificationStatus({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Push.registered, Push.problem]),
        builder: (context, _) {
          final problem = Push.problem.value;
          final status = Push.registered.value
              ? 'Push is on. Google delivers alerts even when the app is '
                  'closed.'
              : problem == null
                  ? 'Connecting to Google...'
                  : 'Push is off: $problem';

          return AlertDialog(
            title: const Text('Notifications'),
            content: SingleChildScrollView(
              child: Text(
                '$status\n\n'
                'While you are in a queue, the app also follows it in the '
                'background and alerts you itself.',
              ),
            ),
            actions: [
              if (problem != null)
                const TextButton(
                  onPressed: Push.register,
                  child: Text('Try again'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          );
        },
      );
}
