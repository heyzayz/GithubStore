import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'pages/home_page.dart';
import 'services/app_state.dart';
import 'services/notification_service.dart';
import 'services/tray_service.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appState = AppState();
  runApp(
    ChangeNotifierProvider.value(
      value: appState,
      child: const GithubStoreApp(),
    ),
  );
  await NotificationService.instance.init();
  await TrayService.instance.init();
  appState.init();
}

class GithubStoreApp extends StatelessWidget {
  const GithubStoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GithubStore',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const HomePage(),
    );
  }
}
