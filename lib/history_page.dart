import 'package:flutter/material.dart';
import 'dart:convert';
import 'theme.dart';
import 'widgets.dart';
import 'api.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({Key? key}) : super(key: key);
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<dynamic> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await Api.getHistory();
    setState(() { _items = items; _loading = false; });
  }

  Future<void> _delete(int id) async {
    await Api.deleteHistory(id);
    await _load();
  }

  Future<void> _confirmDelete(int id, BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Record',
            style: TextStyle(color: AppTheme.textSec, fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text('Remove this history entry? This cannot be undone.',
            style: TextStyle(color: AppTheme.textMut, fontSize: 13)),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSec)),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(ctx, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.error.withOpacity(0.4)),
              ),
              child: const Text('Delete', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) _delete(id);
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Clear All History',
            style: TextStyle(color: AppTheme.textSec, fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text('This will permanently delete all history entries.',
            style: TextStyle(color: AppTheme.textMut, fontSize: 13)),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSec)),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(ctx, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.error.withOpacity(0.4)),
              ),
              child: const Text('Delete All', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      for (final item in List.from(_items)) {
        await Api.deleteHistory(item['id']);
      }
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(children: [
        Positioned(top: -80, right: -60, child: orb(200, AppTheme.violet.withOpacity(0.08))),
        SafeArea(
          child: Column(children: [
            _buildHeader(context),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation(AppTheme.violet)))
                  : _items.isEmpty
                      ? _buildEmpty()
                      : RefreshIndicator(
                          onRefresh: _load,
                          color: AppTheme.violet,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                            itemCount: _items.length,
                            itemBuilder: (_, i) => _buildItem(_items[i], context),
                          ),
                        ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _buildHeader(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Row(children: [
      GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.border)),
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15, color: AppTheme.textSec),
        ),
      ),
      const SizedBox(width: 16),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ShaderMask(
          shaderCallback: (r) => AppTheme.gradient.createShader(r),
          child: const Text('History', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
        const Text('Your past operations', style: TextStyle(fontSize: 12, color: AppTheme.textSec)),
      ]),
      const Spacer(),
      if (_items.isNotEmpty) ...[
        Text('${_items.length} items', style: const TextStyle(fontSize: 12, color: AppTheme.textSec)),
        const SizedBox(width: 10),
        // Clear all button
        GestureDetector(
          onTap: () => _confirmDeleteAll(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.error.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.error.withOpacity(0.3)),
            ),
            child: const Row(children: [
              Icon(Icons.delete_sweep_rounded, size: 14, color: AppTheme.error),
              SizedBox(width: 4),
              Text('Clear All', style: TextStyle(fontSize: 11, color: AppTheme.error, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ],
    ]),
  );

  Widget _buildEmpty() => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(
        width: 80, height: 80,
        decoration: BoxDecoration(color: AppTheme.card, shape: BoxShape.circle, border: Border.all(color: AppTheme.border)),
        child: const Icon(Icons.history_rounded, size: 36, color: AppTheme.textMut),
      ),
      const SizedBox(height: 20),
      const Text('No history yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.textSec)),
      const SizedBox(height: 8),
      const Text('Your encode/decode operations will appear here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppTheme.textMut)),
    ]),
  );

  Widget _buildItem(Map item, BuildContext context) {
    final isEncode = item['operation'] == 'encode';
    final color = isEncode ? AppTheme.violet : AppTheme.teal;
    final thumb = item['thumbnail'] as String?;

    final threats = List<String>.from(item['threats'] ?? []);
    final bugs    = List<String>.from(item['bugs']    ?? []);
    final trash   = List<String>.from(item['trash']   ?? []);
    final totalIssues = threats.length + bugs.length + trash.length;

    final score = (item['anomaly_score'] as num?)?.toDouble() ?? 0.0;
    final riskColor = score > 0.5 ? AppTheme.error : score > 0.2 ? const Color(0xFFFF9800) : AppTheme.success;

    final formattedFull = item['formatted_full'] as String? ?? '';
    final formattedDate = item['formatted_date'] as String? ?? '';
    final formattedTime = item['formatted_time'] as String? ?? '';
    final formattedYear = item['formatted_year'] as String? ?? '';

    final memBytes = item['memory_bytes'] as int? ?? 0;
    final memKB = (memBytes / 1024).toStringAsFixed(1);
    final filename = item['filename'] as String? ?? '';
    final filePath = item['file_path'] as String? ?? '';
    final imgW = item['image_width'] as int? ?? 0;
    final imgH = item['image_height'] as int? ?? 0;

    return Dismissible(
      key: Key('${item['id']}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AppTheme.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text('Delete Record', style: TextStyle(color: AppTheme.textSec, fontSize: 16, fontWeight: FontWeight.w700)),
            content: const Text('Remove this history entry?', style: TextStyle(color: AppTheme.textMut, fontSize: 13)),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: AppTheme.textSec))),
              GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(color: AppTheme.error.withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.error.withOpacity(0.4))),
                  child: const Text('Delete', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
            ],
          ),
        );
        return confirmed ?? false;
      },
      onDismissed: (_) => _delete(item['id']),
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppTheme.error.withOpacity(0.15),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.error.withOpacity(0.3)),
        ),
        child: const Icon(Icons.delete_rounded, color: AppTheme.error, size: 22),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppTheme.border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top row ──
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                // Thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: thumb != null
                      ? Image.memory(base64Decode(thumb), width: 54, height: 54, fit: BoxFit.cover)
                      : Container(
                          width: 54, height: 54,
                          color: color.withOpacity(0.12),
                          child: Icon(isEncode ? Icons.lock_rounded : Icons.lock_open_rounded, color: color, size: 22),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    _badge(isEncode ? 'ENCODE' : 'DECODE', color),
                    const SizedBox(width: 6),
                    _badge('${(score * 100).round()}% risk', riskColor),
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.calendar_today_rounded, size: 11, color: AppTheme.textMut),
                    const SizedBox(width: 4),
                    Text(formattedDate, style: const TextStyle(fontSize: 11, color: AppTheme.textSec)),
                    const SizedBox(width: 10),
                    const Icon(Icons.access_time_rounded, size: 11, color: AppTheme.textMut),
                    const SizedBox(width: 4),
                    Text(formattedTime, style: const TextStyle(fontSize: 11, color: AppTheme.textSec)),
                  ]),
                  const SizedBox(height: 2),
                  Text('Year: $formattedYear', style: const TextStyle(fontSize: 10, color: AppTheme.textMut)),
                ])),
                // ── Explicit Delete Button ──
                GestureDetector(
                  onTap: () => _confirmDelete(item['id'], context),
                  child: Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.error.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.error.withOpacity(0.25)),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, size: 17, color: AppTheme.error),
                  ),
                ),
              ]),
            ),

            // ── Details ──
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (formattedFull.isNotEmpty) ...[
                  _detailRow(Icons.info_outline_rounded, formattedFull),
                  const SizedBox(height: 4),
                ],
                if (memBytes > 0)
                  _detailRow(Icons.memory_rounded, 'Memory: $memKB KB decoded  •  ${imgW}x${imgH} px'),
                if (filename.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  _detailRow(Icons.insert_drive_file_outlined, filename),
                ],
                if (filePath.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  _detailRow(Icons.folder_outlined,
                      filePath.length > 45 ? '...${filePath.substring(filePath.length - 42)}' : filePath),
                ],
              ]),
            ),

            // ── Issues summary ──
            if (totalIssues > 0) ...[
              const Divider(color: Color(0xFF1A2232), height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('ISSUES DETECTED', style: TextStyle(fontSize: 9, color: AppTheme.textMut, letterSpacing: 1.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  if (threats.isNotEmpty) _issueChip('${threats.length} Threat${threats.length > 1 ? 's' : ''}', AppTheme.error),
                  if (bugs.isNotEmpty)    _issueChip('${bugs.length} Bug${bugs.length > 1 ? 's' : ''}', const Color(0xFFFF9800)),
                  if (trash.isNotEmpty)   _issueChip('${trash.length} Trash item${trash.length > 1 ? 's' : ''}', const Color(0xFFFFD700)),
                ]),
              ),
            ] else ...[
              const Divider(color: Color(0xFF1A2232), height: 1),
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 8, 14, 10),
                child: Row(children: [
                  Icon(Icons.check_circle_rounded, size: 12, color: AppTheme.success),
                  SizedBox(width: 6),
                  Text('No issues detected', style: TextStyle(fontSize: 11, color: AppTheme.success)),
                ]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
    child: Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color, letterSpacing: 1)),
  );

  Widget _detailRow(IconData icon, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 11, color: AppTheme.textMut),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: const TextStyle(fontSize: 11, color: AppTheme.textSec), maxLines: 2, overflow: TextOverflow.ellipsis)),
    ],
  );

  Widget _issueChip(String label, Color color) => Container(
    margin: const EdgeInsets.only(bottom: 4),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.10),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.25)),
    ),
    child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
  );
}
