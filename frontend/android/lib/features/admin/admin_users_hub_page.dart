import 'package:flutter/material.dart';
import '../../core/app_page_route.dart';

import '../../core/api_client.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/section_header.dart';
import 'admin_api.dart';
import 'admin_applications_page.dart';
import 'admin_pages.dart';

/// Tab Pengguna (admin): peserta, instruktur, pengajuan instruktur
/// (dengan badge jumlah menunggu), dan undangan.
class AdminUsersHubPage extends StatefulWidget {
  const AdminUsersHubPage({super.key, required this.api, this.showAppBar = true});

  final ApiClient api;
  final bool showAppBar;

  @override
  State<AdminUsersHubPage> createState() => _AdminUsersHubPageState();
}

class _AdminUsersHubPageState extends State<AdminUsersHubPage> {
  int _pendingApplications = 0;

  @override
  void initState() {
    super.initState();
    _loadBadge();
  }

  Future<void> _loadBadge() async {
    try {
      final res =
          await AdminApi(widget.api).applications(status: 'submitted', limit: 1);
      if (mounted) setState(() => _pendingApplications = res.total);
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
          title: 'Kelola Pengguna',
          subtitle: 'Peserta, instruktur, pengajuan, dan undangan.',
          icon: Icons.people_outlined,
        ),
        const SizedBox(height: AppSpacing.md),
        _menu(
          icon: Icons.school_outlined,
          title: 'Peserta',
          desc: 'Daftar akun peserta platform.',
          onTap: () => _go(AdminUsersPage(api: widget.api, initialRole: 'student')),
        ),
        _menu(
          icon: Icons.school_outlined,
          title: 'Instruktur',
          desc: 'Daftar akun instruktur (termasuk admin).',
          onTap: () => _go(AdminUsersPage(api: widget.api, initialRole: 'teacher')),
        ),
        _menu(
          icon: Icons.rate_review_outlined,
          title: 'Pengajuan Instruktur',
          desc: 'Tinjau, undang, atau tolak permohonan menjadi instruktur.',
          badge: _pendingApplications,
          onTap: () => _go(AdminApplicationsPage(api: widget.api)),
        ),
        _menu(
          icon: Icons.mail_outline,
          title: 'Undangan',
          desc: 'Undang instruktur baru lewat email (token 1× pakai).',
          onTap: () => _go(AdminInvitationsPage(api: widget.api)),
        ),
      ],
    );
    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengguna')),
      body: body,
    );
  }
}
