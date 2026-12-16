import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/home_page.dart';
import 'state/providers.dart';

void main() {
  runApp(const ProviderScope(child: SeatingPlannerApp()));
}

class SeatingPlannerApp extends ConsumerWidget {
  const SeatingPlannerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final dark = ref.watch(
      settingsControllerProvider.select((c) => c.displaySettings.darkMode),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: strings.appTitle,
      // The light theme stays the app's default look; only dark is added.
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6750A4),
          brightness: Brightness.dark,
        ),
      ),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const HomePage(),
    );
  }
}
