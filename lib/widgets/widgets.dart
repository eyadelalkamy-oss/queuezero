import 'package:material_ui/material_ui.dart';
class BusyChip extends StatelessWidget {
  const BusyChip(this.count, {super.key});
  final int count;
  @override
  Widget build(BuildContext context) {
    final (label, color) = count < 4
        ? ('Quiet', Colors.green)
        : count < 10
            ? ('Moderate', Colors.orange)
            : ('Busy', Colors.red);
    return Chip(label: Text(label), backgroundColor: color.withValues(alpha: .18), side: BorderSide(color: color));
  }
}

class Message extends StatelessWidget {
  const Message(this.text, {super.key, required this.onRetry});
  final String text;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ]),
        ),
      );
}

Future<void> guard(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
  }
}

/// Runs [onUpload] and shows progress while the photo is being sent.
class PhotoButton extends StatefulWidget {
  const PhotoButton({super.key, required this.onUpload});
  final Future<void> Function() onUpload;
  @override
  State<PhotoButton> createState() => _PhotoButtonState();
}

class _PhotoButtonState extends State<PhotoButton> {
  bool busy = false;

  Future<void> _run() async {
    setState(() => busy = true);
    await guard(context, widget.onUpload);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: busy ? null : _run,
        icon: const Icon(Icons.photo_camera_outlined),
        label: Text(busy ? 'Uploading...' : 'Upload place photo'),
      );
}
