import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_tokens.dart';

/// Video tertanam untuk materi (paritas web `<iframe>`/`<video>`):
/// - YouTube/Vimeo: [WebViewWidget] memuat URL embed (`webView: true`).
/// - Berkas video langsung (mis. MP4 dari unggahan): `video_player`.
///
/// Audio diputar tertanam ([EmbeddedAudio]) dan PDF ditampilkan
/// tertanam ([EmbeddedPdf]) dari byte yang diunduh lewat ApiClient
/// (mendukung berkas privat ber-auth); tanpa loader byte, pemanggil
/// memakai tile eksternal seperti sebelumnya.
class EmbeddedVideo extends StatelessWidget {
  const EmbeddedVideo({
    super.key,
    required this.src,
    this.title,
    this.webView = false,
    this.onOpenExternal,
  });

  /// URL final: URL embed bila [webView], URL berkas bila tidak.
  final String src;
  final String? title;
  final bool webView;

  /// Cadangan bila pemutar tertanam gagal (mis. "Buka di aplikasi").
  final VoidCallback? onOpenExternal;

  @override
  Widget build(BuildContext context) {
    // Platform WebView belum terpasang (mis. unit test / platform tanpa
    // implementasi): tampilkan tile cadangan yang membuka eksternal,
    // bukan melempar assertion dari WebViewController.
    final player = webView && WebViewPlatform.instance == null
        ? _EmbedUnavailable(onOpenExternal: onOpenExternal)
        : webView
            ? _WebEmbedVideo(key: ValueKey(src), src: src)
            : _FileVideo(src: src, onOpenExternal: onOpenExternal);
    final t = title?.trim();
    if (t == null || t.isEmpty) return player;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        player,
        const SizedBox(height: AppSpacing.xs),
        Text(t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.small),
      ],
    );
  }
}

/// Tile cadangan bila WebView tidak tersedia di platform ini.
class _EmbedUnavailable extends StatelessWidget {
  const _EmbedUnavailable({this.onOpenExternal});

  final VoidCallback? onOpenExternal;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: InkWell(
        onTap: onOpenExternal,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary, AppColors.ink],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Center(
            child: CircleAvatar(
              radius: 28,
              backgroundColor: Colors.black54,
              child: Icon(Icons.play_arrow, color: Colors.white, size: 32),
            ),
          ),
        ),
      ),
    );
  }
}

/// Embed YouTube/Vimeo lewat WebView (paritas iframe web).
class _WebEmbedVideo extends StatefulWidget {
  const _WebEmbedVideo({super.key, required this.src});

  final String src;

  @override
  State<_WebEmbedVideo> createState() => _WebEmbedVideoState();
}

class _WebEmbedVideoState extends State<_WebEmbedVideo> {
  WebViewController? _controller;
  int _progress = 0;
  bool _started = false;

  void _start() {
    if (_started) return;
    setState(() {
      _started = true;
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.src));
    });
  }

  String? get _thumbUrl {
    final m = RegExp(r'youtube\.com/embed/([\w-]{6,})').firstMatch(widget.src);
    final id = m?.group(1);
    return id == null ? null : 'https://img.youtube.com/vi/$id/hqdefault.jpg';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    // Play-first: WebView + beban halaman embed baru dibuat saat diketuk,
    // bukan untuk setiap video di materi panjang.
    if (!_started || controller == null) {
      final thumb = _thumbUrl;
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Semantics(
            button: true,
            label: 'Putar video',
            child: InkWell(
              onTap: _start,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (thumb != null)
                    Image.network(
                      thumb,
                      fit: BoxFit.cover,
                      errorBuilder: (ctx, err, stack) => const _VideoGradient(),
                    )
                  else
                    const _VideoGradient(),
                  const Center(
                    child: CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.play_arrow,
                          color: Colors.white, size: 32),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Stack(
          fit: StackFit.expand,
          children: [
            WebViewWidget(controller: controller),
            if (_progress < 100)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(
                  value: _progress == 0 ? null : _progress / 100,
                  minHeight: 3,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Latar gradien fasad video sebelum diketuk (dipakai WebView & berkas).
class _VideoGradient extends StatelessWidget {
  const _VideoGradient();

  @override
  Widget build(BuildContext context) {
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
}

/// Berkas video langsung via video_player (putar/jeda ketuk).
class _FileVideo extends StatefulWidget {
  const _FileVideo({required this.src, this.onOpenExternal});

  final String src;
  final VoidCallback? onOpenExternal;

  @override
  State<_FileVideo> createState() => _FileVideoState();
}

class _FileVideoState extends State<_FileVideo> {
  VideoPlayerController? _controller;
  Future<void>? _init;
  bool _started = false;
  bool _failed = false;

  void _start() {
    if (_started) return;
    setState(() => _started = true);
    final uri = Uri.tryParse(widget.src);
    if (uri == null) {
      setState(() => _failed = true);
      return;
    }
    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    _init = controller.initialize().catchError((_) {
      if (mounted) setState(() => _failed = true);
    }).whenComplete(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _toggle() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) {
      // Play-first: controller + unduhan video baru dimulai saat diketuk.
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Semantics(
            button: true,
            label: 'Putar video',
            child: InkWell(
              onTap: _start,
              child: const Stack(
                fit: StackFit.expand,
                children: [
                  _VideoGradient(),
                  Center(
                    child: CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.play_arrow,
                          color: Colors.white, size: 32),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final c = _controller;
    if (_failed || c == null) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            const Icon(Icons.videocam_off_outlined,
                color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            const Expanded(
              child: Text('Video tidak dapat diputar di sini.',
                  style: AppText.small),
            ),
            if (widget.onOpenExternal != null)
              TextButton(
                onPressed: widget.onOpenExternal,
                child: const Text('Buka di aplikasi'),
              ),
          ],
        ),
      );
    }
    return AspectRatio(
      aspectRatio: c.value.isInitialized && c.value.aspectRatio > 0
          ? c.value.aspectRatio
          : 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: FutureBuilder<void>(
          future: _init,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done ||
                !c.value.isInitialized) {
              return const ColoredBox(
                color: Colors.black,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return AnimatedBuilder(
              animation: c,
              child: VideoPlayer(c),
              builder: (context, child) => Semantics(
                button: true,
                label: c.value.isPlaying ? 'Jeda video' : 'Putar video',
                child: GestureDetector(
                  onTap: _toggle,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      child!,
                      if (!c.value.isPlaying)
                        const Center(
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.play_arrow,
                                color: Colors.white, size: 32),
                          ),
                        ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: VideoProgressIndicator(
                          c,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xs),
                          colors: const VideoProgressColors(
                            playedColor: AppColors.primary,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.black38,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

String _fmtClock(Duration d) {
  final m = d.inMinutes;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Audio tertanam: byte diunduh lewat [loadBytes] (ber-auth) lalu
/// diputar dari berkas sementara — paritas kontrol `<audio>` web.
class EmbeddedAudio extends StatefulWidget {
  const EmbeddedAudio({
    super.key,
    required this.title,
    required this.loadBytes,
    this.onOpenExternal,
  });

  final String title;
  final Future<Uint8List> Function() loadBytes;
  final VoidCallback? onOpenExternal;

  @override
  State<EmbeddedAudio> createState() => _EmbeddedAudioState();
}

class _EmbeddedAudioState extends State<EmbeddedAudio> {
  final AudioPlayer _player = AudioPlayer();
  bool _busy = false;
  bool _ready = false;
  bool _playing = false;
  bool _failed = false;
  Duration _dur = Duration.zero;
  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  void initState() {
    super.initState();
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() => _playing = s == PlayerState.playing);
    }));
    _subs.add(_player.onDurationChanged.listen((d) {
      if (!mounted) return;
      setState(() => _dur = d);
    }));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!_ready) {
        final bytes = await widget.loadBytes();
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/aristoteles-audio-${bytes.length}.mp3');
        await file.writeAsBytes(bytes, flush: true);
        await _player.setSource(DeviceFileSource(file.path));
        _ready = true;
      }
      if (_playing) {
        await _player.pause();
      } else {
        await _player.resume();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton.filled(
                tooltip: _playing ? 'Jeda' : 'Putar',
                onPressed: _busy ? null : _toggle,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_playing ? Icons.pause : Icons.play_arrow),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong),
              ),
              if (widget.onOpenExternal != null)
                IconButton(
                  onPressed: widget.onOpenExternal,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  tooltip: 'Buka di aplikasi',
                ),
            ],
          ),
          if (_dur > Duration.zero) ...[
            const SizedBox(height: AppSpacing.xs),
            // StreamBuilder: rebuild hanya bilah progres + label waktu,
            // bukan seluruh tile audio pada setiap perubahan posisi.
            StreamBuilder<Duration>(
              stream: _player.onPositionChanged,
              initialData: Duration.zero,
              builder: (context, snap) {
                final pos = snap.data ?? Duration.zero;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LinearProgressIndicator(
                      value: _dur.inMilliseconds == 0
                          ? 0
                          : (pos.inMilliseconds / _dur.inMilliseconds)
                              .clamp(0.0, 1.0),
                      minHeight: 4,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text('${_fmtClock(pos)} / ${_fmtClock(_dur)}',
                        style: AppText.small),
                  ],
                );
              },
            ),
          ],
          if (_failed) ...[
            const SizedBox(height: AppSpacing.xs),
            const Text('Audio tidak dapat diputar di sini.',
                style: AppText.small),
          ],
        ],
      ),
    );
  }
}

/// PDF tertanam dari byte yang diunduh lewat [loadBytes] (ber-auth).
/// Tinggi tetap agar tidak berebut scroll dengan halaman materi.
class EmbeddedPdf extends StatefulWidget {
  const EmbeddedPdf({
    super.key,
    required this.title,
    required this.loadBytes,
    this.onOpenExternal,
    this.height = 460,
  });

  final String title;
  final Future<Uint8List> Function() loadBytes;
  final VoidCallback? onOpenExternal;
  final double height;

  @override
  State<EmbeddedPdf> createState() => _EmbeddedPdfState();
}

class _EmbeddedPdfState extends State<EmbeddedPdf> {
  PdfController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.loadBytes();
      final ctrl = PdfController(document: PdfDocument.openData(bytes));
      if (!mounted) {
        ctrl.dispose();
        return;
      }
      setState(() => _controller = ctrl);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.picture_as_pdf_outlined,
                color: AppColors.rose, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong),
            ),
            if (widget.onOpenExternal != null)
              IconButton(
                onPressed: widget.onOpenExternal,
                icon: const Icon(Icons.open_in_new, size: 18),
                tooltip: 'Buka di aplikasi',
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            height: widget.height,
            color: AppColors.primarySoft,
            child: _failed
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'PDF tidak dapat ditampilkan di sini.'
                        '${widget.onOpenExternal != null ? ' Gunakan tombol buka di aplikasi.' : ''}',
                        textAlign: TextAlign.center,
                        style: AppText.small,
                      ),
                    ),
                  )
                : _controller == null
                    ? const Center(child: CircularProgressIndicator())
                    : PdfView(controller: _controller!),
          ),
        ),
      ],
    );
  }
}
