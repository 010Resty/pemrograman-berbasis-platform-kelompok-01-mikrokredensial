import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../shared_ui.dart';
import '../../theme/app_tokens.dart';
import '../payment/path_payment_page.dart';
import 'path_api.dart';
import 'path_detail_page.dart';

/// Katalog Learning Path: daftar paket published + harga + status milik.
/// Titik masuk pembelian paket (lihat [PathDetailPage] -> [PathPaymentPage]).
class PathCatalogPage extends StatefulWidget {
  const PathCatalogPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<PathCatalogPage> createState() => _PathCatalogPageState();
}

class _PathCatalogPageState extends State<PathCatalogPage> {
  List<PathSummary> _paths = [];
  bool _loading = true;
  String? _error;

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
      final rows = await PathApi(widget.api).list();
      if (!mounted) return;
      setState(() {
        _paths = rows.where((p) => p.status == 'published').toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(PathSummary p) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PathDetailPage(api: widget.api, pathId: p.id)),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Learning Path')),
      body: _loading
          ? StateViews.loading('Memuat katalog Path…')
          : _error != null
              ? StateViews.error(_error!, _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _paths.isEmpty
                      ? ListView(children: [
                          StateViews.empty('Belum ada Path', 'Path published akan tampil di sini.')
                        ])
                      : ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: _paths.length,
                          separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.md),
                          itemBuilder: (ctx, i) {
                            final p = _paths[i];
                            final free = p.priceNominal <= 0;
                            return Card(
                              child: ListTile(
                                leading: const Icon(Icons.route_outlined),
                                title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text('${p.slug} · ${free ? 'GRATIS' : p.priceLabel}'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _open(p),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
