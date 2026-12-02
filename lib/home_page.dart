/* import 'package:audit_tool/api_connect_lala/coupon_change.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth/login_screen.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  void _logout() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // backgroundColor: s50,
        // Usamos directamente ValeScreen como cuerpo.
        // Como ValeScreen ya trae su propio diseño de cabecera impecable,
        // solo le inyectamos los accesos globales (perfil y salir) si es necesario,
        // o dejamos que muestre su AppHeader original sin duplicados.
        //body: const ValeScreen(),
        body: CuponsScreen(),
      ),
    );
  }
}
 */

import 'package:audit_tool/api_connect_lala/coupon_change.dart';
import 'package:audit_tool/auth/session.dart';
import 'package:audit_tool/test_lala/main_mockup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth/login_screen.dart';

// Importa aquí el archivo donde tienes ValeScreen.
// import 'vale_screen.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;

  void _logout() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = SessionStore.currentUsername.trim();

    final esAuditorMaster =
        username.toLowerCase() == SessionStore.masterUser.toLowerCase();

    print('Usuario actual: $username');
    print('Es auditor master: $esAuditorMaster');

    final screens = esAuditorMaster
        ? <Widget>[const ValeScreen()]
        : <Widget>[CuponsScreen()];

    final items = esAuditorMaster
        ? const [
            BottomNavigationBarItem(
              icon: Icon(Icons.card_giftcard),
              label: 'Vale',
            ),
          ]
        : const [
            BottomNavigationBarItem(
              icon: Icon(Icons.confirmation_number),
              label: 'Cupones',
            ),
          ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: screens[_selectedIndex],

        bottomNavigationBar: items.length >= 2
            ? BottomNavigationBar(
                currentIndex: _selectedIndex,
                onTap: (index) {
                  setState(() {
                    _selectedIndex = index;
                  });
                },
                type: BottomNavigationBarType.fixed,
                selectedItemColor: const Color(0xFFE30613),
                unselectedItemColor: Colors.grey,
                backgroundColor: Colors.white,
                elevation: 10,
                items: items,
              )
            : null,
      ),
    );
  }
}
