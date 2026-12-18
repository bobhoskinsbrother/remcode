import 'package:material_ui/material_ui.dart';

import 'adapter/composition.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await Composition.forDevice(namespace: 'remcode').app());
}
