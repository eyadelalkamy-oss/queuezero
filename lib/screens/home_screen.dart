import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/android.dart';
import '../services/push.dart';
import '../services/services.dart';
import '../widgets/android_widgets.dart';
import '../widgets/widgets.dart';
import 'place_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _onSearch(AppState s, String text) {
    setState(() => _query = text);
    // Wait until the user stops typing before asking the server.
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 500),
      () => s.findClaimed(text),
    );
  }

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
    final query = _query.trim();
    final list = s.search(query);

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
          if (isAndroid)
            IconButton(
              tooltip: 'Notifications',
              icon: const Icon(Icons.notifications_outlined),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const NotificationStatus(),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search places',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              textInputAction: TextInputAction.search,
              onChanged: (text) => _onSearch(s, text),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: FilterChip(
                    avatar: const Icon(Icons.storefront, size: 18),
                    label: const Text('Registered'),
                    tooltip: 'Show every registered business, wherever it is',
                    selected: s.registeredOnly,
                    onSelected: (_) => s.toggleRegistered(),
                  ),
                ),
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
          const UpdateBanner(),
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
                      : list.isEmpty && query.isNotEmpty
                          ? Center(child: Text('No places match "$_query".'))
                      : list.isEmpty && s.registeredOnly
                          ? const Center(
                              child: Text('Loading registered places...'),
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
