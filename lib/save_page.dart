import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'theme.dart';
import 'widgets.dart';

class SavePage extends StatefulWidget {
  final String imgbyte;
  const SavePage({Key? key, required this.imgbyte}) : super(key: key);
  @override
  State<SavePage> createState() => _SavePageState();
}

class _SavePageState extends State<SavePage> with SingleTickerProviderStateMixin {
  bool _saved = false;
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 500));
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _ctrl.forward();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _save(Uint8List bytes) async {
    try {
      if (kIsWeb) {
        final blob = html.Blob([bytes], 'image/png');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)
          ..setAttribute('download', 'StegDog_${DateTime.now().millisecondsSinceEpoch}.png')
          ..click();
        html.Url.revokeObjectUrl(url);
      } else {
        final result = await ImageGallerySaverPlus.saveImage(
            bytes, quality: 100,
            name: 'StegDog_${DateTime.now().millisecondsSinceEpoch}');
        if (result['isSuccess'] != true) {
          _snack('Save failed: ${result["errorMessage"]}', error: true); return;
        }
      }
      setState(() => _saved = true);
      _snack(kIsWeb ? 'Image downloaded!' : 'Saved to gallery!');
    } catch (e) {
      _snack('Error: $e', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFF2A0F1A) : const Color(0xFF12192B),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
  }

  @override
  Widget build(BuildContext context) {
    late final Uint8List bytes;
    try {
      bytes = const Base64Codec().decode(widget.imgbyte);
    } catch (e) {
      return Scaffold(
        backgroundColor: AppTheme.bg,
        body: Center(child: Text('Decode error: $e',
            style: const TextStyle(color: AppTheme.error))),
      );
    }
    final sizeKB = bytes.lengthInBytes ~/ 1024;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(children: [
        Positioned(top: -80, right: -60,
            child: orb(220, AppTheme.violet.withOpacity(0.09))),
        SafeArea(
          child: FadeTransition(
            opacity: _anim,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _buildHeader(context),
                const SizedBox(height: 24),
                _buildImageCard(bytes),
                const SizedBox(height: 14),
                _buildMeta(sizeKB),
                const SizedBox(height: 24),
                _buildSaveBtn(bytes),
                const SizedBox(height: 12),
                _buildBackBtn(context),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildHeader(BuildContext context) => Row(children: [
    GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Icon(Icons.arrow_back_ios_new_rounded,
            size: 15, color: AppTheme.textSec),
      ),
    ),
    const SizedBox(width: 16),
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ShaderMask(
        shaderCallback: (r) => AppTheme.gradient.createShader(r),
        child: const Text('Result',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800,
                color: Colors.white)),
      ),
      const Text('Your processed image',
          style: TextStyle(fontSize: 12, color: AppTheme.textSec)),
    ]),
  ]);

  Widget _buildImageCard(Uint8List bytes) => Expanded(
    child: Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.violet.withOpacity(0.3), width: 1.5),
        boxShadow: [BoxShadow(
            color: AppTheme.violet.withOpacity(0.12),
            blurRadius: 40, spreadRadius: 4)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Image.memory(bytes, fit: BoxFit.contain),
      ),
    ),
  );

  Widget _buildMeta(int sizeKB) => Row(children: [
    _chip(Icons.image_rounded, '$sizeKB KB', AppTheme.textSec),
    const SizedBox(width: 8),
    _chip(Icons.check_circle_rounded, 'Ready to save', AppTheme.success),
  ]);

  Widget _chip(IconData icon, String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withOpacity(0.25)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: color),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 11,
          fontWeight: FontWeight.w600, color: color)),
    ]),
  );

  Widget _buildSaveBtn(Uint8List bytes) => GestureDetector(
    onTap: _saved ? null : () => _save(bytes),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        gradient: _saved ? null : AppTheme.gradient,
        color: _saved ? AppTheme.success.withOpacity(0.12) : null,
        borderRadius: BorderRadius.circular(16),
        border: _saved ? Border.all(color: AppTheme.success.withOpacity(0.4)) : null,
        boxShadow: _saved ? [] : [BoxShadow(
            color: AppTheme.violet.withOpacity(0.3),
            blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(
          _saved ? Icons.check_circle_rounded
              : kIsWeb ? Icons.download_rounded : Icons.save_rounded,
          color: _saved ? AppTheme.success : Colors.white, size: 20,
        ),
        const SizedBox(width: 10),
        Text(
          _saved ? 'Saved!'
              : kIsWeb ? 'Download Image' : 'Save to Gallery',
          style: TextStyle(
            fontSize: 15, fontWeight: FontWeight.w700,
            color: _saved ? AppTheme.success : Colors.white,
          ),
        ),
      ]),
    ),
  );

  Widget _buildBackBtn(BuildContext context) => GestureDetector(
    onTap: () => Navigator.pop(context),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 17),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: const Text('Process Another Image',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
              color: AppTheme.textSec)),
    ),
  );
}
