import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/v3_home_data.dart' show v3FilteredSubscriptionsProvider;
import '../time_bought.dart';
import 'time_bought_words.dart';

/// Every bill on this phone that buys time, the most costly first (`V3.7j`).
/// Private bills count only on their owner's phone, where they live.
final v3TimeBoughtProvider = Provider<TimeBought>(
  (ref) => timeBoughtFromRows(ref.watch(v3FilteredSubscriptionsProvider)),
);
