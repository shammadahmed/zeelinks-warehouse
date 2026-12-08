import 'package:material_ui/material_ui.dart';

import 'data/api.dart';
import 'ui/common.dart';
import 'ui/dashboard.dart';
import 'ui/login.dart';

final _generation = ValueNotifier<int>(0);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (details) => Material(
    color: background,
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'We couldn’t display the warehouse',
              style: TextStyle(fontSize: 22, color: ink),
            ),
            const SizedBox(height: 16),
            const Text(
              'Reload the app to try again.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _generation.value++,
              child: const Text('Reload app'),
            ),
          ],
        ),
      ),
    ),
  );
  runApp(
    ValueListenableBuilder<int>(
      valueListenable: _generation,
      builder: (_, generation, _) => WarehouseApp(key: ValueKey(generation)),
    ),
  );
}

class WarehouseApp extends StatefulWidget {
  const WarehouseApp({this.api, super.key});
  final WarehouseApi? api;
  @override
  State<WarehouseApp> createState() => _WarehouseAppState();
}

class _WarehouseAppState extends State<WarehouseApp> {
  late final WarehouseApi api = widget.api ?? WarehouseApi();
  final navigator = GlobalKey<NavigatorState>();
  @override
  void dispose() {
    if (widget.api == null) api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Zee Links Warehouse',
    debugShowCheckedModeBanner: false,
    theme: warehouseTheme(),
    navigatorKey: navigator,
    home: AuthGate(api: api, navigator: navigator),
  );
}

class AuthGate extends StatefulWidget {
  const AuthGate({required this.api, required this.navigator, super.key});
  final WarehouseApi api;
  final GlobalKey<NavigatorState> navigator;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool checking = true;
  ApiError? error;
  String? previousUser;
  @override
  void initState() {
    super.initState();
    previousUser = widget.api.username;
    widget.api.addListener(changed);
    restore();
  }

  @override
  void dispose() {
    widget.api.removeListener(changed);
    super.dispose();
  }

  void changed() {
    if (!mounted) return;
    if (previousUser != null && widget.api.username == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.navigator.currentState?.popUntil((route) => route.isFirst);
        }
      });
    }
    previousUser = widget.api.username;
    setState(() {});
  }

  Future<void> restore() async {
    setState(() {
      checking = true;
      error = null;
    });
    try {
      await widget.api.restore();
    } catch (failure) {
      if (mounted) setState(() => error = displayError(failure));
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (checking) {
      return const Scaffold(
        body: Center(child: Busy(label: 'Checking session…')),
      );
    }
    if (error != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Brand(),
                    const SizedBox(height: 24),
                    ErrorNotice(error),
                    OutlinedButton(
                      onPressed: restore,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (widget.api.username == null) {
      return LoginScreen(api: widget.api, notice: widget.api.sessionError);
    }
    return Dashboard(key: ValueKey(widget.api.username), api: widget.api);
  }
}
