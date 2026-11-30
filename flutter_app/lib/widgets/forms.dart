import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../supa.dart';
import '../theme.dart';

// ---------- small text helpers (same as lib.jsx) ----------
String slugify(String? s) {
  final v = (s ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'(^-|-$)'), '');
  return v.length > 60 ? v.substring(0, 60) : v;
}

List<String> listToArr(String? s) => (s ?? '').split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
String arrToList(dynamic a) => a is List ? a.join(', ') : '';
String? nullIfEmpty(String s) => s.trim().isEmpty ? null : s.trim();

String bytesLabel(num? n) {
  if (n == null || n == 0) return '';
  return n > 1048576 ? '${(n / 1048576).toStringAsFixed(1)} MB' : '${(n / 1024).round()} KB';
}

String? youtubeId(String? url) {
  if (url == null || url.isEmpty) return null;
  final m = RegExp(r'(?:youtu\.be/|v=|embed/|shorts/|live/)([\w-]{11})').firstMatch(url);
  if (m != null) return m.group(1);
  return RegExp(r'^[\w-]{11}$').hasMatch(url) ? url : null;
}

// ---------- form widgets ----------
class Fld extends StatelessWidget {
  const Fld(this.c, this.label, {super.key, this.hint, this.lines = 1, this.number = false, this.required = false, this.phone = false});
  final TextEditingController c;
  final String label;
  final String? hint;
  final int lines;
  final bool number, required, phone;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          maxLines: lines,
          minLines: 1,
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true, signed: true)
              : phone
                  ? TextInputType.phone
                  : lines > 1
                      ? TextInputType.multiline
                      : TextInputType.text,
          validator: required ? (v) => (v ?? '').trim().isEmpty ? 'Required' : null : null,
          decoration: InputDecoration(labelText: label, helperText: hint),
        ),
      );
}

class DropFld extends StatelessWidget {
  const DropFld({super.key, required this.label, required this.value, required this.items, required this.onChanged});
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          value: items.contains(value) ? value : items.first,
          decoration: InputDecoration(labelText: label),
          items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: (v) => onChanged(v ?? items.first),
        ),
      );
}

final _dtFmt = DateFormat('d MMM yyyy, h:mm a');

/// Date + time picker field. value is local DateTime or null.
class DateTimeFld extends StatelessWidget {
  const DateTimeFld({super.key, required this.label, required this.value, required this.onChanged, this.optional = true});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool optional;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final start = value ?? now;
    final d = await showDatePicker(context: context, initialDate: start, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 3));
    if (d == null || !context.mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
    if (t == null) return;
    onChanged(DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          onTap: () => _pick(context),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              suffixIcon: value != null && optional
                  ? IconButton(icon: const Icon(Icons.clear), tooltip: 'Clear', onPressed: () => onChanged(null))
                  : const Icon(Icons.event),
            ),
            child: Text(value == null ? (optional ? 'Not set' : 'Pick date & time') : _dtFmt.format(value!),
                style: TextStyle(color: value == null ? Brand.muted : Brand.ink)),
          ),
        ),
      );
}

DateTime? parseLocal(dynamic iso) => iso == null ? null : DateTime.tryParse('$iso')?.toLocal();
String? toIso(DateTime? d) => d?.toUtc().toIso8601String();

/// "Are you sure?" dialog. Returns true when confirmed.
Future<bool> confirm(BuildContext context, String title, {String? body, String yes = 'Delete', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Brand.red) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return r == true;
}

/// Full-screen form page used for create/edit dialogs on phones.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.title, required this.children, required this.onSave, this.busy = false, this.saveLabel = 'Save', this.formKey});
  final String title;
  final List<Widget> children;
  final VoidCallback onSave;
  final bool busy;
  final String saveLabel;
  final GlobalKey<FormState>? formKey;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Form(
          key: formKey,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: children),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(onPressed: busy ? null : onSave, child: Text(busy ? 'Saving…' : saveLabel)),
          ),
        ),
      );
}

// ---------- files ----------
class PickedFile {
  PickedFile(this.name, this.size, this.path);
  final String name;
  final int size;
  final String path;
}

enum PickKind { any, image, video }

/// Opens the system file chooser (file_selector, maintained by the Flutter team).
Future<PickedFile?> pickFile({PickKind kind = PickKind.any, List<String>? ext}) async {
  final groups = ext != null
      ? [XTypeGroup(label: 'Files', extensions: ext)]
      : kind == PickKind.image
          ? [const XTypeGroup(label: 'Images', mimeTypes: ['image/*'])]
          : kind == PickKind.video
              ? [const XTypeGroup(label: 'Videos', mimeTypes: ['video/*'])]
              : <XTypeGroup>[];
  final f = await openFile(acceptedTypeGroups: groups);
  if (f == null) return null;
  return PickedFile(f.name, await f.length(), f.path);
}

/// Uploads to `<folder>/<timestamp>-<clean name>` like uploadFile() on the website. Returns the path.
Future<String> uploadPicked(String bucket, String folder, PickedFile file) async {
  if (file.size > 50 * 1024 * 1024) throw Exception('File is larger than 50 MB');
  final clean = file.name.replaceAll(RegExp(r'[^\w.\-]+'), '_');
  final path = '$folder/${DateTime.now().millisecondsSinceEpoch}-$clean';
  await supa.storage.from(bucket).upload(path, File(file.path), fileOptions: const FileOptions(upsert: false));
  return path;
}

/// Pick an image and upload it to the public `media` bucket. Returns its public URL.
Future<String?> pickAndUploadImage(BuildContext context) async {
  try {
    final f = await pickFile(kind: PickKind.image);
    if (f == null) return null;
    final path = await uploadPicked('media', supa.auth.currentUser!.id, f);
    return supa.storage.from('media').getPublicUrl(path);
  } catch (e) {
    if (context.mounted) toast(context, errMsg(e), error: true);
    return null;
  }
}

/// A list row card with title, subtitle lines and trailing actions.
class RowCard extends StatelessWidget {
  const RowCard({super.key, required this.title, this.lines = const [], this.trailing, this.onTap, this.leading, this.below});
  final String title;
  final List<String> lines;
  final Widget? trailing, leading, below;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ...lines.where((l) => l.trim().isNotEmpty).map((l) => Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(l, style: const TextStyle(color: Brand.muted, fontSize: 13)),
                          )),
                    ]),
                  ),
                  if (trailing != null) trailing!,
                ]),
                if (below != null) ...[const SizedBox(height: 10), below!],
              ]),
            ),
          ),
        ),
      );
}

/// Stat tile used on dashboards.
class StatTile extends StatelessWidget {
  const StatTile(this.label, this.value, {super.key, this.note, this.onTap});
  final String label;
  final Object? value;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Brand.muted, fontSize: 12)),
              const SizedBox(height: 4),
              Text('${value ?? 0}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              if (note != null) Text(note!, style: const TextStyle(color: Color(0xFF8A5A12), fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

class StatGrid extends StatelessWidget {
  const StatGrid(this.tiles, {super.key});
  final List<Widget> tiles;
  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.9,
        children: tiles,
      );
}

/// Simple CSV text builder; the app shares it via the system share/copy.
String toCsv(List<List<Object?>> rows) =>
    rows.map((r) => r.map((x) => '"${(x ?? '').toString().replaceAll('"', '""')}"').join(',')).join('\n');

/// Shares a CSV file (WhatsApp, Drive, Gmail…) from the system share sheet.
Future<void> shareCsv(String fileName, List<List<Object?>> rows) async {
  final data = utf8.encode(toCsv(rows));
  await Share.shareXFiles([XFile.fromData(data, mimeType: 'text/csv', name: '$fileName.csv')], subject: fileName);
}

Future<void> shareText(String text) => Share.share(text);
