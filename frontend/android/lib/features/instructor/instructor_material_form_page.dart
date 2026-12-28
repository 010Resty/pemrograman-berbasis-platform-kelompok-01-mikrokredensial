import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/status_chip.dart';
import '../catalog/rich_material_text.dart';
import '../learning/submission_api.dart';
import 'instructor_api.dart';

/// Jenis isi materi untuk editor Android (tanpa editor Tiptap WYSIWYG):
/// teks polos dikonversi ke dokumen Tiptap JSON bentuk yang sama dengan
/// payload web (paragraf `text`), media disematkan sebagai node
/// `image`/`audioEmbed`/`videoEmbed` persis `MaterialEditor.svelte` web,
/// kuis memakai bank soal `PUT /materials/:id/quiz`, tugas memakai brief
/// deskripsi+tujuan+langkah `TaskBriefBuilder` web.
enum _MaterialKind { teks, foto, audio, video, kuis, tugas }

extension _MaterialKindX on _MaterialKind {
  /// Nilai `type` backend. Web instruktur hanya menawarkan
  /// `materi|tugas|kuis`; `foto|audio|video` adalah nilai enum backend
  /// yang sah dan dirender peserta Android dari node dokumen yang sama.
  String get backendType => switch (this) {
        _MaterialKind.teks => 'materi',
        _MaterialKind.foto => 'foto',
        _MaterialKind.audio => 'audio',
        _MaterialKind.video => 'video',
        _MaterialKind.kuis => 'kuis',
        _MaterialKind.tugas => 'tugas',
      };

  String get label => switch (this) {
        _MaterialKind.teks => 'Materi teks',
        _MaterialKind.foto => 'Materi foto',
        _MaterialKind.audio => 'Materi audio',
        _MaterialKind.video => 'Materi video',
        _MaterialKind.kuis => 'Kuis',
        _MaterialKind.tugas => 'Tugas',
      };
}

/// Tambah/ubah materi dalam satu modul kursus yang diampu.
///
/// Ubah materi menghormati K-08: PATCH selalu mengirim
/// `expectedUpdatedAt` (cap server saat halaman dibuka) +
/// `changeSignificance`/`changeReason`; penolakan 409 backend
/// (`MATERIAL_CONFLICT`) ditampilkan apa adanya dan progres peserta
/// tidak pernah dihapus dari sini.
class InstructorMaterialFormPage extends StatefulWidget {
  const InstructorMaterialFormPage({
    super.key,
    required this.api,
    required this.moduleId,
    this.materialId,
    this.courseTitle,
    this.moduleTitle,
    this.position,
  });

  final ApiClient api;
  final int moduleId;

  /// Null = buat materi baru di bawah [moduleId].
  final int? materialId;
  final String? courseTitle;
  final String? moduleTitle;

  /// Urutan materi baru (jumlah materi modul saat ini).
  final int? position;

  @override
  State<InstructorMaterialFormPage> createState() =>
      _InstructorMaterialFormPageState();
}

class _QuestionState {
  _QuestionState({
    String question = '',
    List<String>? options,
    this.answer = 0,
    String explanation = '',
    this.imageUrl = '',
    this.audioUrl = '',
    this.fileUrl = '',
    this.fileName = '',
  })  : questionCtrl = TextEditingController(text: question),
        optionCtrls = [
          for (final o in options ?? const ['', '', '', ''])
            TextEditingController(text: o),
        ],
        explanationCtrl = TextEditingController(text: explanation);

  final TextEditingController questionCtrl;
  final List<TextEditingController> optionCtrls;
  final TextEditingController explanationCtrl;
  int answer;
  String imageUrl;
  String audioUrl;
  String fileUrl;
  String fileName;

  QuizDraftQuestion toDraft() => QuizDraftQuestion(
        question: questionCtrl.text,
        options: [for (final c in optionCtrls) c.text],
        answer: answer,
        explanation: explanationCtrl.text,
        imageUrl: imageUrl.isEmpty ? null : imageUrl,
        audioUrl: audioUrl.isEmpty ? null : audioUrl,
        fileUrl: fileUrl.isEmpty ? null : fileUrl,
        fileName: fileName.isEmpty ? null : fileName,
      );

  void dispose() {
    questionCtrl.dispose();
    explanationCtrl.dispose();
    for (final c in optionCtrls) {
      c.dispose();
    }
  }
}

class _InstructorMaterialFormPageState
    extends State<InstructorMaterialFormPage> {
  final _titleCtrl = TextEditingController();
  final _durationCtrl = TextEditingController(text: '10 mnt');
  final _bodyCtrl = TextEditingController();
  final _mediaUrlCtrl = TextEditingController();
  final _mediaCaptionCtrl = TextEditingController();
  final _passScoreCtrl = TextEditingController(text: '70');
  final _changeReasonCtrl = TextEditingController();

  _MaterialKind _kind = _MaterialKind.teks;
  String _significance = 'ringan';
  String? _expectedUpdatedAt;

  final List<TextEditingController> _objectiveCtrls = [
    TextEditingController(),
  ];
  final List<TextEditingController> _stepCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  final List<_QuestionState> _questions = [_QuestionState()];

  bool _loading = true;
  bool _saving = false;
  bool _mediaBusy = false;
  int? _mediaBusyQuestion;
  String? _loadError;
  String? _saveError;
  int? _saveErrorStatus;
  bool _richDocWarning = false;
  String? _quizNotice;
  int _serverQuizCount = 0;
  List<MaterialChangeRow> _changes = [];
  String? _changesError;

  bool get _isEdit => widget.materialId != null;

  InstructorApi get _inst => InstructorApi(widget.api);

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _loadExisting();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _durationCtrl.dispose();
    _bodyCtrl.dispose();
    _mediaUrlCtrl.dispose();
    _mediaCaptionCtrl.dispose();
    _passScoreCtrl.dispose();
    _changeReasonCtrl.dispose();
    for (final c in _objectiveCtrls) {
      c.dispose();
    }
    for (final c in _stepCtrls) {
      c.dispose();
    }
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  _MaterialKind _kindFromType(String type, String? content) {
    switch (type) {
      case 'kuis':
        return _MaterialKind.kuis;
      case 'tugas':
        return _MaterialKind.tugas;
      case 'foto':
        return _MaterialKind.foto;
      case 'audio':
        return _MaterialKind.audio;
      case 'video':
        return _MaterialKind.video;
      default:
        final media = firstTiptapMedia(content);
        return switch (media?.kind) {
          'image' => _MaterialKind.foto,
          'audio' => _MaterialKind.audio,
          'video' => _MaterialKind.video,
          _ => _MaterialKind.teks,
        };
    }
  }

  void _setListControllers(
    List<TextEditingController> target,
    List<String> values,
  ) {
    for (final c in target) {
      c.dispose();
    }
    target
      ..clear()
      ..addAll([
        for (final v in values.isEmpty ? const [''] : values)
          TextEditingController(text: v),
      ]);
  }

  Future<void> _loadExisting() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final detail = await _inst.materialDetail(widget.materialId!);
      if (!mounted) return;
      final kind = _kindFromType(detail.type, detail.content);
      setState(() {
        _kind = kind;
        _titleCtrl.text = detail.title;
        _durationCtrl.text = detail.duration ?? '';
        _passScoreCtrl.text = '${detail.passScore ?? 70}';
        _expectedUpdatedAt = detail.updatedAt;
      });
      switch (kind) {
        case _MaterialKind.tugas:
          final parts = parseTaskBriefDoc(detail.content);
          setState(() {
            _bodyCtrl.text = parts.brief;
            _setListControllers(
              _objectiveCtrls,
              parts.objectives.isEmpty ? const [''] : parts.objectives,
            );
            _setListControllers(
              _stepCtrls,
              parts.steps.isEmpty
                  ? const ['', '', '', '']
                  : parts.steps,
            );
          });
        case _MaterialKind.kuis:
          await _loadServerQuiz(widget.materialId!);
        case _MaterialKind.foto:
        case _MaterialKind.audio:
        case _MaterialKind.video:
          final media = firstTiptapMedia(detail.content);
          setState(() {
            _richDocWarning = tiptapDocLossyOnPlainTextSave(detail.content);
            _bodyCtrl.text = plainTextFromTiptap(detail.content);
            if (media != null) {
              _mediaUrlCtrl.text = media.src;
              _mediaCaptionCtrl.text = media.label == 'Audio materi' ||
                      media.label == 'Video materi'
                  ? ''
                  : media.label;
            }
          });
        case _MaterialKind.teks:
          setState(() {
            _richDocWarning = tiptapDocLossyOnPlainTextSave(detail.content);
            _bodyCtrl.text = plainTextFromTiptap(detail.content);
          });
      }
      // Riwayat perubahan resmi (K-08) — kegagalannya tidak memblokir form.
      try {
        final changes = await _inst.materialChanges(widget.materialId!);
        if (!mounted) return;
        setState(() {
          _changes = changes;
          _changesError = null;
        });
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() => _changesError = e.message);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Muat soal server ke editor. Backend tidak pernah mengirim kunci
  /// jawaban/pembahasan, jadi kunci dimulai dari opsi pertama dan wajib
  /// ditandai ulang — persis peringatan web `importServerQuiz`.
  Future<void> _loadServerQuiz(int materialId) async {
    try {
      final questions = await _inst.quizQuestions(materialId);
      if (!mounted) return;
      setState(() {
        _serverQuizCount = questions.length;
        _quizNotice = questions.isEmpty
            ? 'Belum ada soal di server. Tekan Simpan untuk mengunggah draf ini.'
            : 'Server menyimpan ${questions.length} soal. Kunci jawaban tidak '
                'dikirim ke perangkat — tandai ulang kunci (ikon radio) '
                'sebelum menyimpan; menyimpan akan mengganti seluruh soal.';
        if (questions.isNotEmpty) {
          for (final q in _questions) {
            q.dispose();
          }
          _questions
            ..clear()
            ..addAll([
              for (final sq in questions)
                _QuestionState(
                  question: sq.questionText,
                  options: [
                    for (final o in sq.options) o.optionText,
                  ],
                  answer: 0,
                  imageUrl: sq.imageUrl ?? '',
                  audioUrl: sq.audioUrl ?? '',
                  fileUrl: sq.fileUrl ?? '',
                  fileName: sq.fileName ?? '',
                ),
            ]);
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverQuizCount = 0;
        _quizNotice =
            'Soal server tidak dapat dimuat: ${e.message} Anda mulai dari '
            'soal kosong — menyimpan akan mengganti seluruh soal di server.';
      });
    }
  }

  // -------------------------------------------------------------------------
  // Media: URL luar (http) atau unggah berkas ke backend. Kind mengikuti
  // web `uploadFile(file, kind)`: foto=`image`, audio=`audio`, PDF=`pdf`;
  // yang disimpan adalah `uploaded.url` (/api/v1/files/:id/content),
  // sama seperti web (bukan fileId untuk node/lampiran).
  // -------------------------------------------------------------------------

  static String _mimeForExtension(String filename, String kind) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (kind == 'image') return 'image/jpeg';
    if (kind == 'audio') return 'audio/mpeg';
    return 'application/pdf';
  }

  Future<({String url, String name})?> _pickAndUpload(String kind) async {
    final extensions = switch (kind) {
      'image' => const ['jpg', 'jpeg', 'png', 'webp', 'gif'],
      'audio' => const ['mp3', 'ogg', 'wav'],
      _ => const ['pdf'],
    };
    final maxBytes = switch (kind) {
      'image' => 4 * 1024 * 1024,
      'audio' => 8 * 1024 * 1024,
      _ => 8 * 1024 * 1024,
    };
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (picked.isEmpty) return null;
    final file = picked.first;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > maxBytes) {
      throw ApiException(
          'Ukuran maksimal ${maxBytes ~/ (1024 * 1024)} MB (batas server).');
    }
    final uploaded = await SubmissionApi(widget.api).upload(
      filename: file.name,
      mimeType: _mimeForExtension(file.name, kind),
      kind: kind,
      bytes: bytes,
    );
    return (url: uploaded.url, name: file.name);
  }

  Future<void> _pickMaterialMedia() async {
    final kind = _kind == _MaterialKind.foto ? 'image' : 'audio';
    setState(() {
      _mediaBusy = true;
      _saveError = null;
    });
    try {
      final result = await _pickAndUpload(kind);
      if (result == null || !mounted) return;
      setState(() {
        _mediaUrlCtrl.text = result.url;
        if (_mediaCaptionCtrl.text.trim().isEmpty) {
          _mediaCaptionCtrl.text = result.name;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e.message);
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _pickQuizMedia(int qi, String kind) async {
    setState(() {
      _mediaBusyQuestion = qi;
      _saveError = null;
    });
    try {
      final result = await _pickAndUpload(kind);
      if (result == null || !mounted) return;
      setState(() {
        final q = _questions[qi];
        switch (kind) {
          case 'image':
            q.imageUrl = result.url;
          case 'audio':
            q.audioUrl = result.url;
          default:
            q.fileUrl = result.url;
            q.fileName = result.name;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saveError = 'Soal ${qi + 1}: ${e.message}');
    } finally {
      if (mounted) setState(() => _mediaBusyQuestion = null);
    }
  }

  bool get _isMediaKind =>
      _kind == _MaterialKind.foto ||
      _kind == _MaterialKind.audio ||
      _kind == _MaterialKind.video;

  String get _mediaUrl => _mediaUrlCtrl.text.trim();

  bool get _mediaUrlValid =>
      _mediaUrl.startsWith('http://') ||
      _mediaUrl.startsWith('https://') ||
      _mediaUrl.startsWith('/api/v1/files/');

  Map<String, Object?> _buildMediaNode() {
    final caption = _mediaCaptionCtrl.text.trim();
    return switch (_kind) {
      _MaterialKind.foto => {
          'type': 'image',
          'attrs': {
            'src': _mediaUrl,
            if (caption.isNotEmpty) 'alt': caption,
          },
        },
      _MaterialKind.audio => {
          'type': 'audioEmbed',
          'attrs': {
            'src': _mediaUrl,
            'title': caption.isEmpty ? 'Audio materi' : caption,
          },
        },
      _MaterialKind.video => {
          'type': 'videoEmbed',
          'attrs': {
            'src': toEmbedUrl(_mediaUrl),
            'title': caption.isEmpty ? 'Video materi' : caption,
          },
        },
      _ => throw StateError('bukan materi media'),
    };
  }

  Map<String, Object?> _buildContentDoc() {
    return switch (_kind) {
      _MaterialKind.teks => tiptapDocFromPlainText(_bodyCtrl.text),
      _MaterialKind.foto ||
      _MaterialKind.audio ||
      _MaterialKind.video =>
        tiptapDocWithMedia(text: _bodyCtrl.text, mediaNode: _buildMediaNode()),
      _MaterialKind.tugas => tiptapTaskDoc(
          brief: _bodyCtrl.text,
          objectives: [for (final c in _objectiveCtrls) c.text],
          steps: [for (final c in _stepCtrls) c.text],
        ),
      _MaterialKind.kuis => {
          'type': 'doc',
          'content': [
            {'type': 'paragraph'},
          ],
        },
    };
  }

  String _formatApiError(ApiException e) {
    final details = (e.errors ?? [])
        .map((x) => '${x.field}: ${x.message}')
        .where((s) => s.trim().isNotEmpty)
        .join('; ');
    return details.isEmpty ? e.message : '${e.message} ($details)';
  }

  Map<String, Object?> _guardedPatch(Map<String, Object?> patch) => {
        ...patch,
        if (_expectedUpdatedAt != null && _expectedUpdatedAt!.isNotEmpty)
          'expectedUpdatedAt': _expectedUpdatedAt,
        'changeSignificance': _significance,
        if (_changeReasonCtrl.text.trim().isNotEmpty)
          'changeReason': _changeReasonCtrl.text.trim().substring(
                0,
                _changeReasonCtrl.text.trim().length > 500
                    ? 500
                    : _changeReasonCtrl.text.trim().length,
              ),
      };

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.length < 3 || title.length > 255) {
      setState(() => _saveError = 'Judul materi 3–255 karakter (aturan server).');
      return;
    }
    if (_richDocWarning &&
        _kind != _MaterialKind.kuis &&
        _kind != _MaterialKind.tugas) {
      final ok = await confirmDialog(
        context,
        title: 'Format kaya akan hilang',
        message:
            'Materi ini memakai format dari editor web. Menyimpan dari Android akan mengubahnya menjadi teks polos (media kedua dan seterusnya ikut hilang). Sunting di web untuk menjaga format — atau tetap simpan bila memang ingin meratakannya.',
        confirmText: 'Tetap simpan',
      );
      if (ok != true) return;
      if (!mounted) return;
    }
    final drafts = [for (final q in _questions) q.toDraft()];
    if (_kind == _MaterialKind.kuis) {
      final err = validateQuizQuestions(
        drafts,
        passScore: _passScoreCtrl.text.trim(),
      );
      if (err != null) {
        setState(() => _saveError = err);
        return;
      }
      if (_isEdit && _serverQuizCount > 0) {
        final ok = await confirmDialog(
          context,
          title: 'Ganti seluruh soal di server?',
          message:
              'Server menyimpan $_serverQuizCount soal. Menyimpan akan mengganti seluruhnya dan tidak bisa dibatalkan.',
          confirmText: 'Ya, ganti semua',
          danger: true,
        );
        if (ok != true) return;
      }
    }
    if (_kind == _MaterialKind.tugas) {
      if (_bodyCtrl.text.trim().isEmpty) {
        setState(() => _saveError = 'Isi deskripsi penugasan terlebih dahulu.');
        return;
      }
      if (!_objectiveCtrls.any((c) => c.text.trim().isNotEmpty)) {
        setState(() => _saveError = 'Isi minimal 1 tujuan penugasan.');
        return;
      }
      if (!_stepCtrls.any((c) => c.text.trim().isNotEmpty)) {
        setState(() => _saveError = 'Isi minimal 1 langkah pengerjaan.');
        return;
      }
    }
    if (_isMediaKind && !_mediaUrlValid) {
      setState(() => _saveError = _kind == _MaterialKind.video
          ? 'URL video harus diawali http:// atau https:// (YouTube, Vimeo, atau MP4).'
          : _kind == _MaterialKind.foto
              ? 'URL gambar harus diawali http:// atau https://.'
              : 'URL audio harus diawali http:// atau https:// (MP3/OGG/WAV).');
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
      _saveErrorStatus = null;
    });
    try {
      final duration = _durationCtrl.text.trim();
      final passScore = normalizePassScore(_passScoreCtrl.text.trim());
      final needsPassScore =
          _kind == _MaterialKind.kuis || _kind == _MaterialKind.tugas;
      if (!_isEdit) {
        final created = await _inst.createMaterial(
          widget.moduleId,
          title: title,
          type: _kind.backendType,
          duration: duration.isEmpty ? null : duration,
          content: jsonEncode(_buildContentDoc()),
          passScore: needsPassScore ? passScore : null,
          position: widget.position ?? 0,
        );
        if (_kind == _MaterialKind.kuis) {
          await _inst.saveQuizSet(created.id, drafts);
        }
      } else if (_kind == _MaterialKind.kuis) {
        // Ganti set soal dulu, lalu judul/ambang dalam PATCH terjaga
        // K-08 — urutan yang sama dengan web `pushQuizToServer`.
        await _inst.saveQuizSet(widget.materialId!, drafts);
        await _inst.patchMaterial(
          widget.materialId!,
          _guardedPatch({
            'title': title,
            'type': _kind.backendType,
            'duration': duration.isEmpty ? null : duration,
            'passScore': passScore,
          }),
        );
      } else {
        await _inst.patchMaterial(
          widget.materialId!,
          _guardedPatch({
            'title': title,
            'type': _kind.backendType,
            'duration': duration.isEmpty ? null : duration,
            'content': jsonEncode(_buildContentDoc()),
            if (needsPassScore) 'passScore': passScore,
          }),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Materi tersimpan.' : 'Materi ditambahkan.')),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saveError = _formatApiError(e);
        _saveErrorStatus = e.httpStatus;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reloadFromServer() async {
    final ok = await confirmDialog(
      context,
      title: 'Muat ulang dari server?',
      message:
          'Isi formulir saat ini akan diganti versi server terbaru. Progres peserta tidak berubah.',
      confirmText: 'Ya, muat ulang',
      danger: true,
    );
    if (ok != true) return;
    await _loadExisting();
  }

  // -------------------------------------------------------------------------
  // Bagian UI
  // -------------------------------------------------------------------------

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      minLines: maxLines == 1 ? null : maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _kindPicker() {
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Jenis materi',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<_MaterialKind>(
          value: _kind,
          isExpanded: true,
          items: [
            for (final k in _MaterialKind.values)
              DropdownMenuItem(value: k, child: Text(k.label)),
          ],
          onChanged: _saving
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _kind = value;
                    _saveError = null;
                    if (value == _MaterialKind.kuis && _questions.isEmpty) {
                      _questions.add(_QuestionState());
                    }
                  });
                },
        ),
      ),
    );
  }

  Widget _mediaSection() {
    final isVideo = _kind == _MaterialKind.video;
    final isFoto = _kind == _MaterialKind.foto;
    final kindLabel = isFoto
        ? 'gambar'
        : _kind == _MaterialKind.audio
            ? 'audio'
            : 'video';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          controller: _mediaUrlCtrl,
          label: 'URL $kindLabel',
          hint: isVideo
              ? 'https://www.youtube.com/watch?v=…'
              : 'https://…',
        ),
        const SizedBox(height: AppSpacing.sm),
        _field(
          controller: _mediaCaptionCtrl,
          label: isFoto
              ? 'Keterangan gambar (opsional)'
              : 'Judul media (opsional)',
          hint: 'cth. Diagram alir bab ini',
        ),
        const SizedBox(height: AppSpacing.sm),
        if (!isVideo)
          OutlinedButton.icon(
            onPressed: _mediaBusy ? null : _pickMaterialMedia,
            icon: _mediaBusy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.upload_file_outlined, size: 18),
            label: Text(_mediaBusy
                ? 'Mengunggah…'
                : 'Pilih berkas ${isFoto ? 'gambar (maks 4 MB)' : 'audio (maks 8 MB)'}'),
          ),
        if (isVideo) ...[
          const Text(
            'Video ditempel sebagai URL YouTube, Vimeo, atau berkas MP4 — '
            'tidak diunggah ke server (sama seperti editor web).',
            style: AppText.small,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _field(
          controller: _bodyCtrl,
          label: 'Teks pendamping (opsional)',
          hint: 'Paragraf pembuka sebelum media…',
          maxLines: 4,
        ),
      ],
    );
  }

  Widget _attachmentButtons(int qi, _QuestionState q) {
    Widget cell({
      required IconData icon,
      required String emptyLabel,
      required String? url,
      required String kind,
      required VoidCallback onRemove,
    }) {
      final busy = _mediaBusyQuestion == qi;
      if (url != null && url.isNotEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.small),
            TextButton(
              onPressed: busy ? null : onRemove,
              child: const Text('Hapus lampiran'),
            ),
          ],
        );
      }
      return OutlinedButton.icon(
        onPressed: busy ? null : () => _pickQuizMedia(qi, kind),
        icon: Icon(icon, size: 16),
        label: Text(busy ? 'Mengunggah…' : emptyLabel),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Lampiran soal (opsional — foto/audio/PDF)',
            style: AppText.caption),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            SizedBox(
              width: 150,
              child: cell(
                icon: Icons.image_outlined,
                emptyLabel: 'Tambah foto',
                url: q.imageUrl,
                kind: 'image',
                onRemove: () => setState(() => q.imageUrl = ''),
              ),
            ),
            SizedBox(
              width: 150,
              child: cell(
                icon: Icons.mic_outlined,
                emptyLabel: 'Tambah audio',
                url: q.audioUrl,
                kind: 'audio',
                onRemove: () => setState(() => q.audioUrl = ''),
              ),
            ),
            SizedBox(
              width: 170,
              child: cell(
                icon: Icons.picture_as_pdf_outlined,
                emptyLabel: q.fileName.isEmpty ? 'Tambah PDF' : q.fileName,
                url: q.fileUrl,
                kind: 'pdf',
                onRemove: () => setState(() {
                  q.fileUrl = '';
                  q.fileName = '';
                }),
              ),
            ),
          ],
        ),
        if (q.fileUrl.isNotEmpty && q.fileName.isNotEmpty)
          Text(q.fileName, style: AppText.small),
      ],
    );
  }

  Widget _quizSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          controller: _passScoreCtrl,
          label: 'Nilai minimum kelulusan (0–100)',
          hint: '70',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Peserta dinyatakan lulus bila nilainya ≥ nilai ini. Standar 70.',
          style: AppText.small,
        ),
        if (_quizNotice != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(_quizNotice!, style: AppText.caption),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        for (var qi = 0; qi < _questions.length; qi++) ...[
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side: BorderSide(color: AppColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.purpleSoft,
                        child: Text('${qi + 1}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.purple)),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text('Soal ${qi + 1}', style: AppText.section),
                      ),
                      IconButton(
                        tooltip: 'Pindah ke atas',
                        onPressed: qi == 0
                            ? null
                            : () => setState(() {
                                  final q = _questions.removeAt(qi);
                                  _questions.insert(qi - 1, q);
                                }),
                        icon: const Icon(Icons.arrow_upward, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Pindah ke bawah',
                        onPressed: qi == _questions.length - 1
                            ? null
                            : () => setState(() {
                                  final q = _questions.removeAt(qi);
                                  _questions.insert(qi + 1, q);
                                }),
                        icon: const Icon(Icons.arrow_downward, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Hapus soal',
                        onPressed: _questions.length <= 1
                            ? null
                            : () => setState(() {
                                  _questions.removeAt(qi).dispose();
                                }),
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: AppColors.rose),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _field(
                    controller: _questions[qi].questionCtrl,
                    label: 'Pertanyaan',
                    hint: 'cth. Apa fungsi utama DOM dalam aplikasi web?',
                    maxLines: 3,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const Text('Opsi jawaban — ketuk radio untuk kunci',
                      style: AppText.caption),
                  const SizedBox(height: AppSpacing.xs),
                  for (var oi = 0;
                      oi < _questions[qi].optionCtrls.length;
                      oi++) ...[
                    Row(
                      children: [
                        IconButton(
                          tooltip:
                              'Kunci jawaban: opsi ${String.fromCharCode(65 + oi)}',
                          onPressed: () => setState(
                              () => _questions[qi].answer = oi),
                          icon: Icon(
                            _questions[qi].answer == oi
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: _questions[qi].answer == oi
                                ? AppColors.warning
                                : AppColors.muted,
                          ),
                        ),
                        SizedBox(
                          width: 24,
                          child: Text(String.fromCharCode(65 + oi),
                              style: AppText.bodyStrong),
                        ),
                        Expanded(
                          child: _field(
                            controller: _questions[qi].optionCtrls[oi],
                            label: 'Opsi ${String.fromCharCode(65 + oi)}',
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus opsi',
                          onPressed: _questions[qi].optionCtrls.length <= 2
                              ? null
                              : () => setState(() {
                                    final removed =
                                        _questions[qi].optionCtrls.removeAt(oi);
                                    removed.dispose();
                                    if (_questions[qi].answer >=
                                        _questions[qi].optionCtrls.length) {
                                      _questions[qi].answer = 0;
                                    }
                                  }),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ],
                    ),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _questions[qi].optionCtrls.length >= 10
                          ? null
                          : () => setState(() => _questions[qi]
                              .optionCtrls
                              .add(TextEditingController())),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Tambah opsi'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _field(
                    controller: _questions[qi].explanationCtrl,
                    label: 'Pembahasan (opsional)',
                    hint: 'Kenapa jawaban itu benar?',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _attachmentButtons(qi, _questions[qi]),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        OutlinedButton.icon(
          onPressed: () => setState(() => _questions.add(_QuestionState())),
          icon: const Icon(Icons.add, size: 18),
          label: Text('Tambah Soal ${_questions.length + 1}'),
        ),
      ],
    );
  }

  Widget _taskListRows(
    List<TextEditingController> ctrls, {
    required String labelPrefix,
    bool numbered = false,
    required void Function(int index) onRemove,
    required void Function(int index, int dir) onMove,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < ctrls.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(numbered ? '${i + 1}.' : '•',
                      style: AppText.bodyStrong),
                ),
                Expanded(
                  child: _field(
                    controller: ctrls[i],
                    label: '$labelPrefix ${i + 1}',
                  ),
                ),
                if (numbered) ...[
                  IconButton(
                    tooltip: 'Pindah ke atas',
                    onPressed: i == 0 ? null : () => onMove(i, -1),
                    icon: const Icon(Icons.arrow_upward, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Pindah ke bawah',
                    onPressed:
                        i == ctrls.length - 1 ? null : () => onMove(i, 1),
                    icon: const Icon(Icons.arrow_downward, size: 18),
                  ),
                ],
                IconButton(
                  tooltip: 'Hapus',
                  onPressed: ctrls.length <= 1 ? null : () => onRemove(i),
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: AppColors.rose),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _moveInList(List<TextEditingController> ctrls, int i, int dir) {
    setState(() {
      final target = i + dir;
      if (target < 0 || target >= ctrls.length) return;
      final tmp = ctrls[i];
      ctrls[i] = ctrls[target];
      ctrls[target] = tmp;
    });
  }

  void _removeFromList(List<TextEditingController> ctrls, int i) {
    setState(() => ctrls.removeAt(i).dispose());
  }

  Widget _taskSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('1 · Deskripsi penugasan', style: AppText.section),
        const SizedBox(height: AppSpacing.sm),
        _field(
          controller: _bodyCtrl,
          label: 'Instruksi tugas',
          hint: 'Jelaskan tugas yang harus dikumpulkan peserta…',
          maxLines: 5,
        ),
        const SizedBox(height: AppSpacing.md),
        const Text('2 · Tujuan penugasan', style: AppText.section),
        const SizedBox(height: AppSpacing.sm),
        _taskListRows(
          _objectiveCtrls,
          labelPrefix: 'Kompetensi',
          onRemove: (i) => _removeFromList(_objectiveCtrls, i),
          onMove: (i, dir) => _moveInList(_objectiveCtrls, i, dir),
        ),
        OutlinedButton.icon(
          onPressed: () =>
              setState(() => _objectiveCtrls.add(TextEditingController())),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Tambah Tujuan'),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text('3 · Langkah pengerjaan', style: AppText.section),
        const SizedBox(height: AppSpacing.sm),
        _taskListRows(
          _stepCtrls,
          labelPrefix: 'Langkah',
          numbered: true,
          onRemove: (i) => _removeFromList(_stepCtrls, i),
          onMove: (i, dir) => _moveInList(_stepCtrls, i, dir),
        ),
        OutlinedButton.icon(
          onPressed: () =>
              setState(() => _stepCtrls.add(TextEditingController())),
          icon: const Icon(Icons.add, size: 16),
          label: Text('Tambah Langkah ${_stepCtrls.length + 1}'),
        ),
        const SizedBox(height: AppSpacing.md),
        _field(
          controller: _passScoreCtrl,
          label: 'Ambang nilai tugas (0–100)',
          hint: '70',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.successSoft,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('4 · Rubrik penilaian (tetap)',
                  style: AppText.bodyStrong),
              SizedBox(height: AppSpacing.xs),
              Text(
                'Kelengkapan · Ketepatan isi · Kerapian (masing-masing 0–100). '
                'Nilai akhir = rata-rata ketiga kriteria; rubrik seragam '
                'dan tidak diubah per tugas. Peserta mengumpulkan PDF '
                '(maks 10 MB) dan boleh merevisi tanpa batas.',
                style: AppText.caption,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _significanceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Jenis perubahan (K-08)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _significance,
              isExpanded: true,
              items: const [
                DropdownMenuItem(
                    value: 'ringan',
                    child: Text('Ringan — typo/format/sampul/judul')),
                DropdownMenuItem(
                    value: 'penting',
                    child: Text('Penting — isi kuis/tugas/ambang')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _significance = v);
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _field(
          controller: _changeReasonCtrl,
          label: 'Alasan perubahan (opsional, tercatat resmi)',
          hint: 'cth. Perbaiki kunci jawaban soal 3',
          maxLength: 500,
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Mengubah materi tidak menghapus progres peserta yang sudah '
          'tercatat (K-08).',
          style: AppText.small,
        ),
      ],
    );
  }

  String _changeActionLabel(String action) => switch (action) {
        'curriculum.material.create' => 'Dibuat',
        'curriculum.material.update' => 'Diubah',
        'curriculum.material.delete' => 'Dihapus',
        _ => action.replaceAll(RegExp(r'^curriculum\.(material|module)\.'), ''),
      };

  Widget _changesSection() {
    if (!_isEdit) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Riwayat perubahan resmi', style: AppText.section),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Tercatat di server setiap kali materi disimpan — siapa, kapan, bagian apa, seberapa penting.',
          style: AppText.small,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_changesError != null)
          Text(_changesError!, style: const TextStyle(color: AppColors.rose))
        else if (_changes.isEmpty)
          const Text('Belum ada perubahan tercatat untuk materi ini.',
              style: AppText.small)
        else
          for (final c in _changes)
            Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(color: AppColors.border),
              ),
              child: ListTile(
                dense: true,
                title: Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(_changeActionLabel(c.action),
                        style: AppText.bodyStrong),
                    if (c.metadata?.significance != null)
                      StatusChip(
                        label: c.metadata!.significance!,
                        tone: c.metadata!.significance == 'penting'
                            ? StatusTone.danger
                            : StatusTone.neutral,
                      ),
                  ],
                ),
                subtitle: Text(
                  '${c.actorName ?? 'Sistem'} · ${formatDateTime(c.createdAt)}'
                  '${c.metadata != null && c.metadata!.changed.isNotEmpty ? '\nubah: ${c.metadata!.changed.join(', ')}' : ''}'
                  '${c.metadata?.reason != null ? '\n“${c.metadata!.reason}”' : ''}',
                  style: AppText.small,
                ),
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Ubah Materi' : 'Tambah Materi'),
      ),
      body: _loading
          ? StateViews.loading('Memuat materi…')
          : _loadError != null
              ? StateViews.error(_loadError!, _loadExisting)
              : ListView(
                  padding: pagePadding(context),
                  children: [
                    if (widget.courseTitle != null ||
                        widget.moduleTitle != null) ...[
                      Text(
                        [
                          if (widget.courseTitle != null) widget.courseTitle!,
                          if (widget.moduleTitle != null) widget.moduleTitle!,
                        ].join(' · '),
                        style: AppText.caption,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    _field(
                      controller: _titleCtrl,
                      label: 'Judul materi',
                      hint: 'cth. Pengenalan HTML5',
                      maxLength: 255,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _kindPicker(),
                    const SizedBox(height: AppSpacing.md),
                    _field(
                      controller: _durationCtrl,
                      label: 'Durasi (opsional)',
                      hint: '10 mnt',
                      maxLength: 50,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_richDocWarning) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.warningSoft,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                              color: AppColors.warning.withValues(alpha: 0.3)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.warning_amber_outlined,
                                size: 18, color: AppColors.warning),
                            SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Materi ini berformat kaya dari editor web. Menyimpan dari Android akan mengubahnya menjadi teks polos. Sunting di web untuk menjaga format.',
                                style: AppText.small,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    switch (_kind) {
                      _MaterialKind.teks => _field(
                          controller: _bodyCtrl,
                          label: 'Isi materi (teks polos)',
                          hint:
                              'Editor Android memakai teks polos — setiap baris kosong menjadi paragraf baru. Format kaya tetap bisa disunting dari editor web.',
                          maxLines: 8,
                        ),
                      _MaterialKind.foto ||
                      _MaterialKind.audio ||
                      _MaterialKind.video =>
                        _mediaSection(),
                      _MaterialKind.kuis => _quizSection(),
                      _MaterialKind.tugas => _taskSection(),
                    },
                    if (_isEdit) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _significanceSection(),
                    ],
                    if (_saveError != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.roseSoft,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_saveError!,
                                style: const TextStyle(
                                    color: AppColors.rose,
                                    fontWeight: FontWeight.w600)),
                            if (_saveErrorStatus == 409) ...[
                              const SizedBox(height: AppSpacing.sm),
                              OutlinedButton.icon(
                                onPressed: _saving ? null : _reloadFromServer,
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Muat ulang dari server'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(_saving ? 'Menyimpan…' : 'Simpan'),
                    ),
                    if (_kind == _MaterialKind.teks ||
                        _isMediaKind ||
                        _kind == _MaterialKind.tugas) ...[
                      const SizedBox(height: AppSpacing.lg),
                      ExpansionTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          side: BorderSide(color: AppColors.border),
                        ),
                        title: const Text('Pratinjau peserta'),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: _isMediaKind && !_mediaUrlValid
                                ? const Text(
                                    'Pratinjau media muncul setelah URL/berkas media valid.',
                                    style: AppText.small)
                                : RichMaterialText(
                                    doc: _buildContentDoc(),
                                    baseUrl: widget.api.baseUrl,
                                  ),
                          ),
                        ],
                      ),
                    ],
                    if (_isEdit) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _changesSection(),
                    ],
                  ],
                ),
    );
  }
}
