import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'theme.dart';
import 'widgets.dart';
import 'api.dart';

class ApkScanPage extends StatefulWidget {
  const ApkScanPage({Key? key}) : super(key: key);
  @override
  State<ApkScanPage> createState() => _ApkScanPageState();
}

class _ApkScanPageState extends State<ApkScanPage> with TickerProviderStateMixin {
  Uint8List? _apkBytes;
  String? _apkName;
  bool _loading = false;
  Map<String, dynamic>? _result;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _pulseAnim = CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() { _pulseCtrl.dispose(); super.dispose(); }

  // ── File picker ───────────────────────────────────────────────────────────
  Future<void> _pickApk() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['apk'],
        withData: true,
      );
      if (result != null && result.files.single.bytes != null) {
        setState(() {
          _apkBytes = result.files.single.bytes!;
          _apkName  = result.files.single.name;
          _result   = null;
        });
      }
    } catch (e) {
      _toast('Could not pick file: $e', error: true);
    }
  }

  // ── Scan ──────────────────────────────────────────────────────────────────
  Future<void> _scan() async {
    if (_apkBytes == null) { _toast('Please select an APK first.', error: true); return; }
    setState(() { _loading = true; _result = null; });
    try {
      final apk64 = base64Encode(_apkBytes!);
      final res   = await Api.scanApk(apk64, filename: _apkName ?? 'app.apk');
      if (res.containsKey('error')) {
        _toast('Scan failed: ${res['error']}', error: true);
      } else {
        setState(() => _result = res);
      }
    } catch (e) {
      _toast('Cannot reach server: $e', error: true);
    } finally {
      setState(() => _loading = false);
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

  // ── Share report ──────────────────────────────────────────────────────────
  Future<void> _share() async {
    if (_result == null) return;
    final threats = List<String>.from(_result!['threats'] ?? []);
    final bugs    = List<String>.from(_result!['bugs']    ?? []);
    final trash   = List<String>.from(_result!['trash']   ?? []);
    final score   = (_result!['anomaly_score'] as num?)?.toDouble() ?? 0.0;
    final info    = Map<String, dynamic>.from(_result!['apk_info'] ?? {});
    final label   = score > 0.6 ? 'HIGH RISK' : score > 0.3 ? 'MODERATE' : 'CLEAN';
    final buf = StringBuffer();
    buf.writeln('StegDog — APK Security Scan Report');
    buf.writeln('File     : ${_result!['filename'] ?? _apkName}');
    buf.writeln('Size     : ${_result!['file_size_kb']} KB');
    buf.writeln('SHA-256  : ${_result!['sha256'] ?? '-'}');
    buf.writeln('Entropy  : ${_result!['entropy']} / 8.0');
    buf.writeln('Risk     : $label (${(score*100).round()}%)');
    buf.writeln('Package  : ${info['package_name'] ?? 'Unknown'}');
    buf.writeln('DEX files: ${info['dex_count'] ?? '-'}');
    buf.writeln('Perms    : ${info['total_permissions'] ?? 0}');
    if (threats.isNotEmpty) { buf.writeln('\nThreats (${threats.length})'); for (final t in threats) buf.writeln('  • $t'); }
    if (bugs.isNotEmpty)    { buf.writeln('\nBugs (${bugs.length})');       for (final b in bugs)    buf.writeln('  • $b'); }
    if (trash.isNotEmpty)   { buf.writeln('\nTrash (${trash.length})');     for (final t in trash)   buf.writeln('  • $t'); }
    if (threats.isEmpty && bugs.isEmpty && trash.isEmpty) buf.writeln('\nNo issues detected.');
    buf.writeln('\nShared from StegDog APK Scanner');
    await Share.share(buf.toString(), subject: 'APK Scan Report — ${_apkName ?? 'app.apk'}');
  }

  // ── PDF ───────────────────────────────────────────────────────────────────
  Future<void> _downloadPdf() async {
    if (_result == null) return;
    _toast('Generating PDF…');
    try {
      final threats  = List<String>.from(_result!['threats'] ?? []);
      final bugs     = List<String>.from(_result!['bugs']    ?? []);
      final trash    = List<String>.from(_result!['trash']   ?? []);
      final score    = (_result!['anomaly_score'] as num?)?.toDouble() ?? 0.0;
      final info     = Map<String, dynamic>.from(_result!['apk_info'] ?? {});
      final dpList   = List<dynamic>.from(_result!['dangerous_permissions'] ?? []);
      final label    = score > 0.6 ? 'HIGH RISK' : score > 0.3 ? 'MODERATE' : 'CLEAN';
      final riskHex  = score > 0.6 ? PdfColors.red700 : score > 0.3 ? PdfColors.orange700 : PdfColors.green700;
      final pct      = (score * 100).round();

      final pdf = pw.Document();
      pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.deepPurple300))),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('StegDog', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.deepPurple700)),
            pw.Text('APK Security Scan Report', style: const pw.TextStyle(fontSize: 11, color: PdfColors.blueGrey600)),
          ]),
        ),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColors.blueGrey200))),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('Generated by StegDog', style: const pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey400)),
            pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey400)),
          ]),
        ),
        build: (ctx) => [
          pw.Text('APK Security Scan Report', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.deepPurple900)),
          pw.SizedBox(height: 4),
          pw.Text('File: ${_result!['filename'] ?? _apkName}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.blueGrey500)),
          pw.SizedBox(height: 16),

          // Risk card
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: riskHex == PdfColors.green700 ? PdfColors.green50 : riskHex == PdfColors.orange700 ? PdfColors.orange50 : PdfColors.red50,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
              border: pw.Border.all(color: riskHex, width: 1.2),
            ),
            child: pw.Row(children: [
              pw.Container(width: 52, height: 52,
                decoration: pw.BoxDecoration(color: riskHex == PdfColors.green700 ? PdfColors.green100 : riskHex == PdfColors.orange700 ? PdfColors.orange100 : PdfColors.red100, shape: pw.BoxShape.circle),
                child: pw.Center(child: pw.Text('$pct%', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: riskHex))),
              ),
              pw.SizedBox(width: 14),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(label, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: riskHex)),
                pw.Text('${threats.length} threats · ${bugs.length} bugs · ${trash.length} trash', style: const pw.TextStyle(fontSize: 10, color: PdfColors.blueGrey600)),
              ]),
            ]),
          ),
          pw.SizedBox(height: 14),

          // APK Info table
          _pdfTable('APK Information', [
            ['Filename',    _result!['filename'] ?? '-'],
            ['Size',        '${_result!['file_size_kb']} KB (${_result!['file_size_mb']} MB)'],
            ['SHA-256',     (_result!['sha256'] ?? '-').toString().substring(0,32) + '…'],
            ['MD5',         _result!['md5'] ?? '-'],
            ['Entropy',     '${_result!['entropy']} / 8.0'],
            ['Package',     info['package_name'] ?? 'Unknown'],
            ['DEX files',   '${info['dex_count'] ?? '-'}'],
            ['Permissions', '${info['total_permissions'] ?? 0} total'],
            ['Native libs', '${info['native_lib_count'] ?? 0}'],
            ['Assets',      '${info['asset_count'] ?? 0}'],
            ['Files in APK','${info['file_count'] ?? 0}'],
            ['Uncompressed','${info['uncompressed_size_mb'] ?? 0} MB'],
          ]),
          pw.SizedBox(height: 14),

          if (threats.isNotEmpty) ...[
            _pdfSectionHeader('Threats (${threats.length})', PdfColors.red700),
            ..._pdfIssues(threats, PdfColors.red700),
            pw.SizedBox(height: 10),
          ],
          if (bugs.isNotEmpty) ...[
            _pdfSectionHeader('Bugs (${bugs.length})', PdfColors.orange700),
            ..._pdfIssues(bugs, PdfColors.orange700),
            pw.SizedBox(height: 10),
          ],
          if (trash.isNotEmpty) ...[
            _pdfSectionHeader('Trash / Artifacts (${trash.length})', PdfColors.amber700),
            ..._pdfIssues(trash, PdfColors.amber700),
            pw.SizedBox(height: 10),
          ],

          if (dpList.isNotEmpty) ...[
            _pdfSectionHeader('Dangerous Permissions (${dpList.length})', PdfColors.deepPurple700),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.blueGrey200, width: 0.5),
              columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FixedColumnWidth(60), 2: const pw.FlexColumnWidth(4)},
              children: [
                pw.TableRow(children: [
                  _pdfCell('Permission', bold: true, fill: PdfColors.deepPurple50),
                  _pdfCell('Level', bold: true, fill: PdfColors.deepPurple50),
                  _pdfCell('Description', bold: true, fill: PdfColors.deepPurple50),
                ]),
                ...dpList.map((p) => pw.TableRow(children: [
                  _pdfCell(p['permission'].toString().replaceAll('android.permission.',''), size: 7),
                  _pdfCell(p['level'] ?? '-', size: 7, color: p['level']=='CRITICAL' ? PdfColors.red700 : p['level']=='HIGH' ? PdfColors.orange700 : PdfColors.blueGrey600),
                  _pdfCell(p['description'] ?? '-', size: 7),
                ])),
              ],
            ),
          ],
        ],
      ));

      final bytes = await pdf.save();
      await Printing.sharePdf(bytes: bytes, filename: 'apk_scan_${DateTime.now().millisecondsSinceEpoch}.pdf');
    } catch (e) {
      _toast('PDF error: $e', error: true);
    }
  }

  pw.Widget _pdfSectionHeader(String title, PdfColor color) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Text(title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: color)),
  );

  List<pw.Widget> _pdfIssues(List<String> items, PdfColor color) => items.map((msg) {
    final parts = msg.split(':');
    final code   = parts[0];
    final detail = parts.length > 1 ? parts.sublist(1).join(':').trim() : msg;
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 5),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: color, width: 0.7), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5))),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(code, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: color)),
        pw.SizedBox(height: 3),
        pw.Text(detail, style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey700)),
      ]),
    );
  }).toList();

  pw.Widget _pdfTable(String title, List<List<String>> rows) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Container(width: double.infinity, padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: PdfColors.deepPurple50,
        child: pw.Text(title, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.deepPurple700))),
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.blueGrey200, width: 0.5),
        columnWidths: {0: const pw.FixedColumnWidth(110), 1: const pw.FlexColumnWidth()},
        children: rows.map((row) => pw.TableRow(children: [
          _pdfCell(row[0], bold: true, fill: PdfColors.blueGrey50, size: 9),
          _pdfCell(row[1], size: 9),
        ])).toList(),
      ),
    ],
  );

  pw.Widget _pdfCell(String text, {bool bold=false, PdfColor? fill, double size=9, PdfColor? color}) => pw.Container(
    color: fill,
    padding: const pw.EdgeInsets.all(5),
    child: pw.Text(text, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color ?? PdfColors.blueGrey800)),
  );

  // ── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(children: [
        Positioned(top: -80, right: -60, child: orb(220, AppTheme.violet.withOpacity(0.09))),
        Positioned(bottom: 60, left: -60, child: orb(180, AppTheme.teal.withOpacity(0.06))),
        SafeArea(
          child: Column(children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Column(children: [
                  _buildPickZone(),
                  const SizedBox(height: 16),
                  _buildScanBtn(),
                  if (_loading) ...[const SizedBox(height: 28), _buildLoader()],
                  if (_result != null) ...[const SizedBox(height: 20), _buildResults()],
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _buildHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
    child: Row(children: [
      GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.border)),
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15, color: AppTheme.textSec),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ShaderMask(
            shaderCallback: (r) => AppTheme.gradient.createShader(r),
            child: const Text('APK Scanner', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
          const Text('Scan APK for threats, bugs & trash', style: TextStyle(fontSize: 12, color: AppTheme.textSec)),
        ]),
      ),
      if (_result != null) ...[
        _headerBtn(Icons.share_rounded, () => _share()),
        const SizedBox(width: 8),
        _headerBtn(Icons.picture_as_pdf_rounded, () => _downloadPdf()),
      ],
    ]),
  );

  Widget _headerBtn(IconData icon, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 40, height: 40,
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.border)),
      child: Icon(icon, size: 18, color: AppTheme.textSec),
    ),
  );

  Widget _buildPickZone() => GestureDetector(
    onTap: _pickApk,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      height: 170,
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _apkBytes != null ? AppTheme.violet.withOpacity(0.5) : AppTheme.border,
          width: _apkBytes != null ? 1.5 : 1,
        ),
        boxShadow: _apkBytes != null ? [BoxShadow(color: AppTheme.violet.withOpacity(0.12), blurRadius: 24)] : [],
      ),
      child: _apkBytes == null
        ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedBuilder(
              animation: _pulseAnim,
              builder: (_, __) => Container(
                width: 62, height: 62,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFF00D4AA)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: AppTheme.violet.withOpacity(0.2 + _pulseAnim.value * 0.2), blurRadius: 20 + _pulseAnim.value * 10)],
                ),
                child: const Icon(Icons.android_rounded, color: Colors.white, size: 28),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Tap to select APK file', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSec)),
            const SizedBox(height: 4),
            const Text('Only .apk files are accepted', style: TextStyle(fontSize: 12, color: AppTheme.textMut)),
          ])
        : Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFF00D4AA)]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.android_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(_apkName ?? 'app.apk',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textSec),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text('${(_apkBytes!.lengthInBytes / 1024).toStringAsFixed(1)} KB  •  APK File',
                    style: const TextStyle(fontSize: 12, color: AppTheme.textMut)),
                const SizedBox(height: 8),
                Row(children: [
                  Container(width: 6, height: 6, decoration: const BoxDecoration(color: AppTheme.success, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  const Text('Ready to scan', style: TextStyle(fontSize: 11, color: AppTheme.success, fontWeight: FontWeight.w600)),
                ]),
              ])),
              GestureDetector(
                onTap: _pickApk,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppTheme.bg.withOpacity(0.7), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.border)),
                  child: const Icon(Icons.swap_horiz_rounded, size: 16, color: AppTheme.textSec),
                ),
              ),
            ]),
          ),
    ),
  );

  Widget _buildScanBtn() => GestureDetector(
    onTap: _apkBytes != null && !_loading ? _scan : null,
    child: Opacity(
      opacity: _apkBytes != null && !_loading ? 1.0 : 0.4,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 17),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFF00D4AA)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: AppTheme.violet.withOpacity(0.3), blurRadius: 20, offset: const Offset(0,6))],
        ),
        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.security_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Text('Scan APK', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        ]),
      ),
    ),
  );

  Widget _buildLoader() => Column(children: [
    const SizedBox(width: 40, height: 40,
      child: CircularProgressIndicator(strokeWidth: 2.5, valueColor: AlwaysStoppedAnimation(AppTheme.violet))),
    const SizedBox(height: 14),
    const Text('Scanning APK…', style: TextStyle(fontSize: 13, color: AppTheme.textSec)),
    const SizedBox(height: 4),
    const Text('Analysing permissions, DEX code, native libs, entropy…',
        textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.textMut)),
  ]);

  Widget _buildResults() {
    final threats = List<String>.from(_result!['threats'] ?? []);
    final bugs    = List<String>.from(_result!['bugs']    ?? []);
    final trash   = List<String>.from(_result!['trash']   ?? []);
    final score   = (_result!['anomaly_score'] as num?)?.toDouble() ?? 0.0;
    final info    = Map<String, dynamic>.from(_result!['apk_info'] ?? {});
    final dpList  = List<dynamic>.from(_result!['dangerous_permissions'] ?? []);
    final perms   = List<String>.from(_result!['permissions'] ?? []);
    final libs    = List<String>.from(_result!['native_libs'] ?? []);
    final riskColor = score > 0.6 ? AppTheme.error : score > 0.3 ? const Color(0xFFFF9800) : AppTheme.success;
    final label   = score > 0.6 ? 'HIGH RISK' : score > 0.3 ? 'MODERATE' : 'CLEAN';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

      // ── Risk card ──
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: riskColor.withOpacity(0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: riskColor.withOpacity(0.3)),
        ),
        child: Row(children: [
          Container(
            width: 60, height: 60,
            decoration: BoxDecoration(color: riskColor.withOpacity(0.15), shape: BoxShape.circle),
            child: Center(child: Text('${(score*100).round()}%', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: riskColor))),
          ),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: riskColor)),
            const SizedBox(height: 4),
            Text('${threats.length} threats · ${bugs.length} bugs · ${trash.length} trash',
                style: const TextStyle(fontSize: 12, color: AppTheme.textSec)),
          ])),
        ]),
      ),
      const SizedBox(height: 14),

      // ── APK Info ──
      _infoCard('📦 APK Information', [
        _Row('Filename', _result!['filename'] ?? '-'),
        _Row('Size', '${_result!['file_size_kb']} KB (${_result!['file_size_mb']} MB)'),
        _Row('SHA-256', ((_result!['sha256'] ?? '') as String).isNotEmpty ? '${(_result!['sha256'] as String).substring(0,16)}…' : '-'),
        _Row('MD5', _result!['md5'] ?? '-'),
        _Row('Entropy', '${_result!['entropy']} / 8.0'),
        _Row('Package', info['package_name'] ?? 'Unknown'),
        _Row('DEX files', '${info['dex_count'] ?? '-'}'),
        _Row('Files in APK', '${info['file_count'] ?? '-'}'),
        _Row('Permissions', '${info['total_permissions'] ?? 0} total'),
        _Row('Native libs', '${info['native_lib_count'] ?? 0}'),
        _Row('Assets', '${info['asset_count'] ?? 0}'),
        _Row('Uncompressed', '${info['uncompressed_size_mb'] ?? 0} MB'),
      ], AppTheme.violet),
      const SizedBox(height: 14),

      // ── Threats ──
      if (threats.isNotEmpty) _issueSection('🔴 Threats', threats, AppTheme.error),

      // ── Bugs ──
      if (bugs.isNotEmpty) _issueSection('🟠 Bugs', bugs, const Color(0xFFFF9800)),

      // ── Trash ──
      if (trash.isNotEmpty) _issueSection('🟡 Trash / Artifacts', trash, const Color(0xFFFFD700)),

      // ── Clean ──
      if (threats.isEmpty && bugs.isEmpty && trash.isEmpty)
        Container(
          padding: const EdgeInsets.all(18),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppTheme.success.withOpacity(0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.success.withOpacity(0.3)),
          ),
          child: const Row(children: [
            Icon(Icons.verified_rounded, color: AppTheme.success, size: 28),
            SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('No Issues Detected', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.success)),
              SizedBox(height: 4),
              Text('APK passed all threat, bug and trash checks.', style: TextStyle(fontSize: 12, color: AppTheme.textSec)),
            ])),
          ]),
        ),

      // ── Dangerous Permissions ──
      if (dpList.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 4),
          child: Text('🔐 Dangerous Permissions (${dpList.length})',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSec)),
        ),
        ...dpList.map((p) {
          final level = p['level'] as String? ?? 'LOW';
          final color = level == 'CRITICAL' ? AppTheme.error : level == 'HIGH' ? const Color(0xFFFF9800) : level == 'MEDIUM' ? const Color(0xFFFFD700) : AppTheme.textMut;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(5)),
                child: Text(level, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p['permission'].toString().replaceAll('android.permission.',''),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textSec)),
                const SizedBox(height: 3),
                Text(p['description'] ?? '', style: const TextStyle(fontSize: 10, color: AppTheme.textMut)),
              ])),
            ]),
          );
        }),
        const SizedBox(height: 8),
      ],

      // ── Native Libs ──
      if (libs.isNotEmpty) ...[
        _infoCard('🔧 Native Libraries (${libs.length})',
          libs.map((l) => _Row(l.split('/').last, l)).toList(), AppTheme.teal),
        const SizedBox(height: 14),
      ],

      // ── All permissions ──
      if (perms.isNotEmpty) ...[
        _expandablePerms(perms),
        const SizedBox(height: 14),
      ],

      // ── Share / PDF row ──
      Row(children: [
        Expanded(
          child: GestureDetector(
            onTap: _share,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.share_rounded, size: 16, color: AppTheme.violet),
                SizedBox(width: 8),
                Text('Share', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.violet)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: _downloadPdf,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.teal.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.teal.withOpacity(0.3)),
              ),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.picture_as_pdf_rounded, size: 16, color: AppTheme.teal),
                SizedBox(width: 8),
                Text('Download PDF', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.teal)),
              ]),
            ),
          ),
        ),
      ]),
    ]);
  }

  Widget _issueSection(String title, List<String> items, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSec)),
      ),
      ...items.map((msg) {
        final parts  = msg.split(':');
        final code   = parts[0];
        final detail = parts.length > 1 ? parts.sublist(1).join(':').trim() : msg;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withOpacity(0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(6)),
              child: Text(code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.8)),
            ),
            const SizedBox(height: 8),
            Text(detail, style: const TextStyle(fontSize: 12, color: AppTheme.textSec, height: 1.5)),
          ]),
        );
      }),
      const SizedBox(height: 6),
    ],
  );

  Widget _infoCard(String title, List<_Row> rows, Color accent) => Container(
    decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppTheme.border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16,14,16,8),
        child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: accent)),
      ),
      const Divider(color: Color(0xFF1E2638), height: 1),
      ...rows.map((r) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(r.label, style: const TextStyle(fontSize: 11, color: AppTheme.textMut, fontWeight: FontWeight.w500))),
          Expanded(child: Text(r.value, style: const TextStyle(fontSize: 11, color: AppTheme.textSec), maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
      )),
      const SizedBox(height: 6),
    ]),
  );

  Widget _expandablePerms(List<String> perms) {
    return _ExpandableCard(
      title: '📋 All Permissions (${perms.length})',
      accent: const Color(0xFF8890B0),
      children: perms.map((p) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          const Icon(Icons.check_circle_outline_rounded, size: 12, color: AppTheme.textMut),
          const SizedBox(width: 8),
          Expanded(child: Text(p.replaceAll('android.permission.',''),
              style: const TextStyle(fontSize: 11, color: AppTheme.textSec))),
        ]),
      )).toList(),
    );
  }
}

class _Row { final String label, value; const _Row(this.label, this.value); }

class _ExpandableCard extends StatefulWidget {
  final String title;
  final Color accent;
  final List<Widget> children;
  const _ExpandableCard({required this.title, required this.accent, required this.children});
  @override State<_ExpandableCard> createState() => _ExpandableCardState();
}

class _ExpandableCardState extends State<_ExpandableCard> {
  bool _open = false;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppTheme.border)),
    child: Column(children: [
      GestureDetector(
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16,14,16,14),
          child: Row(children: [
            Expanded(child: Text(widget.title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: widget.accent))),
            Icon(_open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: AppTheme.textSec),
          ]),
        ),
      ),
      if (_open) ...[
        const Divider(color: Color(0xFF1E2638), height: 1),
        ...widget.children,
        const SizedBox(height: 6),
      ],
    ]),
  );
}
