import 'package:flutter/material.dart';

import 'volley_home_page.dart';

/// Abre o módulo de vôlei (peladas, times, placar e rankings).
Future<void> openVolley(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const VolleyHomePage()));
