import 'package:flutter/material.dart';

import 'api_client.dart';
import 'auth_layout.dart';
import 'home_page.dart';

class OrganizationLoginPage extends StatefulWidget {
  const OrganizationLoginPage({super.key});

  @override
  State<OrganizationLoginPage> createState() => _OrganizationLoginPageState();
}

class _OrganizationLoginPageState extends State<OrganizationLoginPage> {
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

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.indigo),
    );
  }

  Future<void> login() async {
    if (submitting || !_formKey.currentState!.validate()) return;
    setState(() => submitting = true);
    try {
      await ApiClient.instance.login(
        emailController.text,
        passwordController.text,
        organization: true,
      );
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomePage(initialPage: 7)),
        (_) => false,
      );
    } catch (error) {
      if (mounted) showMessage(error.toString());
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      child: Form(
        key: _formKey,

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: [
            // БАЙГУУЛЛАГЫН ICON
            const Icon(Icons.business_rounded, size: 55, color: Colors.indigo),

            const SizedBox(height: 20),

            // TITLE
            const Text(
              'Байгууллагын нэвтрэх',
              textAlign: TextAlign.center,

              style: TextStyle(
                fontSize: 27,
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

            // EMAIL
            TextFormField(
              controller: emailController,

              keyboardType: TextInputType.emailAddress,

              decoration: authInputDecoration(
                'Байгууллагын имэйл / хэрэглэгчийн нэр',
                Icons.email_outlined,
              ),

              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Имэйл эсвэл хэрэглэгчийн нэрээ оруулна уу';
                }

                return null;
              },
            ),

            const SizedBox(height: 20),

            // PASSWORD
            TextFormField(
              controller: passwordController,

              obscureText: hidePassword,

              decoration: authInputDecoration(
                'Нууц үг',
                Icons.lock_outline,

                suffix: IconButton(
                  icon: Icon(
                    hidePassword ? Icons.visibility_off : Icons.visibility,
                    color: Colors.indigo,
                  ),

                  onPressed: () {
                    setState(() {
                      hidePassword = !hidePassword;
                    });
                  },
                ),
              ),

              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Нууц үгээ оруулна уу';
                }

                if (value.length < 6) {
                  return 'Хамгийн багадаа 6 тэмдэгт';
                }

                return null;
              },
            ),

            const SizedBox(height: 15),

            Align(
              alignment: Alignment.centerRight,

              child: TextButton(
                onPressed: () {
                  showMessage(
                    'Нууц үг сэргээх үйлдэл '
                    'одоогоор холбогдоогүй.',
                  );
                },

                child: const Text('Нууц үг мартсан уу?'),
              ),
            ),

            const SizedBox(height: 15),

            // LOGIN BUTTON
            SizedBox(
              width: double.infinity,
              height: 52,

              child: ElevatedButton.icon(
                onPressed: submitting ? null : login,

                icon: const Icon(Icons.login),

                label: const Text(
                  'БАЙГУУЛЛАГААР НЭВТРЭХ',
                  style: TextStyle(fontWeight: FontWeight.bold),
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

            const Divider(),

            const SizedBox(height: 15),

            const Text('Танай байгууллага бүртгэлгүй юу?'),

            const SizedBox(height: 10),

            // REGISTER BUTTON
            OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/business'),

              icon: const Icon(Icons.add_business),

              label: const Text('Байгууллага бүртгүүлэх'),
            ),

            const SizedBox(height: 15),

            // BACK BUTTON
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
              },

              icon: const Icon(Icons.arrow_back),

              label: const Text('Хэрэглэгчийн Login руу буцах'),
            ),
          ],
        ),
      ),
    );
  }
}
