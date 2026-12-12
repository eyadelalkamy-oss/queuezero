import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/place.dart';
import '../providers/app_state.dart';
import '../services/services.dart';
import '../widgets/widgets.dart';
import 'business_screen.dart';

class PlaceScreen extends StatelessWidget {
  const PlaceScreen(this.place, {super.key});
  final Place place;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final id = place.id, pos = s.position(id);
    final owner = s.info[id]?['owner_id'];
    final photo = s.info[id]?['photo_url'] as String?;
    final big = Theme.of(context).textTheme.displayLarge;
    return Scaffold(
      appBar: AppBar(title: Text(place.name)),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        if (photo != null) Image.network(photo, height: 180, fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => const SizedBox()),
        Center(child: BusyChip(s.waiting(id))),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: Text(pos > 0 ? '#$pos' : '${s.waiting(id)}', key: ValueKey('$pos-${s.waiting(id)}'), textAlign: TextAlign.center, style: big),
        ),
        Text(
          pos > 0 ? 'Your position. About ${(pos - 1) * s.avgMin(id)} min left.' : 'people waiting, about ${s.waitMin(id)} min',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        FilledButton(
          onPressed: () => guard(context, () => pos > 0 ? Db.remove(id, s.uid) : Db.join(id, s.uid)),
          child: Text(pos > 0 ? 'Leave queue' : 'Join queue'),
        ),
        if (owner == null)
          TextButton(onPressed: () => guard(context, () => Db.claim(place, s.uid)), child: const Text('I manage this business')),
        if (owner == s.uid)
          OutlinedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessScreen(place))),
            child: const Text('Manage queue'),
          ),
      ]),
    );
  }
}
