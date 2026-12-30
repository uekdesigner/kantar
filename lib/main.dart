import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/app_data_provider.dart';
import 'screens/ticket_form_screen.dart';

void main() {
  runApp(const KantarFisiApp());
}

class KantarFisiApp extends StatelessWidget {
  const KantarFisiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppDataProvider(),
      child: MaterialApp(
        title: 'Kantar Fişi',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.brown,
        ),
        home: const TicketFormScreen(),
      ),
    );
  }
}
