
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/push.dart';
import '../services/services.dart';
import '../widgets/widgets.dart';
import 'place_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _retry(AppState state) {
    final nextRadius = switch (state.radius) {
      1000 => 3000,
      3000 => 8000,
      _ => 8000,
    };

    state.filter(
      newType: state.type,
      newRadius: nextRadius,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = s.sorted;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby queues'),
        actions: [
          DropdownButton<int>(
            value: s.radius,
            items: [
              for (final r in [1000, 3000, 8000])
                DropdownMenuItem(
                  value: r,
                  child: Text('${r ~/ 1000} km'),
                ),
            ],
            onChanged: (r) => s.filter(
              newType: s.type,
              newRadius: r,
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: Push.signOut,
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in <String?>[null, ...PlacesApi.types])
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(
                      label: Text(t?.replaceAll('_', ' ') ?? 'all'),
                      selected: s.type == t,
                      onSelected: (_) => s.filter(newType: t),
                    ),
                  ),
              ],
            ),
          ),
          ValueListenableBuilder<String?>(
            valueListenable: Push.problem,
            builder: (_, problem, _) => problem == null
                ? const SizedBox.shrink()
                : MaterialBanner(
                    content: Text(
                      'This phone cannot get notifications while the app is '
                      'closed.\n$problem',
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                    ),
                    actions: const [
                      TextButton(
                        onPressed: Push.register,
                        child: Text('Try again'),
                      ),
                    ],
                  ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: s.loading
                  ? const Center(
                      child: CircularProgressIndicator(),
                    )
                  : s.error != null
                      ? Message(
                          s.error!,
                          onRetry: s.load,
                        )
                      : list.isEmpty
                          ? Message(
                              'No places found. Try a larger distance.',
                              onRetry: () => _retry(s),
                            )
                          : RefreshIndicator(
                              onRefresh: s.load,
                              child: ListView.builder(
                                itemCount: list.length,
                                itemBuilder: (_, i) {
                                  final p = list[i];
                                  final position = s.position(p.id);

                                  final estimatedWait = position > 0
                                      ? s.userWaitMin(p.id)
                                      : s.waitMin(p.id);

                                  return Card(
                                    child: ListTile(
                                      title: Text(
                                        p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${i == 0 ? 'Fastest option. ' : ''}'
                                        'Wait $estimatedWait min, '
                                        '${s.distance(p).round()} m away'
                                        '${position > 0 ? '\nYour position: $position' : ''}',
                                      ),
                                      trailing: BusyChip(s.waiting(p.id)),
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => PlaceScreen(p),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }
}
