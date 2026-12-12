import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/place.dart';
import '../providers/app_state.dart';
import '../services/services.dart';
import '../widgets/widgets.dart';

class BusinessScreen extends StatelessWidget {
  const BusinessScreen(this.place, {super.key});

  final Place place;

  Future<void> _upload() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 80,
    );

    if (file == null) return;

    await Db.uploadPhoto(place.id, await file.readAsBytes());
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final queue = s.queues[place.id] ?? [];
    final avg = s.avgMin(place.id);

    void setAvg(int v) {
      if (v < 1 || v > 120) return;

      guard(
        context,
        () => Db.setAvgMin(place.id, v),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage queue'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            '${queue.length} waiting',
            style: Theme.of(context).textTheme.headlineMedium,
          ),

          Row(
            children: [
              Expanded(
                child: Text('$avg min per customer'),
              ),
              IconButton(
                onPressed: avg > 1 ? () => setAvg(avg - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                onPressed: avg < 120 ? () => setAvg(avg + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),

          FilledButton(
            onPressed: queue.isEmpty
                ? null
                : () => guard(
                      context,
                      () => Db.remove(place.id, queue.first),
                    ),
            child: const Text('Serve next customer'),
          ),

          const SizedBox(height: 12),
          PhotoButton(onUpload: _upload),
        ],
      ),
    );
  }
}