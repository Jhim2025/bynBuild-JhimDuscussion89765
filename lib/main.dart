import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/join_screen.dart';

void main() {
  runApp(const JhimDiscussionApp());
}

class JhimDiscussionApp extends StatelessWidget {
  const JhimDiscussionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JhimDuscussion',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D6B)),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const JoinScreen(),
    );
  }
}
