import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'common.dart';
import 'pdf_tools.dart';

String _openErrorText(Object e) => e is PdfOpenError
    ? '"${e.fileName}" could not be opened. It may be damaged, or locked with a password (use Unlock PDF first).'
    : 'Something went wrong. Please try again.';

/// Lets the UI repaint (show the spinner) before heavy work starts.
Future<void> _breath() => Future.delayed(const Duration(milliseconds: 50));

// ================= MERGE =================

class MergeScreen extends StatefulWidget {
  const MergeScreen({super.key});
  @override
  State<MergeScreen> createState() => _MergeScreenState();
}

class _MergeScreenState extends State<MergeScreen> {
  final List<PickedPdf> _files = [];
  bool _busy = false;

  Future<void> _add() async {
    final picked = await pickPdfs(multiple: true);
    if (picked.isNotEmpty) setState(() => _files.addAll(picked));
  }

  Future<void> _merge() async {
    setState(() => _busy = true);
    await _breath();
    try {
      final out = mergePdfs([for (final f in _files) (f.name, f.bytes)]);
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, out, timestampName('Merged'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, _openErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      title: 'Merge PDFs',
      fab: _files.isEmpty
          ? null
          : FloatingActionButton(onPressed: _add, tooltip: 'Add PDFs', child: const Icon(Icons.add)),
      action: _files.length < 2
          ? null
          : BigButton(label: 'Merge ${_files.length} PDFs', icon: Icons.merge_type, busy: _busy, onPressed: _merge),
      body: _files.isEmpty
          ? EmptyPrompt(
              icon: Icons.merge_type,
              text: 'Join PDFs into one file',
              note: 'Pick 2 or more PDFs. Drag to change the order.',
              buttonLabel: 'Choose PDFs',
              onPressed: _add,
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
              itemCount: _files.length,
              onReorder: (o, n) => setState(() {
                if (n > o) n -= 1;
                _files.insert(n, _files.removeAt(o));
              }),
              itemBuilder: (context, i) {
                final f = _files[i];
                return Card(
                  key: ObjectKey(f),
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: brandColor, foregroundColor: Colors.white, child: Text('${i + 1}')),
                    title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(formatBytes(f.bytes.length)),
                    trailing: Padding(
                      padding: const EdgeInsets.only(right: 28),
                      child: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _files.removeAt(i)),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// ================= SPLIT =================

class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key});
  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  PickedPdf? _file;
  int _count = 0;
  bool _busy = false;
  final _pages = TextEditingController();
  String? _error;

  Future<void> _pick() async {
    final picked = await pickPdfs();
    if (picked.isEmpty) return;
    try {
      final n = pageCount(picked.first.bytes, picked.first.name);
      setState(() {
        _file = picked.first;
        _count = n;
        _pages.text = n > 1 ? '1-${(n / 2).ceil()}' : '1';
        _error = null;
      });
    } catch (e) {
      if (mounted) showSnack(context, _openErrorText(e));
    }
  }

  Future<void> _extract() async {
    final f = _file!;
    final pages = parsePageRanges(_pages.text, _count);
    if (pages == null) {
      setState(() => _error = 'Use page numbers from 1 to $_count, like 1-3, 5');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    await _breath();
    try {
      final out = extractPages(f.bytes, f.name, pages);
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, out, timestampName('${baseName(f.name)}_pages'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, _openErrorText(e));
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    return ToolScaffold(
      title: 'Split PDF',
      action: f == null ? null : BigButton(label: 'Extract pages', icon: Icons.call_split, busy: _busy, onPressed: _extract),
      body: f == null
          ? EmptyPrompt(
              icon: Icons.call_split,
              text: 'Take pages out of a PDF',
              note: 'Save only the pages you need as a new PDF.',
              buttonLabel: 'Choose a PDF',
              onPressed: _pick,
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              _FileCard(name: f.name, detail: '$_count page${_count > 1 ? 's' : ''} · ${formatBytes(f.bytes.length)}', onChange: _pick),
              const SizedBox(height: 20),
              TextField(
                controller: _pages,
                keyboardType: TextInputType.text,
                style: const TextStyle(fontSize: 18),
                decoration: InputDecoration(
                  labelText: 'Pages to keep',
                  helperText: 'Example: 1-3, 5, 8',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                ActionChip(label: const Text('First page'), onPressed: () => _pages.text = '1'),
                ActionChip(label: const Text('Last page'), onPressed: () => _pages.text = '$_count'),
                if (_count > 1)
                  ActionChip(label: const Text('Reverse order'), onPressed: () => _pages.text = '$_count-1'),
              ]),
            ]),
    );
  }
}

// ================= LOCK (password) =================

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, this.initialFile});

  /// Starts with this PDF already chosen (used by tests).
  final PickedPdf? initialFile;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  late PickedPdf? _file = widget.initialFile;
  bool _busy = false;
  bool _show = false;
  final _pw1 = TextEditingController();
  final _pw2 = TextEditingController();
  String? _error;

  Future<void> _pick() async {
    final picked = await pickPdfs();
    if (picked.isNotEmpty) setState(() => _file = picked.first);
  }

  Future<void> _lock() async {
    final f = _file!;
    if (_pw1.text.length < 4) {
      setState(() => _error = 'Use at least 4 characters');
      return;
    }
    if (_pw1.text != _pw2.text) {
      setState(() => _error = 'Passwords don\'t match');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    await _breath();
    try {
      final out = lockPdf(f.bytes, f.name, _pw1.text);
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, out, '${baseName(f.name)}_locked.pdf');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, _openErrorText(e));
    }
  }

  @override
  void dispose() {
    _pw1.dispose();
    _pw2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    InputDecoration deco(String label, {String? error}) => InputDecoration(
          labelText: label,
          errorText: error,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: _show ? 'Hide' : 'Show',
            icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _show = !_show),
          ),
        );
    return ToolScaffold(
      title: 'Lock PDF',
      action: f == null ? null : BigButton(label: 'Lock with password', icon: Icons.lock, busy: _busy, onPressed: _lock),
      body: f == null
          ? EmptyPrompt(
              icon: Icons.lock_outline,
              text: 'Protect a PDF with a password',
              note: 'Anyone opening it will need the password.',
              buttonLabel: 'Choose a PDF',
              onPressed: _pick,
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              _FileCard(name: f.name, detail: formatBytes(f.bytes.length), onChange: _pick),
              const SizedBox(height: 20),
              TextField(controller: _pw1, obscureText: !_show, style: const TextStyle(fontSize: 18), decoration: deco('Password')),
              const SizedBox(height: 14),
              TextField(controller: _pw2, obscureText: !_show, style: const TextStyle(fontSize: 18), decoration: deco('Type it again', error: _error)),
              const SizedBox(height: 14),
              Text('Remember this password. It can\'t be recovered if you forget it.',
                  style: TextStyle(color: Theme.of(context).hintColor)),
            ]),
    );
  }
}

// ================= UNLOCK (remove password) =================

class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, this.initialFile});

  /// Starts with this PDF already chosen (used by tests).
  final PickedPdf? initialFile;
  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  late PickedPdf? _file = widget.initialFile;
  bool _busy = false;
  bool _show = false;
  final _pw = TextEditingController();
  String? _error;

  Future<void> _pick() async {
    final picked = await pickPdfs();
    if (picked.isEmpty) return;
    final f = picked.first;
    try {
      if (!needsPassword(f.bytes, f.name)) {
        if (mounted) showSnack(context, '"${f.name}" has no password. It already opens without one.');
        return;
      }
      setState(() {
        _file = f;
        _pw.clear();
        _error = null;
      });
    } catch (e) {
      if (mounted) showSnack(context, '"${f.name}" could not be opened. It may be damaged.');
    }
  }

  Future<void> _unlock() async {
    final f = _file!;
    if (_pw.text.isEmpty) {
      setState(() => _error = 'Type the PDF\'s password');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    await _breath();
    try {
      final out = unlockPdf(f.bytes, f.name, _pw.text);
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, out, '${baseName(f.name)}_unlocked.pdf');
    } on WrongPasswordError {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Wrong password. Check capital letters and try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, _openErrorText(e));
    }
  }

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    return ToolScaffold(
      title: 'Unlock PDF',
      action: f == null
          ? null
          : BigButton(label: 'Remove password', icon: Icons.lock_open, busy: _busy, onPressed: _unlock),
      body: f == null
          ? EmptyPrompt(
              icon: Icons.lock_open_outlined,
              text: 'Remove a PDF\'s password',
              note: 'You need to know the password. The new copy opens without one.',
              buttonLabel: 'Choose a PDF',
              onPressed: _pick,
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              _FileCard(name: f.name, detail: 'Locked · ${formatBytes(f.bytes.length)}', onChange: _pick),
              const SizedBox(height: 20),
              TextField(
                controller: _pw,
                obscureText: !_show,
                autofocus: true,
                style: const TextStyle(fontSize: 18),
                onSubmitted: (_) => _unlock(),
                decoration: InputDecoration(
                  labelText: 'PDF password',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _show ? 'Hide' : 'Show',
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('Your original file stays locked. DocBox saves a new copy without the password.',
                  style: TextStyle(color: Theme.of(context).hintColor)),
            ]),
    );
  }
}

// ================= COMPRESS =================

class CompressScreen extends StatefulWidget {
  const CompressScreen({super.key, this.initialFile});

  /// Starts with this PDF already chosen (used by tests).
  final PickedPdf? initialFile;
  @override
  State<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends State<CompressScreen> {
  late PickedPdf? _file = widget.initialFile;
  CompressLevel _level = CompressLevel.medium;
  bool _busy = false;
  int _done = 0;
  Uint8List? _result;

  Future<void> _pick() async {
    final picked = await pickPdfs();
    if (picked.isNotEmpty) {
      setState(() {
        _file = picked.first;
        _result = null;
      });
    }
  }

  Future<void> _compress() async {
    final f = _file!;
    setState(() {
      _busy = true;
      _done = 0;
      _result = null;
    });
    try {
      final out = await compressPdf(f.bytes, _level, onPage: (d) {
        if (mounted) setState(() => _done = d);
      });
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = out;
      });
      if (out.length >= f.bytes.length) {
        showSnack(context, 'This PDF is already small. Try "Strong", or keep the original.');
        return;
      }
      deliverPdf(context, out, '${baseName(f.name)}_small.pdf');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, 'Could not compress this PDF. It may be locked or damaged.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    final r = _result;
    return ToolScaffold(
      title: 'Compress PDF',
      action: f == null
          ? null
          : BigButton(
              label: 'Compress',
              icon: Icons.compress,
              busy: _busy,
              onPressed: _compress,
            ),
      body: f == null
          ? EmptyPrompt(
              icon: Icons.compress,
              text: 'Make a PDF smaller',
              note: 'Great for WhatsApp, email and form uploads.',
              buttonLabel: 'Choose a PDF',
              onPressed: _pick,
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              _FileCard(name: f.name, detail: formatBytes(f.bytes.length), onChange: _pick),
              const SizedBox(height: 20),
              for (final l in CompressLevel.values)
                RadioListTile<CompressLevel>(
                  value: l,
                  groupValue: _level,
                  onChanged: _busy ? null : (v) => setState(() => _level = v!),
                  title: Text(l.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(l.hint),
                ),
              const SizedBox(height: 8),
              if (_busy) Text('Working on page ${_done + 1}…', textAlign: TextAlign.center),
              if (r != null && !_busy)
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '${formatBytes(f.bytes.length)}  →  ${formatBytes(r.length)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text('Note: text in the smaller PDF becomes part of the image, so it can\'t be copied or searched.',
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
            ]),
    );
  }
}

// ================= shared =================

class _FileCard extends StatelessWidget {
  const _FileCard({required this.name, required this.detail, required this.onChange});
  final String name;
  final String detail;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.picture_as_pdf, color: brandColor, size: 36),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(detail),
        trailing: TextButton(onPressed: onChange, child: const Text('Change')),
      ),
    );
  }
}

// ================= WATERMARK & PAGE NUMBERS =================

class StampScreen extends StatefulWidget {
  const StampScreen({super.key, this.initialFile});

  /// Starts with this PDF already chosen (used by tests).
  final PickedPdf? initialFile;
  @override
  State<StampScreen> createState() => _StampScreenState();
}

class _StampScreenState extends State<StampScreen> {
  late PickedPdf? _file = widget.initialFile;
  final _text = TextEditingController(text: 'COPY');
  bool _watermark = true;
  bool _numbers = true;
  bool _busy = false;

  Future<void> _pick() async {
    final picked = await pickPdfs();
    if (picked.isNotEmpty) setState(() => _file = picked.first);
  }

  Future<void> _apply() async {
    final f = _file!;
    if (!_watermark && !_numbers) {
      showSnack(context, 'Turn on a watermark or page numbers first.');
      return;
    }
    setState(() => _busy = true);
    await _breath();
    try {
      final out = addTextAndNumbers(f.bytes, f.name,
          watermark: _watermark ? _text.text : '', pageNumbers: _numbers);
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, out, '${baseName(f.name)}_marked');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, _openErrorText(e));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    return ToolScaffold(
      title: 'Watermark & numbers',
      action: f == null ? null : BigButton(label: 'Add to PDF', icon: Icons.check, busy: _busy, onPressed: _apply),
      body: f == null
          ? EmptyPrompt(
              icon: Icons.branding_watermark_outlined,
              text: 'Add a watermark or page numbers',
              note: 'Mark documents as COPY, CONFIDENTIAL or your name.',
              buttonLabel: 'Choose a PDF',
              onPressed: _pick,
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              _FileCard(name: f.name, detail: formatBytes(f.bytes.length), onChange: _pick),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Watermark', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Light diagonal text on every page'),
                value: _watermark,
                onChanged: (v) => setState(() => _watermark = v),
              ),
              if (_watermark)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _text,
                    style: const TextStyle(fontSize: 18),
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Watermark text',
                      helperText: 'English letters and numbers',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              if (_watermark)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(spacing: 8, children: [
                    for (final t in const ['COPY', 'CONFIDENTIAL', 'DRAFT', 'SAMPLE'])
                      ActionChip(label: Text(t), onPressed: () => setState(() => _text.text = t)),
                  ]),
                ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('Page numbers', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('"1 / 10" at the bottom of each page'),
                value: _numbers,
                onChanged: (v) => setState(() => _numbers = v),
              ),
            ]),
    );
  }
}
