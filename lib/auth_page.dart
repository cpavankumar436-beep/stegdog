import 'package:flutter/material.dart';
import 'theme.dart';
import 'widgets.dart';
import 'api.dart';
import 'home_page.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({Key? key}) : super(key: key);
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> with SingleTickerProviderStateMixin {
  late TabController _tab;
  bool _loading = false;
  String? _error;

  // Login
  final _loginUser = TextEditingController();
  final _loginPass = TextEditingController();
  bool _loginObscure = true;

  // Register
  final _regUser  = TextEditingController();
  final _regEmail = TextEditingController();
  final _regPass  = TextEditingController();
  bool _regObscure = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _tab.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _go(Widget page) {
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => page));
  }

  Future<void> _login() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await Api.login(_loginUser.text.trim(), _loginPass.text);
      if (res['status'] == 200) {
        await Api.setToken(res['body']['token']);
        await Api.setUsername(res['body']['username']);
        _go(const HomePage());
      } else {
        setState(() => _error = res['body']['error'] ?? 'Login failed');
      }
    } catch (e) {
      setState(() => _error = 'Cannot reach server. Is it running?');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await Api.register(
          _regUser.text.trim(), _regEmail.text.trim(), _regPass.text);
      if (res['status'] == 201) {
        setState(() => _error = null);
        _tab.animateTo(0);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account created! Please log in.'),
            backgroundColor: AppTheme.success,
          ),
        );
      } else {
        setState(() => _error = res['body']['error'] ?? 'Registration failed');
      }
    } catch (e) {
      setState(() => _error = 'Cannot reach server. Is it running?');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        Positioned(top: -120, right: -80,
            child: orb(300, AppTheme.violet.withOpacity(0.12))),
        Positioned(bottom: -60, left: -60,
            child: orb(220, AppTheme.pink.withOpacity(0.09))),

        SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                _buildLogo(),
                const SizedBox(height: 40),
                _buildTabBar(),
                const SizedBox(height: 28),
                if (_error != null) _buildError(),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _tab.index == 0
                      ? _buildLoginForm()
                      : _buildRegisterForm(),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildLogo() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    ShaderMask(
      shaderCallback: (r) => AppTheme.gradient.createShader(r),
      child: const Text('StegDog',
          style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900,
              color: Colors.white, letterSpacing: -1)),
    ),
    const SizedBox(height: 4),
    const Text('Hide secrets inside images.',
        style: TextStyle(fontSize: 14, color: AppTheme.textSec)),
  ]);

  Widget _buildTabBar() => Container(
    decoration: BoxDecoration(
      color: AppTheme.card,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppTheme.border),
    ),
    padding: const EdgeInsets.all(4),
    child: TabBar(
      controller: _tab,
      indicator: BoxDecoration(
        gradient: AppTheme.gradient,
        borderRadius: BorderRadius.circular(10),
      ),
      dividerColor: Colors.transparent,
      labelColor: Colors.white,
      unselectedLabelColor: AppTheme.textSec,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      tabs: const [Tab(text: 'Sign In'), Tab(text: 'Create Account')],
    ),
  );

  Widget _buildError() => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppTheme.error.withOpacity(0.1),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppTheme.error.withOpacity(0.3)),
    ),
    child: Row(children: [
      const Icon(Icons.error_outline_rounded, size: 16, color: AppTheme.error),
      const SizedBox(width: 8),
      Expanded(child: Text(_error!,
          style: const TextStyle(color: AppTheme.error, fontSize: 13))),
    ]),
  );

  Widget _buildLoginForm() => Column(key: const ValueKey('login'), children: [
    SdInput(hint: 'Username', icon: Icons.person_outline_rounded,
        controller: _loginUser),
    const SizedBox(height: 14),
    SdInput(
      hint: 'Password',
      icon: Icons.lock_outline_rounded,
      controller: _loginPass,
      obscure: _loginObscure,
      suffix: GestureDetector(
        onTap: () => setState(() => _loginObscure = !_loginObscure),
        child: Icon(_loginObscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18, color: AppTheme.textSec),
      ),
    ),
    const SizedBox(height: 24),
    GradientButton(
      label: 'Sign In',
      icon: Icons.login_rounded,
      onTap: _login,
      loading: _loading,
    ),
  ]);

  Widget _buildRegisterForm() => Column(key: const ValueKey('register'), children: [
    SdInput(hint: 'Username', icon: Icons.person_outline_rounded,
        controller: _regUser),
    const SizedBox(height: 14),
    SdInput(hint: 'Email address', icon: Icons.email_outlined,
        controller: _regEmail, keyboardType: TextInputType.emailAddress),
    const SizedBox(height: 14),
    SdInput(
      hint: 'Password',
      icon: Icons.lock_outline_rounded,
      controller: _regPass,
      obscure: _regObscure,
      suffix: GestureDetector(
        onTap: () => setState(() => _regObscure = !_regObscure),
        child: Icon(_regObscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18, color: AppTheme.textSec),
      ),
    ),
    const SizedBox(height: 24),
    GradientButton(
      label: 'Create Account',
      icon: Icons.person_add_alt_1_rounded,
      onTap: _register,
      loading: _loading,
    ),
  ]);
}
