import 'package:flutter/material.dart';
import 'theme.dart';
import 'api.dart';
import 'auth_page.dart';
import 'home_page.dart';

void main() => runApp(const StegDogApp());

class StegDogApp extends StatelessWidget {
  const StegDogApp({Key? key}) : super(key: key);

  Future<Widget> _resolveStartPage() async {
    final token = await Api.getToken();
    if (token != null) return const HomePage();
    return const AuthPage();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StegDog',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: FutureBuilder<Widget>(
        future: _resolveStartPage(),
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation(AppTheme.violet))),
            );
          }
          return snap.data!;
        },
      ),
    );
  }
}
