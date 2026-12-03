import 'package:flutter/material.dart';

/// Shared background and form panel for user and organization sign-in.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF07162F),
    body: Stack(
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF07162F),
                  Color(0xFF174477),
                  Color(0xFF090F24),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Stack(
                    children: [
                      Transform.translate(
                        offset: const Offset(9, 11),
                        child: const Text(
                          'Хаана Вэ?',
                          style: TextStyle(
                            fontSize: 110,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                            color: Color(0xFF020817),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(4, 5),
                        child: const Text(
                          'Хаана Вэ?',
                          style: TextStyle(
                            fontSize: 110,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                            color: Color(0xFF2675BC),
                          ),
                        ),
                      ),
                      const Text(
                        'Хаана Вэ?',
                        style: TextStyle(
                          fontSize: 110,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: Color(0xFFD9EEFF),
                          shadows: [
                            Shadow(
                              color: Colors.lightBlueAccent,
                              blurRadius: 35,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 30,
                      ),
                    ],
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

InputDecoration authInputDecoration(
  String label,
  IconData icon, {
  Widget? suffix,
}) => InputDecoration(
  labelText: label,
  labelStyle: const TextStyle(color: Color(0xFF475569)),
  prefixIcon: Icon(icon, color: Colors.indigo),
  suffixIcon: suffix,
  filled: true,
  fillColor: const Color(0xFFF5F7FC),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Color(0xFFDDE3EF)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Colors.indigo, width: 2),
  ),
);
