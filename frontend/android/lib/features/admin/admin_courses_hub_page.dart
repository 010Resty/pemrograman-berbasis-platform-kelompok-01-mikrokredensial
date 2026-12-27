import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/section_header.dart';
import 'admin_api.dart';
import 'admin_categories_page.dart';
import 'admin_course_manage_page.dart';
import 'admin_paths_page.dart';
import 'admin_publish_page.dart';

/// Tab Kursus (admin): pintu ke kelola kursus, kategori, publikasi, dan
/// Learning Path — satu bagian konten pembelajaran.
class AdminCoursesHubPage extends StatefulWidget {
  const AdminCoursesHubPage({super.key, required this.api, this.showAppBar = true});

  final ApiClient api;
  final bool showAppBar;

  @override
  State<AdminCoursesHubPage> createState() => _AdminCoursesHubPageState();
}

class _AdminCoursesHubPageState extends State<AdminCoursesHubPage> {
  int _pendingPublish = 0;

  @override
  void initState() {
    super.initState();
    _loadBadge();
  }

  Future<void> _loadBadge() async {
    try {
      final rows =
          await AdminApi(widget.api).publishRequests(status: 'pending');
      if (mounted) setState(() => _pendingPublish = rows.length);
    } catch (_) {
      // Badge best-effort.
    }
  }

  Future<void> _go(Widget page) async {
    await Navigator.of(context)
        .push(AppPageRoute(builder: (_) => page));
    if (mounted) _loadBadge();
  }

  Widget _menu({
    required IconData icon,
    required String title,
    required String desc,
    required VoidCallback onTap,
    int badge = 0,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, color: AppColors.primary, size: 22),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(desc, style: AppText.small),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: AppColors.warning,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text('$badge',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ),
            const SizedBox(width: AppSpacing.xs),
            const Icon(Icons.arrow_forward_ios,
                size: 16, color: AppColors.muted),
          ],
        ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md + MediaQuery.of(context).padding.bottom + AppSpacing.sm,
      ),
      children: [
        const SectionHeader(
          title: 'Kelola Konten',
          subtitle: 'Kursus, kategori, publikasi, dan Learning Path.',
          icon: Icons.menu_book_outlined,
        ),
        const SizedBox(height: AppSpacing.md),
        _menu(
          icon: Icons.school_outlined,
          title: 'Kursus',
          desc: 'Buat, ubah status, dan hapus kursus platform.',
          onTap: () => _go(AdminCourseManagePage(api: widget.api)),
        ),
        _menu(
          icon: Icons.category_outlined,
          title: 'Kategori',
          desc: 'Kategori resmi untuk dropdown dan filter katalog.',
          onTap: () => _go(AdminCategoriesPage(api: widget.api)),
        ),
        _menu(
          icon: Icons.rocket_launch_outlined,
          title: 'Publikasi Kursus',
          desc: 'Periksa isi kursus lalu setujui atau tolak penerbitan.',
          badge: _pendingPublish,
          onTap: () => _go(AdminPublishPage(api: widget.api)),
        ),
        _menu(
          icon: Icons.route_outlined,
          title: 'Learning Path',
          desc: 'Susun roadmap Graf: lanjutan, cabang, dan titik gabung.',
          onTap: () => _go(AdminPathsPage(api: widget.api)),
        ),
      ],
    );
    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Kursus')),
      body: body,
    );
  }
}
