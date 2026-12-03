import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'api_client.dart';
import 'auth_layout.dart';
import 'home_page.dart';
import 'organization_login_page.dart';
import 'signup_page.dart';
import 'user/store_link_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiClient.instance.restoreSession();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ХаанаВэ?',
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
    initialRoute: '/',
    routes: {
      '/login': (context) => const LoginPage(),
      '/business': (context) => ApiClient.instance.authenticated
          ? const HomePage(initialPage: 7)
          : const LoginPage(destination: 7),
      '/orders': (context) => ApiClient.instance.authenticated
          ? const HomePage(initialPage: 6)
          : const LoginPage(destination: 6),
      '/': (context) => ApiClient.instance.authenticated
          ? const HomePage()
          : const LoginPage(),
    },
    onGenerateRoute: (settings) {
      final match = RegExp(r'^/organizations/(\d+)$')
          .firstMatch(settings.name ?? '');
      if (match == null) return null;
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => StoreLinkPage(id: int.parse(match.group(1)!)),
      );
    },
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.destination = 0});
  final int destination;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool hidePassword = true;
  bool submitting = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void showMessage(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> login() async {
    if (submitting || !_formKey.currentState!.validate()) return;
    setState(() => submitting = true);
    try {
      await ApiClient.instance.login(
        emailController.text,
        passwordController.text,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HomePage(initialPage: widget.destination),
        ),
      );
    } catch (error) {
      if (mounted) showMessage(error.toString());
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  Widget socialButton(String name, FaIconData icon, Color color) => Expanded(
    child: OutlinedButton(
      onPressed: () => showMessage('$name Login одоогоор холбогдоогүй'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        backgroundColor: const Color(0xFFF5F7FC),
        side: const BorderSide(color: Color(0xFFDDE3EF)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: FaIcon(icon, size: 25, color: color),
    ),
  );

  @override
  Widget build(BuildContext context) => AuthLayout(
    child: AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 55, color: Colors.indigo),
            const SizedBox(height: 20),
            const Text(
              'Welcome Back!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Хаана Вэ? платформд тавтай морил!',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 30),
            TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              style: const TextStyle(color: Color(0xFF1E293B)),
              decoration: authInputDecoration('Email', Icons.email_outlined),
              validator: (value) {
                if (value == null || value.trim().isEmpty)
                  return 'Email оруулна уу';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                    .hasMatch(value.trim())) {
                  return 'Email буруу байна';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: passwordController,
              obscureText: hidePassword,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => login(),
              style: const TextStyle(color: Color(0xFF1E293B)),
              decoration: authInputDecoration(
                'Password',
                Icons.lock_outline,
                suffix: IconButton(
                  tooltip: hidePassword ? 'Нууц үг харуулах' : 'Нууц үг нуух',
                  icon: Icon(
                    hidePassword ? Icons.visibility_off : Icons.visibility,
                    color: Colors.indigo,
                  ),
                  onPressed: () => setState(() => hidePassword = !hidePassword),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty)
                  return 'Password оруулна уу';
                if (value.length < 6) return 'Хамгийн багадаа 6 тэмдэгт';
                return null;
              },
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () =>
                    showMessage('Forgot Password одоогоор хийгдээгүй'),
                child: const Text('Forgot Password?'),
              ),
            ),
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: submitting ? null : login,
                icon: submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: const Text(
                  'LOGIN',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 25),
            const Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR CONTINUE WITH',
                    style: TextStyle(color: Colors.black54, fontSize: 11),
                  ),
                ),
                Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                socialButton('Google', FontAwesomeIcons.google, Colors.indigo),
                const SizedBox(width: 12),
                socialButton(
                  'Facebook',
                  FontAwesomeIcons.facebook,
                  const Color(0xFF1877F2),
                ),
                const SizedBox(width: 12),
                socialButton(
                  'Apple',
                  FontAwesomeIcons.apple,
                  const Color(0xFF1E293B),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  "Don't have an account?",
                  style: TextStyle(color: Colors.black54),
                ),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const SignUpPage()),
                  ),
                  child: const Text(
                    'Sign Up',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const OrganizationLoginPage(),
                  ),
                ),
                icon: const Icon(Icons.business_rounded),
                label: const Text(
                  'БАЙГУУЛЛАГААР НЭВТРЭХ',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.indigo,
                  minimumSize: const Size.fromHeight(52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  side: const BorderSide(color: Colors.indigo),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
