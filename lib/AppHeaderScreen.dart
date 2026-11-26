import 'package:audit_tool/auth/login_screen.dart';
import 'package:audit_tool/auth/profile_screen.dart';
import 'package:audit_tool/auth/session.dart';
import 'package:audit_tool/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200, size.height / 200);
    Path p(List<List<double>> pts) {
      final path = Path()..moveTo(pts[0][0], pts[0][1]);
      for (final q in pts.skip(1)) {
        path.lineTo(q[0], q[1]);
      }
      return path..close();
    }

    canvas.drawPath(
      p([
        [100, 20],
        [150, 180],
        [115, 180],
        [100, 125],
        [75, 125],
        [85, 90],
        [100, 90],
        [100, 60],
        [50, 180],
        [15, 180],
      ]),
      Paint()..color = Colors.white,
    );
    canvas.drawPath(
      p([
        [68, 128],
        [92, 165],
        [148, 82],
        [128, 70],
        [89, 128],
        [78, 112],
      ]),
      Paint()..color = AppColors.red,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

class AppHeader extends StatelessWidget {
  const AppHeader({super.key});

  Future<void> _logout(BuildContext context) async {
    await SessionStore.clear();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isMaster = SessionStore.isMaster;

    return Container(
      color: AppColors.blue,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 10,
        16,
        12,
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24),
            ),
            child: CustomPaint(painter: LogoPainter()),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AUDIT TOOLS',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    letterSpacing: .5,
                  ),
                ),
                Text(
                  'Módulo de Verificación',
                  style: TextStyle(
                    color: Color(0xFFBFDBFE),
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // Perfil: solo si NO es auditor.master
          if (!isMaster)
            IconButton(
              tooltip: 'Mi perfil',
              icon: const Icon(
                Icons.account_circle_outlined,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ),
            ),

          // Cerrar sesión: para todos
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout, color: Colors.white, size: 20),
            onPressed: () => _logout(context),
          ),
        ],
      ),
    );
  }
}
