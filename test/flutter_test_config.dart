import 'dart:async';

import 'package:gymflow/ui/features/running/route_map.dart';

/// Vale para todos os testes: o mapa não baixa as ruas do OpenStreetMap
/// (os testes não têm rede).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  mapTilesEnabled = false;
  await testMain();
}
