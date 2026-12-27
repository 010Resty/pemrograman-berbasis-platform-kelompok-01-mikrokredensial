import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/file_url.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../learning/progress_api.dart';
import '../learning/quiz_api.dart';
import '../learning/submission_api.dart';
import '../learning/tiptap_text.dart';
import 'catalog_api.dart';
import 'embedded_media.dart';
import 'rich_material_text.dart';

/// Satu materi: teks / kuis / tugas.
/// Kuis: nilai server, terbaik + riwayat, tanpa pembahasan (K-02).
/// Tugas: kumpul PDF, revisi tanpa batas, status kelulusan server (K-06).
/// Materi biasa selesai via tombol Berikutnya (K-04).
class MaterialDetailPage extends StatefulWidget {
  const MaterialDetailPage({
    super.key,
    required this.api,
    required this.courseId,
    required this.moduleId,
    required this.material,
    required this.isDone,
    this.pathEnrollmentId,
  });

  final ApiClient api;
  final int courseId;
  final String moduleId;
  final TreeMaterial material;
  final bool isDone;

  /// Konteks Learning Path (bila dibuka dari Path): gate PATH_LOCKED +
  /// progres per-Course-Path ditegakkan server.
  final int? pathEnrollmentId;

  @override
  State<MaterialDetailPage> createState() => _MaterialDetailPageState();
}

class _MaterialDetailPageState extends State<MaterialDetailPage> {
  MaterialDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _done;

  _MaterialDetailPageState() : _done = false;

  int? get _numericId => int.tryParse(widget.material.id);

  /// Dokumen Tiptap terurai (bila content berupa JSON doc), untuk renderer kaya.
  Object? get _docOfContent {
    final raw = _detail?.content;
    if (raw == null || !raw.trim().startsWith('{')) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map && decoded['type'] == 'doc' ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _done = widget.isDone;
    _load();
  }

  Future<void> _load() async {
    final mid = _numericId;
    if (mid == null) {
      setState(() {
        _loading = false;
        _error = 'Materi pratinjau tidak memiliki konten server.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail =
          await CatalogApi(widget.api).detail(widget.courseId).then((_) =>
              CatalogApi(widget.api).material(mid));
      if (!mounted) return;
      setState(() => _detail = detail);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markDone() async {
    final mid = _numericId;
    if (mid == null || _done) return;
    setState(() => _done = true);
    try {
      await ProgressApi(widget.api)
          .markDone(mid, pathEnrollmentId: widget.pathEnrollmentId);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _done = false);
      if (e.message.contains('PATH_LOCKED')) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Course terkunci di Path ini — selesaikan prasyarat / pilih cabang dulu.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.material.title)),
      body: _loading
          ? StateViews.loading()
          : _error != null
              ? StateViews.error(_error!, _load)
              : _buildContent(),
    );
  }

  Widget _buildContent() {
    // Tugas punya RefreshIndicator + ListView sendiri (status/history
    // digabung via Future.wait di _TaskBody) agar tidak ada scroll bersarang.
    if (widget.material.type == 'tugas') {
      return _TaskBody(
        api: widget.api,
        materialId: _numericId!,
        brief: tiptapToText(_detail?.content),
        briefDoc: _docOfContent,
        baseUrl: widget.api.baseUrl,
        onSubmitted: _markDone,
        pathEnrollmentId: widget.pathEnrollmentId,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg +
              MediaQuery.of(context).padding.bottom +
              AppSpacing.sm,
        ),
        children: [
          if (widget.material.type == 'kuis')
            _QuizBody(
              api: widget.api,
              materialId: _numericId!,
              passScore: _detail?.passScore ?? 70,
              onPass: _markDone,
              pathEnrollmentId: widget.pathEnrollmentId,
            )
          else ...[
            if (_docOfContent != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: RichMaterialText(
                    doc: _docOfContent,
                    baseUrl: widget.api.baseUrl,
                    api: widget.api,
                  ),
                ),
              )
            else if (tiptapToText(_detail?.content).isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    tiptapToText(_detail?.content),
                    style: const TextStyle(height: 1.6),
                  ),
                ),
              )
            else
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Text('Konten materi belum tersedia.'),
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _done ? null : _markDone,
              icon: Icon(
                  _done ? Icons.check_circle : Icons.arrow_forward),
              label: Text(_done
                  ? 'Selesai — lanjut ke materi berikut'
                  : 'Berikutnya (tandai selesai)'),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuizBody extends StatefulWidget {
  const _QuizBody({
    required this.api,
    required this.materialId,
    required this.passScore,
    required this.onPass,
    this.pathEnrollmentId,
  });

  final ApiClient api;
  final int materialId;
  final int passScore;
  final VoidCallback onPass;
  final int? pathEnrollmentId;

  @override
  State<_QuizBody> createState() => _QuizBodyState();
}

class _QuizBodyState extends State<_QuizBody> {
  List<QuizQuestion> _questions = [];
  QuizBest? _best;
  List<QuizAttemptRow> _history = [];
  List<int?> _answers = [];
  bool _loading = true;
  String? _error;
  bool _sending = false;
  QuizAttemptResult? _last;
  String? _submitError;

  int get _effectivePass => _best?.effectivePassScore ?? widget.passScore;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = QuizApi(widget.api);
      final results = await Future.wait([
        api.questions(widget.materialId),
        api.best(widget.materialId),
        api.history(widget.materialId),
      ]);
      if (!mounted) return;
      final qs = results[0] as List<QuizQuestion>;
      final best = results[1] as QuizBest?;
      final history = results[2] as List<QuizAttemptRow>;
      setState(() {
        _questions = qs;
        _best = best;
        _history = history.take(5).toList();
        _answers = List<int?>.filled(qs.length, null);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _complete =>
      _questions.isNotEmpty && !_answers.contains(null);

  /// Media lampiran soal (gambar/audio/berkas) dari server.
  Widget _questionMedia(QuizQuestion q) {
    final children = <Widget>[];
    final img = q.imageUrl;
    if (img != null && img.isNotEmpty) {
      final url = resolveAvatarUrl(img, widget.api.baseUrl) ?? img;
      children.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (ctx, err, stack) => const SizedBox.shrink(),
          ),
        ),
      ));
    }
    final audio = q.audioUrl;
    if (audio != null && audio.isNotEmpty) {
      final url = resolveAvatarUrl(audio, widget.api.baseUrl) ?? audio;
      final loader = _audioLoader(url);
      if (loader != null) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: EmbeddedAudio(
            title: 'Audio soal',
            loadBytes: loader,
            onOpenExternal: () => _openExternal(url),
          ),
        ));
      } else {
        children.add(ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.headphones_outlined),
          title: const Text('Audio soal'),
          subtitle: const Text('Ketuk untuk memutar di browser'),
          onTap: () => _openExternal(url),
        ));
      }
    }
    final file = q.fileUrl;
    if (file != null && file.isNotEmpty) {
      final url = resolveAvatarUrl(file, widget.api.baseUrl) ?? file;
      children.add(ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.attach_file),
        title: Text(q.fileName ?? 'Lampiran soal',
            overflow: TextOverflow.ellipsis),
        subtitle: const Text('Ketuk untuk membuka'),
        onTap: () => _openExternal(url),
      ));
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  /// Loader byte ber-auth untuk URL berkas backend (audio soal privat
  /// butuh header Bearer yang tidak bisa dibawa pemutar URL langsung).
  Future<Uint8List> Function()? _audioLoader(String resolved) {
    final base = widget.api.baseUrl.replaceAll(RegExp(r'/+$'), '');
    var path = resolved;
    if (path.startsWith(base)) path = path.substring(base.length);
    if (!path.startsWith('/')) return null;
    final p = path;
    return () async =>
        Uint8List.fromList(await widget.api.downloadBytes(p));
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Abaikan: lampiran tetap terinformasikan di UI.
    }
  }

  Future<void> _submit() async {
    if (!_complete || _sending) return;
    setState(() {
      _sending = true;
      _submitError = null;
    });
    try {
      final payload = <Map<String, Object?>>[];
      for (var qi = 0; qi < _questions.length; qi++) {
        final picked = _answers[qi];
        payload.add({
          'questionId': _questions[qi].id,
          'optionId': picked == null
              ? null
              : _questions[qi].options[picked].id,
        });
      }
      final res = await QuizApi(widget.api).submit(
          widget.materialId, payload,
          pathEnrollmentId: widget.pathEnrollmentId);
      if (!mounted) return;
      setState(() {
        _last = res;
        _answers = List<int?>.filled(_questions.length, null);
      });
      await _refreshBest();
      if (res.passed) widget.onPass();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitError = e.message.contains('PATH_LOCKED')
          ? 'Course terkunci di Path ini — selesaikan prasyarat / pilih cabang dulu.'
          : e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _refreshBest() async {
    try {
      final api = QuizApi(widget.api);
      final results = await Future.wait([
        api.best(widget.materialId),
        api.history(widget.materialId),
      ]);
      if (!mounted) return;
      setState(() {
        _best = results[0] as QuizBest?;
        _history = (results[1] as List<QuizAttemptRow>).take(5).toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitError = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return StateViews.loading('Memuat soal dari server…');
    if (_error != null) return StateViews.error(_error!, _load);
    if (_questions.isEmpty) {
      return const Card(
          child: Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Text('Kuis ini belum memiliki soal.')));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: const BorderSide(color: AppColors.primaryBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              'Nilai minimal $_effectivePass untuk lolos'
              '${_best != null && _best!.attempts > 0 ? ' · Terbaik ${_best!.bestScore ?? 0} dari ${_best!.attempts} percobaan${_best!.passed ? ' · Lulus' : ''}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (var qi = 0; qi < _questions.length; qi++) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${qi + 1}. ${_questions[qi].text}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  _questionMedia(_questions[qi]),
                  const SizedBox(height: AppSpacing.sm),
                  RadioGroup<int>(
                    groupValue: _answers[qi],
                    onChanged: (int? v) {
                        if (_sending) return;
                        setState(() => _answers[qi] = v);
                      },
                    child: Column(
                      children: [
                        for (var oi = 0;
                            oi < _questions[qi].options.length;
                            oi++)
                          InkWell(
                            onTap: _sending
                                ? null
                                : () =>
                                    setState(() => _answers[qi] = oi),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.sm),
                              child: Row(
                                children: [
                                  Radio<int>(value: oi),
                                  Expanded(
                                    child: Text(_questions[qi]
                                        .options[oi]
                                        .text),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (_submitError != null) ...[
          AuthErrorInline(message: _submitError!),
          const SizedBox(height: AppSpacing.sm),
        ],
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: (!_complete || _sending) ? null : _submit,
          icon: _sending
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.send),
          label: Text(
              'Kirim jawaban (${_answers.where((a) => a != null).length}/${_questions.length})'),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Text(
            'Dapat diulang tanpa batas — nilai terbaik yang dipakai. Hasil hanya berupa nilai.',
            textAlign: TextAlign.center,
            style: AppText.small,
          ),
        ),
        if (_last != null)
          Card(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side: BorderSide(
                  color: _last!.passed
                      ? Colors.green.shade200
                      : Colors.amber.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  Text(_last!.passed ? 'Lulus!' : 'Belum lulus',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('Nilai: ${_last!.score}',
                      style: const TextStyle(
                          fontSize: 40, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
          ),
        if (_history.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          const Text('Riwayat percobaan',
              style: TextStyle(fontWeight: FontWeight.bold)),
          for (var i = 0; i < _history.length; i++)
            ListTile(
              dense: true,
              title: Text('Upaya ke-${_history.length - i}'),
              trailing: Chip(
                label: Text(
                    '${_history[i].score} · ${_history[i].passed ? 'Lulus' : 'Belum'}'),
              ),
            ),
        ],
        SizedBox(
          height:
              MediaQuery.of(context).padding.bottom + AppSpacing.sm,
        ),
      ],
    );
  }
}

class AuthErrorInline extends StatelessWidget {
  const AuthErrorInline({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.red.shade300),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(message,
          style: const TextStyle(fontSize: 12, color: AppColors.rose)),
    );
  }
}

class _TaskBodyState extends State<_TaskBody> {
  TaskStatus? _status;
  List<TaskSubmission> _history = [];
  bool _loading = true;
  String? _loadError;
  bool _busy = false;
  String? _error;
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final api = SubmissionApi(widget.api);
      final results = await Future.wait([
        api.status(widget.materialId),
        api.history(widget.materialId),
      ]);
      if (!mounted) return;
      setState(() {
        _status = results[0] as TaskStatus?;
        _history = results[1] as List<TaskSubmission>;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'Gagal memuat status tugas: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickAndUpload() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (files.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > 10 * 1024 * 1024) {
        throw const FormatException('Ukuran PDF melebihi 10 MB.');
      }
      final sub = SubmissionApi(widget.api);
      final up = await sub.upload(
        filename: file.name,
        mimeType: 'application/pdf',
        kind: 'assignment',
        bytes: bytes,
      );
      await sub.submit(
        materialId: widget.materialId,
        fileId: up.id,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        pathEnrollmentId: widget.pathEnrollmentId,
      );
      await _refresh();
      widget.onSubmitted();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tugas terkumpul. Menunggu nilai instruktur.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message.contains('PATH_LOCKED')
            ? 'Course terkunci di Path ini — selesaikan prasyarat / pilih cabang dulu.'
            : e.message);
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return StateViews.loading('Memuat status tugas…');
    if (_loadError != null) return StateViews.error(_loadError!, _refresh);
    final st = _status;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg +
              MediaQuery.of(context).padding.bottom +
              AppSpacing.sm,
        ),
        children: [
          if (widget.briefDoc != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: RichMaterialText(
                  doc: widget.briefDoc,
                  baseUrl: widget.baseUrl,
                  api: widget.api,
                ),
              ),
            )
          else if (widget.brief.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(widget.brief,
                    style: const TextStyle(height: 1.6)),
              ),
            ),
          if (st != null && st.attempts > 0)
            Card(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(
                    color: st.passed
                        ? Colors.green.shade200
                        : Colors.amber.shade300),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  st.passed
                      ? 'Lulus — nilai terbaik ${st.bestScore ?? '-'} dari ${st.attempts} kiriman.'
                      : 'Menunggu penilaian — ${st.attempts} kiriman${st.graded > 0 ? ' · ${st.graded} dinilai' : ''}.',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              'Terkumpul ≠ lulus — kelulusan dan nilai dibaca dari server.',
              style: AppText.small,
            ),
          ),
          if (_error != null) ...[
            AuthErrorInline(message: _error!),
            const SizedBox(height: AppSpacing.sm),
          ],
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Catatan untuk instruktur (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _busy ? null : _pickAndUpload,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.upload_file),
            label: Text(_history.isEmpty ? 'Pilih PDF & kumpulkan' : 'Kumpulkan revisi (PDF baru)'),
          ),
          if (_history.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Text('Riwayat kiriman',
                style: TextStyle(fontWeight: FontWeight.bold)),
            for (final h in _history)
              ExpansionTile(
                leading:
                    const Icon(Icons.picture_as_pdf, color: Colors.red),
                title: Text(h.originalName ?? 'tugas.pdf',
                    overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${h.status}${h.score != null ? ' · nilai ${h.score}' : ''}'),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (h.feedback != null &&
                              h.feedback!.trim().isNotEmpty) ...[
                            const Text('Feedback instruktur',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(height: AppSpacing.xs),
                            Text(h.feedback!),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                          if (h.rubric != null) ...[
                            const Text('Rubrik penilaian',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                                'Kelengkapan: ${h.rubric!['kelengkapan'] ?? '-'}\n'
                                'Ketepatan isi: ${h.rubric!['ketepatan'] ?? '-'}\n'
                                'Kerapian: ${h.rubric!['kerapian'] ?? '-'}'),
                          ] else if (h.feedback == null ||
                              h.feedback!.trim().isEmpty)
                            const Text('Belum dinilai instruktur.',
                                style: AppText.small),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _TaskBody extends StatefulWidget {
  const _TaskBody({
    required this.api,
    required this.materialId,
    required this.brief,
    required this.onSubmitted,
    this.pathEnrollmentId,
    this.briefDoc,
    required this.baseUrl,
  });

  final ApiClient api;
  final int materialId;
  final String brief;

  /// Dokumen Tiptap brief (bila tersedia) untuk render kaya.
  final Object? briefDoc;
  final String baseUrl;
  final VoidCallback onSubmitted;
  final int? pathEnrollmentId;

  @override
  State<_TaskBody> createState() => _TaskBodyState();
}
