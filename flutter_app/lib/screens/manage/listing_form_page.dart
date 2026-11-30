import 'dart:math';

import 'package:flutter/material.dart';

import '../../supa.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

/// Create or edit an institute listing (ListingForm.jsx). Pops with the saved row.
class ListingFormPage extends StatefulWidget {
  const ListingFormPage({super.key, this.inst, this.profile});
  final Map<String, dynamic>? inst;
  final Map<String, dynamic>? profile;
  @override
  State<ListingFormPage> createState() => _ListingFormPageState();
}

const _textKeys = [
  'name', 'tagline', 'description', 'city', 'area', 'address', 'pincode', 'map_url', 'contact_name', 'phone', 'whatsapp',
  'email', 'website', 'established_year', 'fee_min', 'fee_max', 'fee_note', 'batch_size', 'timings', 'scholarship',
];
const _arrKeys = ['exams', 'classes', 'subjects', 'boards', 'facilities'];
const _numKeys = ['established_year', 'fee_min', 'fee_max', 'batch_size'];

class _ListingFormPageState extends State<ListingFormPage> {
  final _key = GlobalKey<FormState>();
  final Map<String, TextEditingController> c = {};
  String _mode = 'Offline';
  String _gender = 'Co-ed';
  String? _cover;
  bool _busy = false, _uploading = false;

  @override
  void initState() {
    super.initState();
    final i = widget.inst;
    final p = widget.profile;
    for (final k in _textKeys) {
      c[k] = TextEditingController(text: i != null ? '${i[k] ?? ''}' : '');
    }
    for (final k in _arrKeys) {
      c[k] = TextEditingController(text: i != null ? arrToList(i[k]) : '');
    }
    if (i == null) {
      c['city']!.text = 'Patna';
      c['contact_name']!.text = '${p?['full_name'] ?? ''}';
      c['phone']!.text = '${p?['phone'] ?? ''}';
      c['email']!.text = '${p?['email'] ?? ''}';
    } else {
      _mode = '${i['mode'] ?? 'Offline'}';
      _gender = '${i['gender'] ?? 'Co-ed'}';
      _cover = i['cover_image'] as String?;
    }
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    final row = <String, dynamic>{};
    for (final k in _textKeys) {
      final v = c[k]!.text.trim();
      row[k] = _numKeys.contains(k) ? (v.isEmpty ? null : num.tryParse(v)) : (v.isEmpty ? (k == 'area' ? '' : null) : v);
    }
    for (final k in _arrKeys) {
      row[k] = listToArr(c[k]!.text);
    }
    row['mode'] = _mode;
    row['gender'] = _gender;
    row['cover_image'] = _cover;
    try {
      Map<String, dynamic> saved;
      if (widget.inst != null) {
        saved = await supa.from('institutes').update(row).eq('id', widget.inst!['id']).select().single();
      } else {
        final rnd = Random().nextInt(1 << 20).toRadixString(36).padLeft(4, '0');
        final slug = '${slugify(row['name'] as String?)}-${slugify(row['area'] as String?).isEmpty ? 'patna' : slugify(row['area'] as String?)}-$rnd';
        saved = await supa.from('institutes').insert({...row, 'slug': slug}).select().single();
      }
      if (!mounted) return;
      toast(
        context,
        widget.inst != null
            ? 'Listing updated${widget.inst!['status'] == 'rejected' ? ' and re-submitted for review' : ''}'
            : 'Listing submitted! Nextute will review and approve it shortly.',
      );
      Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
        title: widget.inst != null ? 'Edit listing' : 'List your institute',
        formKey: _key,
        busy: _busy || _uploading,
        saveLabel: widget.inst != null ? 'Save changes' : 'Submit listing for review',
        onSave: _save,
        children: [
          if (widget.inst == null)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Free listing on Nextute. Fill in the details students look for – our team reviews it within 24 hours.', style: TextStyle(color: Brand.muted)),
            ),
          const SectionTitle('Basic details'),
          Fld(c['name']!, 'Institute name', required: true),
          Fld(c['tagline']!, 'Tagline', hint: 'e.g. Best NEET coaching in Kankarbagh'),
          Fld(c['description']!, 'About the institute', lines: 4),
          Row(children: [
            if (_cover != null && _cover!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(_cover!, width: 96, height: 60, fit: BoxFit.cover)),
              ),
            OutlinedButton.icon(
              onPressed: _uploading
                  ? null
                  : () async {
                      setState(() => _uploading = true);
                      final url = await pickAndUploadImage(context);
                      if (mounted) setState(() { _uploading = false; if (url != null) _cover = url; });
                    },
              icon: const Icon(Icons.photo_outlined),
              label: Text(_uploading ? 'Uploading…' : _cover != null ? 'Change cover photo' : 'Upload cover photo'),
            ),
          ]),
          const SectionTitle('Location & contact'),
          Fld(c['city']!, 'City', required: true),
          Fld(c['area']!, 'Area / locality', hint: 'e.g. Boring Road', required: true),
          Fld(c['address']!, 'Full address'),
          Fld(c['pincode']!, 'Pincode', number: true),
          Fld(c['map_url']!, 'Google Maps link'),
          Fld(c['contact_name']!, 'Contact person'),
          Fld(c['phone']!, 'Phone', phone: true),
          Fld(c['whatsapp']!, 'WhatsApp', phone: true),
          Fld(c['email']!, 'Email'),
          Fld(c['website']!, 'Website'),
          Fld(c['established_year']!, 'Established (year)', number: true),
          const SectionTitle('Courses & fees'),
          Fld(c['exams']!, 'Exams', hint: 'Comma separated, e.g. JEE, NEET, Boards'),
          Fld(c['classes']!, 'Classes', hint: 'e.g. 9, 10, 11, 12, Dropper'),
          Fld(c['subjects']!, 'Subjects', hint: 'e.g. Physics, Chemistry, Maths, Biology'),
          Fld(c['boards']!, 'Boards', hint: 'e.g. CBSE, BSEB'),
          DropFld(label: 'Mode', value: _mode, items: const ['Offline', 'Online', 'Hybrid'], onChanged: (v) => setState(() => _mode = v)),
          DropFld(label: 'For', value: _gender, items: const ['Co-ed', 'Boys', 'Girls'], onChanged: (v) => setState(() => _gender = v)),
          Row(children: [
            Expanded(child: Fld(c['fee_min']!, 'Fee from (₹)', number: true)),
            const SizedBox(width: 10),
            Expanded(child: Fld(c['fee_max']!, 'Fee up to (₹)', number: true)),
          ]),
          Fld(c['fee_note']!, 'Fee note', hint: 'e.g. per year, installments available'),
          Fld(c['batch_size']!, 'Batch size', number: true),
          Fld(c['timings']!, 'Timings', hint: '7 AM – 8 PM'),
          Fld(c['scholarship']!, 'Scholarship'),
          Fld(c['facilities']!, 'Facilities', hint: 'e.g. AC classrooms, Library, Doubt counter'),
        ],
      );
}
