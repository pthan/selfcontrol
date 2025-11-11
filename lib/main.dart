import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:selfcontrol/screen/ImportExportScreen.dart';
import 'package:selfcontrol/screen/TodoScreen.dart';
import 'package:selfcontrol/screen/todotaskscreen.dart';
import 'package:selfcontrol/screen/TodosListScreen.dart';
import 'package:selfcontrol/screen/dashboard_screen.dart';
import 'package:selfcontrol/screen/TodayWorkingScreen.dart';
import 'package:selfcontrol/screen/GateScreen.dart';
import 'package:selfcontrol/screen/goaldetailscreen.dart';
import 'package:selfcontrol/screen/goalscreen.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:selfcontrol/service/notificationservice.dart';
 


void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  try {
    final name = tz.local.name; // may be non-IANA on some devices
    try {
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      // Fallback to UTC if device name is not resolvable (e.g., GMT+05:30)
      tz.setLocalLocation(tz.getLocation('UTC'));
    }
  } catch (_) {}
  try {
    await NotificationService.instance.init();
  } catch (_) {
    // Ignore notification init errors at startup to avoid blocking app launch
  }
  runApp(const ProviderScope(child: App()));
}


class App extends ConsumerWidget {
  const App({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Request notification permission shortly after the first frame
    // to avoid blocking splash while still asking at startup.
    // This runs once per app launch.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.ensureNotificationsEnabled();
    });
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const GateScreen()),
        GoRoute(path: '/home', builder: (_, __) => const DashboardScreen()),
        GoRoute(path: '/goals', builder: (_, __) => const GoalsScreen()),
        GoRoute(path: '/goal/:id', builder: (ctx, st) => GoalDetailScreen(goalId: int.parse(st.pathParameters['id']!))),
        GoRoute(path: '/todos', builder: (_, __) =>  TodoScreen()),
        GoRoute(path: '/todosList', builder: (_, __) =>  const TodosListScreen()),
        GoRoute(path: '/todoTasks', builder: (_, __) =>  const TodoTaskScreen()),
        GoRoute(path: '/importExport', builder: (_, __) =>  ImportExportScreen()),
        GoRoute(path: '/todayWorking', builder: (_, __) => const TodayWorkingScreen()),
      ],
    );
    return MaterialApp.router(
      title: 'My Control',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: _buildBrandTheme(Brightness.light),
      darkTheme: _buildBrandTheme(Brightness.dark),
      themeMode: ThemeMode.system,
    );
  }
}

ThemeData _buildBrandTheme(Brightness brightness) {
  const brandSeed = Color(0xFF7ED321); // trophy green
  // Start from seed palette, then force primary to match the icon background.
  final baseCs = ColorScheme.fromSeed(seedColor: brandSeed, brightness: brightness);
  final cs = baseCs.copyWith(
    primary: brandSeed,
    onPrimary: Colors.white,
  );
  final radius = BorderRadius.circular(12);
  final outline = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: cs.outlineVariant),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: cs.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      color: cs.surface,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.surfaceVariant.withOpacity(0.4),
      border: outline,
      enabledBorder: outline,
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: cs.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      labelStyle: TextStyle(color: cs.onSurfaceVariant),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: radius),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: radius),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: cs.primary,
        side: BorderSide(color: cs.primary),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: cs.primary),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((_) => cs.primary),
      checkColor: WidgetStateProperty.resolveWith((_) => cs.onPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: cs.primary),
    tabBarTheme: TabBarThemeData(
      indicatorColor: cs.primary,
      labelColor: cs.primary,
      unselectedLabelColor: cs.onSurfaceVariant,
    ),
    chipTheme: ChipThemeData(
      color: WidgetStatePropertyAll(cs.surfaceVariant.withOpacity(0.6)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: TextStyle(color: cs.onSurface),
    ),
    listTileTheme: ListTileThemeData(iconColor: cs.onSurfaceVariant),
    dividerColor: cs.outlineVariant,
  );
}
