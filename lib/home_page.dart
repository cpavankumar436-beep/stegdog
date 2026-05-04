import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'theme.dart';
import 'widgets.dart';
import 'api.dart';
import 'analysis_page.dart';
import 'history_page.dart';
import 'auth_page.dart';
import 'apk_scan_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  Uint8List? _imageBytes;
  String? _imageName;
  final picker = ImagePicker();
  final _secret = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _username;
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
    _loadUser();
  }

  @override
  void dispose() { _fadeCtrl.dispose(); _secret.dispose(); super.dispose(); }

  Future<void> _loadUser() async {
    final u = await Api.getUsername();
    setState(() => _username = u);
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await picker.pickImage(source: source);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() { _imageBytes = bytes; _imageName = picked.name; });
    }
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 13)),
      backgroundColor: error ? const Color(0xFF2A0F1A) : const Color(0xFF12192B),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
  }

  Future<void> _upload(String endpoint) async {
    if (_imageBytes == null) { _toast('Please select an image first.', error: true); return; }
    setState(() => _loading = true);
    try {
      final img64 = base64Encode(_imageBytes!);
      final fname = _imageName ?? 'image.png';
      Map<String, dynamic> res;
      if (endpoint == 'encode') {
        res = await Api.encode(img64, _secret.text, filename: fname);
      } else {
        res = await Api.decode(img64, filename: fname);
      }
      if (res['status'] == 200) {
        final imgStr   = res['image'] as String;
        final analysis = res['analysis'] as Map<String, dynamic>;
        try { base64Decode(imgStr); } catch (_) { _toast('Invalid server response.', error: true); return; }
        _toast(endpoint == 'encode' ? 'Message encoded!' : 'Image decoded!');
        if (!mounted) return;
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => AnalysisPage(imgBase64: imgStr, analysis: analysis, operation: endpoint),
        ));
      } else {
        _toast('Server error: ${res['error'] ?? res['body']}', error: true);
      }
    } catch (e) {
      _toast('Cannot reach server. Error: $e', error: true);
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await Api.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AuthPage()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(children: [
        Positioned(top: -100, right: -80, child: orb(280, AppTheme.violet.withOpacity(0.10))),
        Positioned(bottom: 40, left: -70, child: orb(200, AppTheme.pink.withOpacity(0.07))),
        SafeArea(
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _buildHeader(),
                const SizedBox(height: 20),
                // ── APK Scanner shortcut banner ──
                _buildApkBanner(),
                const SizedBox(height: 20),
                _buildImageZone(),
                const SizedBox(height: 16),
                _buildPickRow(),
                const SizedBox(height: 20),
                _buildSecretField(),
                const SizedBox(height: 24),
                _buildActionRow(),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildHeader() => Row(children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_username != null ? 'Hey, $_username 👋' : 'StegDog',
          style: const TextStyle(fontSize: 13, color: AppTheme.textSec)),
      ShaderMask(
        shaderCallback: (r) => AppTheme.gradient.createShader(r),
        child: const Text('Hide Your Secrets',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3)),
      ),
    ])),
    // APK Scanner icon
    GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ApkScanPage())),
      child: Container(
        width: 42, height: 42,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFF00D4AA)]),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.android_rounded, size: 20, color: Colors.white),
      ),
    ),
    // History icon
    GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryPage())),
      child: Container(
        width: 42, height: 42,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.border)),
        child: const Icon(Icons.history_rounded, size: 18, color: AppTheme.textSec),
      ),
    ),
    // Logout
    GestureDetector(
      onTap: _logout,
      child: Container(
        width: 42, height: 42,
        decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.border)),
        child: const Icon(Icons.logout_rounded, size: 18, color: AppTheme.textSec),
      ),
    ),
  ]);

  // ── APK Scanner Banner ────────────────────────────────────────────────────
  Widget _buildApkBanner() => GestureDetector(
    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ApkScanPage())),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.violet.withOpacity(0.18), AppTheme.teal.withOpacity(0.12)],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.violet.withOpacity(0.3)),
      ),
      child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFF00D4AA)]),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.android_rounded, color: Colors.white, size: 22),
        ),
        const SizedBox(width: 14),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('APK Security Scanner', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textSec)),
          SizedBox(height: 3),
          Text('Scan APK files for threats, bugs & trash', style: TextStyle(fontSize: 11, color: AppTheme.textMut)),
        ])),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: AppTheme.violet.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
          child: const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: AppTheme.violet),
        ),
      ]),
    ),
  );

  Widget _buildImageZone() => GestureDetector(
    onTap: () => _pickImage(ImageSource.gallery),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
        color: _imageBytes != null ? Colors.transparent : AppTheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _imageBytes != null ? AppTheme.violet.withOpacity(0.5) : AppTheme.border,
          width: _imageBytes != null ? 1.5 : 1,
        ),
        boxShadow: _imageBytes != null ? [BoxShadow(color: AppTheme.violet.withOpacity(0.12), blurRadius: 30, spreadRadius: 2)] : [],
      ),
      child: _imageBytes == null
          ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                  gradient: AppTheme.gradient, shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: AppTheme.violet.withOpacity(0.3), blurRadius: 16)],
                ),
                child: const Icon(Icons.add_photo_alternate_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(height: 12),
              const Text('Tap to select an image', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSec)),
              const SizedBox(height: 4),
              const Text('JPG, PNG supported', style: TextStyle(fontSize: 12, color: AppTheme.textMut)),
            ])
          : Stack(fit: StackFit.expand, children: [
              ClipRRect(borderRadius: BorderRadius.circular(19), child: Image.memory(_imageBytes!, fit: BoxFit.cover)),
              Positioned(top: 10, right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: AppTheme.bg.withOpacity(0.8), borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.success.withOpacity(0.4))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 6, height: 6, decoration: const BoxDecoration(color: AppTheme.success, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    const Text('Ready', style: TextStyle(fontSize: 11, color: AppTheme.success, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
              if (_imageName != null)
                Positioned(bottom: 10, left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppTheme.bg.withOpacity(0.85), borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.border)),
                    child: Text(_imageName!.length > 20 ? '${_imageName!.substring(0,18)}…' : _imageName!,
                        style: const TextStyle(fontSize: 10, color: AppTheme.textMut, fontWeight: FontWeight.w500)),
                  ),
                ),
              Positioned(bottom: 10, right: 10,
                child: GestureDetector(
                  onTap: () => _pickImage(ImageSource.gallery),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: AppTheme.bg.withOpacity(0.8), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.border)),
                    child: const Icon(Icons.edit_rounded, size: 14, color: AppTheme.textSec),
                  ),
                ),
              ),
            ]),
    ),
  );

  Widget _buildPickRow() => Row(children: [
    Expanded(child: OutlineBtn(label: 'Gallery', icon: Icons.photo_library_outlined, onTap: () => _pickImage(ImageSource.gallery))),
    const SizedBox(width: 12),
    Expanded(child: OutlineBtn(label: 'Camera', icon: Icons.camera_alt_outlined, onTap: () => _pickImage(ImageSource.camera))),
  ]);

  Widget _buildSecretField() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('SECRET MESSAGE', style: TextStyle(fontSize: 10, color: AppTheme.textSec, letterSpacing: 2, fontWeight: FontWeight.w600)),
    const SizedBox(height: 8),
    SdInput(
      hint: 'Enter message to hide in image…',
      icon: Icons.lock_outline_rounded,
      controller: _secret,
      obscure: _obscure,
      suffix: GestureDetector(
        onTap: () => setState(() => _obscure = !_obscure),
        child: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: AppTheme.textSec),
      ),
    ),
  ]);

  Widget _buildActionRow() {
    if (_loading) {
      return Center(child: Column(children: [
        const SizedBox(width: 36, height: 36,
          child: CircularProgressIndicator(strokeWidth: 2.5, valueColor: AlwaysStoppedAnimation(AppTheme.violet))),
        const SizedBox(height: 12),
        const Text('Analyzing & processing…', style: TextStyle(fontSize: 13, color: AppTheme.textSec)),
      ]));
    }
    return Column(children: [
      GradientButton(label: 'Encode Message', icon: Icons.lock_rounded, onTap: () => _upload('encode'), gradient: AppTheme.gradient),
      const SizedBox(height: 12),
      GradientButton(label: 'Decode Image', icon: Icons.lock_open_rounded, onTap: () => _upload('decode'), gradient: AppTheme.gradientTeal),
      const SizedBox(height: 12),
      // APK Scanner button
      GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ApkScanPage())),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFF00D4AA)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: AppTheme.teal.withOpacity(0.25), blurRadius: 20, offset: const Offset(0,6))],
          ),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.android_rounded, color: Colors.white, size: 18),
            SizedBox(width: 10),
            Text('Scan APK File', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          ]),
        ),
      ),
    ]);
  }
}
