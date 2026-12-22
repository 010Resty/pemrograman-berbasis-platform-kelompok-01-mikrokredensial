import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/file_url.dart';
import '../../theme/app_tokens.dart';

/// Renderer dokumen Tiptap untuk peserta Android (paritas web
/// `MaterialPreview`): heading, paragraf dengan marks (tebal/miring/
/// coret/garis bawah/kode/tautan), daftar, kutipan, blok kode, gambar,
/// embed video (YouTube/Vimeo/berkas), embed audio, dan lampiran PDF.
/// Node media dibuka di browser/aplikasi eksternal via url_launcher.
///
/// [doc] menerima Map JSON Tiptap (atau string JSON-nya).
class RichMaterialText extends StatelessWidget {
  const RichMaterialText({super.key, required this.doc, required this.baseUrl});

  final Object? doc;
  final String baseUrl;

  Map<String, Object?>? get _root {
    final d = doc;
    if (d is Map) return d.cast<String, Object?>();
    if (d is String && d.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(d);
        if (decoded is Map) return decoded.cast<String, Object?>();
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final root = _root;
    if (root == null) return const SizedBox.shrink();
    final blocks = _blocksOf(root['content']);
    if (blocks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          blocks[i],
        ],
      ],
    );
  }

  List<Widget> _blocksOf(Object? content) {
    if (content is! List) return const [];
    final out = <Widget>[];
    for (final raw in content) {
      if (raw is! Map) continue;
      out.addAll(_block(raw.cast<String, Object?>()));
    }
    return out;
  }

  List<Widget> _block(Map<String, Object?> node) {
    final type = '${node['type'] ?? ''}';
    final attrs = node['attrs'] is Map
        ? (node['attrs'] as Map).cast<String, Object?>()
        : <String, Object?>{};
    switch (type) {
      case 'paragraph':
        return _paragraphWidgets(node, AppText.body.copyWith(height: 1.55));
      case 'heading':
        final level = attrs['level'] is int ? attrs['level'] as int : 2;
        final style = switch (level) {
          1 => AppText.display.copyWith(fontSize: 22),
          2 => AppText.title.copyWith(fontSize: 19),
          _ => AppText.section.copyWith(fontSize: 16),
        };
        return _paragraphWidgets(node, style);
      case 'bulletList':
        return [_list(node, ordered: false)];
      case 'orderedList':
        return [_list(node, ordered: true)];
      case 'blockquote':
        return [
          Container(
            padding: const EdgeInsets.only(left: AppSpacing.md),
            decoration: const BoxDecoration(
              border: Border(
                left: BorderSide(color: AppColors.primary, width: 3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _blocksOf(node['content']),
            ),
          ),
        ];
      case 'codeBlock':
        return [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                _plainText(node),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ];
      case 'horizontalRule':
        return [const Divider(height: AppSpacing.lg)];
      case 'image':
        return [_imageBlock(attrs)];
      case 'videoEmbed':
        return [_videoBlock(attrs)];
      case 'audioEmbed':
        return [_audioBlock(attrs)];
      case 'pdfAttachment':
        return [_pdfBlock(attrs)];
      default:
        // Node tak dikenal: tampilkan teksnya agar tidak hilang.
        final text = _plainText(node).trim();
        if (text.isEmpty) return const [];
        return [
          Text(text, style: AppText.body.copyWith(height: 1.55)),
        ];
    }
  }

  /// Paragraf/heading: teks inline menjadi RichText; node media inline
  /// (bila ada) di-flush sebagai blok tersendiri setelah teksnya.
  List<Widget> _paragraphWidgets(Map<String, Object?> node, TextStyle style) {
    final align = switch ('${node['attrs'] is Map ? (node['attrs'] as Map)['textAlign'] ?? '' : ''}') {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      'justify' => TextAlign.justify,
      _ => TextAlign.start,
    };
    final children = node['content'] is List
        ? (node['content'] as List).cast<Object?>()
        : const <Object?>[];
    final out = <Widget>[];
    var spans = <InlineSpan>[];

    void flush() {
      if (spans.isEmpty) return;
      out.add(RichText(
        textAlign: align,
        text: TextSpan(style: style, children: spans),
      ));
      spans = [];
    }

    for (final raw in children) {
      if (raw is! Map) continue;
      final child = raw.cast<String, Object?>();
      final t = '${child['type'] ?? ''}';
      if (t == 'text') {
        spans.addAll(_textSpans(child, style));
      } else if (t == 'hardBreak') {
        spans.add(const TextSpan(text: '\n'));
      } else if (t == 'image' ||
          t == 'videoEmbed' ||
          t == 'audioEmbed' ||
          t == 'pdfAttachment') {
        flush();
        out.addAll(_block(child));
      } else {
        spans.addAll(_textSpans(child, style));
      }
    }
    flush();
    if (out.isEmpty) out.add(const SizedBox(height: AppSpacing.sm));
    return out;
  }

  List<InlineSpan> _textSpans(Map<String, Object?> node, TextStyle base) {
    final text = '${node['text'] ?? ''}';
    if (text.isEmpty) return const [];
    var style = base;
    String? href;
    final marks = node['marks'];
    if (marks is List) {
      for (final raw in marks) {
        if (raw is! Map) continue;
        final mark = raw.cast<String, Object?>();
        switch ('${mark['type'] ?? ''}') {
          case 'bold':
            style = style.copyWith(fontWeight: FontWeight.w700);
          case 'italic':
            style = style.copyWith(fontStyle: FontStyle.italic);
          case 'strike':
            style = style.copyWith(decoration: TextDecoration.lineThrough);
          case 'underline':
            style = style.copyWith(decoration: TextDecoration.underline);
          case 'code':
            style = style.copyWith(
              fontFamily: 'monospace',
              backgroundColor: const Color(0xFFE2E8F0),
            );
          case 'link':
            final attrs = mark['attrs'] is Map
                ? (mark['attrs'] as Map).cast<String, Object?>()
                : const <String, Object?>{};
            href = '${attrs['href'] ?? ''}';
            style = style.copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
            );
        }
      }
    }
    final url = href;
    return [
      TextSpan(
        text: text,
        style: style,
        recognizer: (url != null && url.isNotEmpty)
            ? (TapGestureRecognizer()
              ..onTap = () => _open(url))
            : null,
      ),
    ];
  }

  Widget _list(Map<String, Object?> node, {required bool ordered}) {
    final items = node['content'] is List
        ? (node['content'] as List).cast<Object?>()
        : const <Object?>[];
    final rows = <Widget>[];
    var counter = 1;
    for (final raw in items) {
      if (raw is! Map) continue;
      final item = raw.cast<String, Object?>();
      final marker = ordered ? '${counter++}.' : '•';
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              child: Text(marker,
                  style: AppText.body.copyWith(
                      fontWeight: FontWeight.w700, color: AppColors.primary)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _blocksOf(item['content']),
              ),
            ),
          ],
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  Widget _imageBlock(Map<String, Object?> attrs) {
    final src = '${attrs['src'] ?? ''}';
    final caption = '${attrs['title'] ?? attrs['alt'] ?? ''}'.trim();
    Widget image;
    if (src.startsWith('data:image')) {
      image = _dataImage(src);
    } else {
      final url = resolveAvatarUrl(src, baseUrl) ?? src;
      image = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (ctx, err, stack) => _mediaFallback(
            Icons.image_not_supported_outlined, caption.isEmpty ? 'Gambar materi' : caption),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: image,
        ),
        if (caption.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(caption,
              textAlign: TextAlign.center, style: AppText.small),
        ],
      ],
    );
  }

  Widget _dataImage(String dataUri) {
    try {
      final comma = dataUri.indexOf(',');
      if (comma < 0) return _mediaFallback(Icons.image_outlined, 'Gambar materi');
      final bytes = base64Decode(dataUri.substring(comma + 1));
      return Image.memory(bytes, fit: BoxFit.cover);
    } catch (_) {
      return _mediaFallback(Icons.image_outlined, 'Gambar materi');
    }
  }

  Widget _videoBlock(Map<String, Object?> attrs) {
    final src = '${attrs['src'] ?? ''}';
    final title = '${attrs['title'] ?? 'Video materi'}';
    if (src.isEmpty) return const SizedBox.shrink();
    final yt = youtubeIdFromUrl(src);
    final resolved = resolveAvatarUrl(src, baseUrl) ?? src;
    final thumb = yt != null
        ? 'https://img.youtube.com/vi/$yt/hqdefault.jpg'
        : null;
    return InkWell(
      onTap: () => _open(toEmbedUrl(resolved)),
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumb != null)
              Image.network(
                thumb,
                fit: BoxFit.cover,
                errorBuilder: (ctx, err, stack) => _videoGradient(title),
              )
            else
              _videoGradient(title),
            const Center(
              child: CircleAvatar(
                radius: 28,
                backgroundColor: Colors.black54,
                child: Icon(Icons.play_arrow, color: Colors.white, size: 32),
              ),
            ),
            Positioned(
              left: AppSpacing.md,
              right: AppSpacing.md,
              bottom: AppSpacing.sm,
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _videoGradient(String title) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.ink],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }

  Widget _audioBlock(Map<String, Object?> attrs) {
    final src = '${attrs['src'] ?? ''}';
    final title = '${attrs['title'] ?? 'Audio materi'}';
    if (src.isEmpty) return const SizedBox.shrink();
    final resolved = resolveAvatarUrl(src, baseUrl) ?? src;
    return _mediaTile(
      icon: Icons.headphones_outlined,
      title: title,
      subtitle: 'Ketuk untuk memutar di browser',
      onTap: () => _open(resolved),
    );
  }

  Widget _pdfBlock(Map<String, Object?> attrs) {
    final name = '${attrs['name'] ?? 'lampiran.pdf'}';
    final urlRaw = '${attrs['url'] ?? ''}';
    final size = '${attrs['size'] ?? ''}'.trim();
    if (urlRaw.isEmpty) return const SizedBox.shrink();
    final resolved = resolveAvatarUrl(urlRaw, baseUrl) ?? urlRaw;
    return _mediaTile(
      icon: Icons.picture_as_pdf_outlined,
      iconColor: AppColors.rose,
      title: name,
      subtitle: size.isEmpty ? 'Ketuk untuk membuka PDF' : 'PDF · $size',
      onTap: () => _open(resolved),
    );
  }

  Widget _mediaTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color iconColor = AppColors.primary,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 28),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.bodyStrong),
                    Text(subtitle, style: AppText.small),
                  ],
                ),
              ),
              const Icon(Icons.open_in_new, size: 18, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mediaFallback(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: AppSpacing.sm),
          Flexible(child: Text(label, style: AppText.small)),
        ],
      ),
    );
  }

  String _plainText(Map<String, Object?> node) {
    final buf = StringBuffer();
    void walk(Object? n) {
      if (n is Map) {
        if (n['type'] == 'text') buf.write('${n['text'] ?? ''}');
        final c = n['content'];
        if (c is List) {
          for (final child in c) {
            walk(child);
          }
          if (n['type'] == 'paragraph' || n['type'] == 'codeBlock') {
            buf.write('\n');
          }
        }
      } else if (n is List) {
        for (final child in n) {
          walk(child);
        }
      }
    }

    walk(node);
    return buf.toString();
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Platform tanpa handler: abaikan (tile tetap informatif).
    }
  }
}

/// Ekstrak id YouTube dari URL watch/embed/pendek (paritas web regex).
String? youtubeIdFromUrl(String url) {
  final m = RegExp(r'(?:youtube\.com/(?:watch\?[^#]*v=|embed/)|youtu\.be/)([\w-]{6,})',
          caseSensitive: false)
      .firstMatch(url);
  return m?.group(1);
}

/// Ekstrak id Vimeo dari URL.
String? vimeoIdFromUrl(String url) {
  final m = RegExp(r'vimeo\.com/(\d+)', caseSensitive: false).firstMatch(url);
  return m?.group(1);
}

/// Normalkan URL tonton YouTube/Vimeo menjadi URL embed (paritas web).
String toEmbedUrl(String raw) {
  final url = raw.trim();
  final yt = youtubeIdFromUrl(url);
  if (yt != null) return 'https://www.youtube.com/embed/$yt';
  final vim = vimeoIdFromUrl(url);
  if (vim != null) return 'https://player.vimeo.com/video/$vim';
  return url;
}
