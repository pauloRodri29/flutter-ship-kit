import 'dart:io';

import 'package:ship/ship.dart';

Future<void> main(List<String> args) async {
  exitCode = await ShipRunner().run(args);
}
