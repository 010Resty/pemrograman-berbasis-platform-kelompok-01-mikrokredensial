import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../activity/activity_page.dart';
import '../admin/admin_courses_hub_page.dart';
import '../admin/admin_dashboard_page.dart';
import '../admin/admin_pages.dart';
import '../admin/admin_payouts_page.dart';
import '../admin/admin_promo_page.dart';
import '../admin/admin_reports_page.dart';
import '../admin/admin_users_hub_page.dart';
import '../catalog/kursusku_page.dart';
import '../path/path_catalog_page.dart';
import '../instructor/inst_certificates_page.dart';
import '../instructor/instructor_courses_page.dart';
import '../instructor/instructor_dashboard_page.dart';
import '../instructor/instructor_promo_page.dart';
import '../instructor/instructor_revenue_page.dart';
import '../instructor/review_queue_page.dart';
import '../profile/profile_page.dart';
import 'role_home.dart';
import 'student_dashboard.dart';
import 'student_top_bar.dart';

/// Beranda peserta: 5 tab (Beranda, Path, Kursus Saya, Aktivitas, Profil).
/// Tab Path menggantikan Jelajahi/semua kursus satuan — katalog satuan
/// tetap dapat dibuka dari dalam tab Path. Header TopAppBar + bell/dot +
/// avatar.
class StudentHome extends StatelessWidget {
  const StudentHome(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      this.onLogoutAll});

  final ApiClient api;
  final AppUser user;
  final Future<void> Function() onLogout;
  final Future<void> Function()? onLogoutAll;

  @override
  Widget build(BuildContext context) {
    return RoleBottomNavScaffold(
      user: user,
      onLogout: onLogout,
      onLogoutAll: onLogoutAll,
      headerBuilder: (goToTab) => StudentTopBar(
        api: api,
        user: user,
        subtitle: 'Microcredentials',
        onOpenTab: goToTab,
        bellTabIndex: 3,
        profileTabIndex: 4,
      ),
      tabsBuilder: (goToTab) => [
        BottomNavTab(
            label: 'Beranda',
            icon: Icons.home,
            page: StudentDashboard(
                api: api, user: user, onOpenTab: goToTab)),
        BottomNavTab(
            label: 'Path',
            icon: Icons.route_outlined,
            page: PathCatalogPage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Kursus Saya',
            icon: Icons.menu_book,
            page: KursuskuPage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Aktivitas',
            icon: Icons.timeline,
            page: ActivityPage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Profil',
            icon: Icons.account_circle,
            page: ProfilePage(
                api: api,
                showAppBar: false,
                onLogout: onLogout,
                onLogoutAll: onLogoutAll)),
      ],
    );
  }
}

/// Beranda instruktur: 5 tab (Beranda, Kursusku, Penilaian, Sertifikat,
/// Lainnya). Pendapatan, Ajukan Promo, dan Profil berada di dalam Lainnya.
class TeacherHome extends StatelessWidget {
  const TeacherHome(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      this.onLogoutAll});

  final ApiClient api;
  final AppUser user;
  final Future<void> Function() onLogout;
  final Future<void> Function()? onLogoutAll;

  @override
  Widget build(BuildContext context) {
    return RoleBottomNavScaffold(
      user: user,
      onLogout: onLogout,
      onLogoutAll: onLogoutAll,
      headerBuilder: (goToTab) => StudentTopBar(
        api: api,
        user: user,
        subtitle: 'Portal Instruktur',
        onOpenTab: goToTab,
        bellTabIndex: 2,
        profileTabIndex: 4,
        onLogout: onLogout,
        onLogoutAll: onLogoutAll,
      ),
      tabsBuilder: (goToTab) => [
        BottomNavTab(
            label: 'Beranda',
            icon: Icons.dashboard_outlined,
            page: InstructorDashboardPage(
                api: api, user: user, onOpenTab: goToTab)),
        BottomNavTab(
            label: 'Kursusku',
            icon: Icons.menu_book_outlined,
            page: InstructorCoursesPage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Penilaian',
            icon: Icons.fact_check_outlined,
            page: ReviewQueuePage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Sertifikat',
            icon: Icons.workspace_premium_outlined,
            page: InstCertificatesPage(api: api, showAppBar: false)),
        BottomNavTab(
          label: 'Lainnya',
          icon: Icons.grid_view_outlined,
          page: MoreMenuPage(title: 'Lainnya', entries: [
            MoreMenuEntry(
                icon: Icons.payments_outlined,
                title: 'Pendapatan',
                desc: 'Total pendapatan, penarikan, dan riwayat.',
                page: InstructorRevenuePage(api: api)),
            MoreMenuEntry(
                icon: Icons.local_offer_outlined,
                title: 'Ajukan Promo',
                desc: 'Ajukan kursus Anda ke kampanye promo.',
                page: InstructorPromoPage(api: api)),
            MoreMenuEntry(
                icon: Icons.person_outline,
                title: 'Profil Saya',
                desc: 'Lihat dan ubah data diri.',
                page: ProfilePage(
                    api: api,
                    onLogout: onLogout,
                    onLogoutAll: onLogoutAll)),
          ]),
        ),
      ],
    );
  }
}

/// Beranda admin: 5 tab operasional (Beranda, Kursus, Pengguna,
/// Pembayaran, Lainnya berisi Laporan/Voucher/Promo/Bagi Hasil/Profil).
class AdminHome extends StatelessWidget {
  const AdminHome(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout,
      this.onLogoutAll});

  final ApiClient api;
  final AppUser user;
  final Future<void> Function() onLogout;
  final Future<void> Function()? onLogoutAll;

  @override
  Widget build(BuildContext context) {
    return RoleBottomNavScaffold(
      user: user,
      onLogout: onLogout,
      onLogoutAll: onLogoutAll,
      headerBuilder: (goToTab) => StudentTopBar(
        api: api,
        user: user,
        subtitle: 'Portal Admin',
        onOpenTab: goToTab,
        bellTabIndex: 3,
        profileTabIndex: 4,
        onLogout: onLogout,
        onLogoutAll: onLogoutAll,
      ),
      tabsBuilder: (goToTab) => [
        BottomNavTab(
            label: 'Beranda',
            icon: Icons.dashboard_outlined,
            page: AdminDashboardPage(
                api: api, showAppBar: false, onOpenTab: goToTab)),
        BottomNavTab(
            label: 'Kursus',
            icon: Icons.menu_book_outlined,
            page: AdminCoursesHubPage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Pengguna',
            icon: Icons.people_outline,
            page: AdminUsersHubPage(api: api, showAppBar: false)),
        BottomNavTab(
            label: 'Pembayaran',
            icon: Icons.payments_outlined,
            page: AdminPaymentsPage(api: api, showAppBar: false)),
        BottomNavTab(
          label: 'Lainnya',
          icon: Icons.grid_view_outlined,
          page: MoreMenuPage(title: 'Lainnya', entries: [
            MoreMenuEntry(
                icon: Icons.bar_chart_outlined,
                title: 'Laporan',
                desc: 'Ringkasan, tren, dan laporan per kursus.',
                page: AdminReportsPage(api: api)),
            MoreMenuEntry(
                icon: Icons.confirmation_number_outlined,
                title: 'Voucher',
                desc: 'Buat dan kelola voucher kursus.',
                page: AdminVouchersPage(api: api)),
            MoreMenuEntry(
                icon: Icons.local_offer_outlined,
                title: 'Promo',
                desc: 'Kampanye promo dan pengajuan instruktur.',
                page: AdminPromoPage(api: api)),
            MoreMenuEntry(
                icon: Icons.handshake_outlined,
                title: 'Bagi Hasil',
                desc: 'Persentase, minimal penarikan, antrean payout.',
                page: AdminPayoutsPage(api: api)),
            MoreMenuEntry(
                icon: Icons.person_outline,
                title: 'Profil Saya',
                desc: 'Lihat dan ubah data diri.',
                page: ProfilePage(
                    api: api,
                    onLogout: onLogout,
                    onLogoutAll: onLogoutAll)),
          ]),
        ),
      ],
    );
  }
}
