import 'package:flutter/widgets.dart';

import 'src/bridge/bridge.dart';
import 'src/palette.dart';

void main() {
  runApp(BantoApp(bridge: createBridge()));
}
