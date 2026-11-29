import 'package:flutter/widgets.dart';

import 'app.dart';
import 'bootstrap.dart';
import 'data/repository.dart';
import 'data/store_factory.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await bootstrapPlatform();
    final repo = HopeRepository(createStore());
    await repo.init();
    final controller = AppController(repo: repo);
    await controller.bootstrap();
    runApp(HopeApp(controller: controller));
  } catch (error) {
    runApp(HopeErrorApp(message: '$error'));
  }
}
