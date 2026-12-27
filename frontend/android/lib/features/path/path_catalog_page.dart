import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../catalog/catalog_page.dart';
import 'path_api.dart';
import 'path_card.dart';
import 'path_detail_page.dart';
import 'path_models.dart';

/// Katalog Learning Path peserta: Path saya (terdaftar) + katalog Path
/// terbit. Pengganti tab Jelajahi (semua kursus satuan) — katalog satuan
/// tetap dapat dibuka lewat tombol di bawah daftar.
class PathCatalogPage extends StatefulWidget {
  const PathCatalogPage({super.key, required this.api, this.showAppBar = true});

  final ApiClient api;

  /// False bila dipakai sebagai tab (header global sudah ada).
  final bool showAppBar;

  @override
  State<PathCatalogPage> createState() => _PathCatalogPageState();
}

class _PathCatalogPageState extends State<PathCatalogPage> {
  List<PathSummary> _paths = [];
  List<MyPathEnrollment> _mine = [];
  final Map<int, double> _mineProgress = {};
  bool _loading = true;
  String? _error;
  String _query = '';

  List<PathSummary> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _paths;
    return _paths
        .where((p) =>
            p.title.toLowerCase().contains(q) ||
            p.slug.toLowerCase().contains(q))
        .toList();
  }

  List<PathSummary> get _myPaths {
    final ids = _mine.map((e) => e.pathId).toSet();
    return _filtered.where((p) => ids.contains(p.id)).toList();
  }

  List<PathSummary> get _catalogPaths {
    final ids = _mine.map((e) => e.pathId).toSet();
    return _filtered.where((p) => !ids.contains(p.id)).toList();
  }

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
      final api = PathApi(widget.api);
      final results = await Future.wait([
        api.list(),
        api.myEnrollments().catchError((_) => <MyPathEnrollment>[]),
      ]);
      if (!mounted) return;
      final paths =
          (results[0] as List<PathSummary>).where((p) => p.status == 'published').toList();
      final mine = results[1] as List<MyPathEnrollment>;
      setState(() {
        _paths = paths;
        _mine = mine;
      });
      // Progres Path saya (best-effort, paralel).
      if (mine.isNotEmpty) {
        final progResults = await Future.wait(mine.map((e) async {
          try {
            final pr = await api.progress(e.pathId);
            return MapEntry(e.pathId, pr.percent);
          } catch (_) {
            return MapEntry(e.pathId, 0.0);
          }
        }));
        if (!mounted) return;
        setState(() {
          _mineProgress
            ..clear()
            ..addEntries(progResults);
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(PathSummary p) async {
    await Navigator.of(context).push(
      AppPageRoute(
          builder: (_) => PathDetailPage(api: widget.api, pathId: p.id)),
    );
    if (mounted) _load();
  }

  void _openStandaloneCatalog() {
    Navigator.of(context).push(
      AppPageRoute(builder: (_) => CatalogPage(api: widget.api)),
    );
  }

  Widget _pathCard(PathSummary p, {required bool mine}) {
    return PathCard(
      summary: p,
      imageUrl: pathCoverUrl(p.coverImage, widget.api.baseUrl),
      badge: mine ? 'Path Saya' : null,
      progress: mine ? (_mineProgress[p.id] ?? 0) : null,
      progressLabel: mine ? 'Progres Path' : null,
      onTap: () => _open(p),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? StateViews.loading('Memuat katalog Path…')
        : _error != null
            ? StateViews.error(_error!, _load)
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md +
                        MediaQuery.of(context).padding.bottom +
                        AppSpacing.sm,
                  ),
                  children: [
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: 'Cari judul atau slug Path…',
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.lg),
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.lg),
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_myPaths.isNotEmpty) ...[
                      const Text('Path Saya', style: AppText.section),
                      const SizedBox(height: AppSpacing.sm),
                      for (final p in _myPaths) ...[
                        _pathCard(p, mine: true),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    ],
                    Text(
                        _myPaths.isNotEmpty
                            ? 'Katalog Learning Path'
                            : 'Learning Path',
                        style: AppText.section),
                    const SizedBox(height: AppSpacing.sm),
                    if (_catalogPaths.isEmpty)
                      StateViews.empty(
                        _paths.isEmpty
                            ? 'Belum ada Path terbit'
                            : 'Tidak ada hasil',
                        _paths.isEmpty
                            ? 'Path yang diterbitkan admin akan tampil di sini.'
                            : 'Coba kata kunci pencarian lain.',
                        icon: Icons.route_outlined,
                      )
                    else
                      for (final p in _catalogPaths) ...[
                        _pathCard(p, mine: false),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    OutlinedButton.icon(
                      onPressed: _openStandaloneCatalog,
                      icon: const Icon(Icons.library_books_outlined),
                      label: const Text('Jelajahi kursus satuan'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ],
                ),
              );
    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Learning Path')),
      body: body,
    );
  }
}
