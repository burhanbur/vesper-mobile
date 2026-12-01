import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_ext.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/widgets/app_hero_card.dart';

class _PackageLicenses {
  final String packageName;
  final List<LicenseEntry> entries;

  const _PackageLicenses({required this.packageName, required this.entries});
}

/// Custom Clean Modern Fintech open-source attribution page replacing Flutter's
/// default unstyled [LicensePage], with search, Indonesian copy, and full
/// Light + Dark Mode support.
class OpenSourceLicensesPage extends StatefulWidget {
  const OpenSourceLicensesPage({super.key});

  @override
  State<OpenSourceLicensesPage> createState() => _OpenSourceLicensesPageState();
}

class _OpenSourceLicensesPageState extends State<OpenSourceLicensesPage> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<_PackageLicenses>> _licensesFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _licensesFuture = _loadLicenses();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<_PackageLicenses>> _loadLicenses() async {
    final grouped = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final pkg in entry.packages) {
        grouped.putIfAbsent(pkg, () => <LicenseEntry>[]).add(entry);
      }
    }
    final list =
        grouped.entries
            .map(
              (e) => _PackageLicenses(packageName: e.key, entries: e.value),
            )
            .toList()
          ..sort(
            (a, b) => a.packageName.toLowerCase().compareTo(
              b.packageName.toLowerCase(),
            ),
          );
    return list;
  }

  void _openDetail(_PackageLicenses pkg) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _PackageLicenseDetailPage(packageLicenses: pkg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(title: const Text('Lisensi Sumber Terbuka')),
      body: FutureBuilder<List<_PackageLicenses>>(
        future: _licensesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: context.brandColor,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Memuat daftar lisensi…',
                    style: TextStyle(
                      fontSize: 13,
                      color: context.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
          }

          final allPackages = snapshot.data ?? const <_PackageLicenses>[];
          final totalLicenses = allPackages.fold<int>(
            0,
            (sum, p) => sum + p.entries.length,
          );
          final q = _query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? allPackages
              : allPackages
                    .where((p) => p.packageName.toLowerCase().contains(q))
                    .toList();

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Branded Vesper Hero Header
                      AppHeroCard(
                        padding: const EdgeInsets.all(18),
                        borderRadius: 24,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Image.asset(
                                    AppAssets.logoBg,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      color: AppColors.primaryLight,
                                      child: const Icon(
                                        Icons.account_balance_wallet_rounded,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Text(
                                            'Vesper',
                                            style: TextStyle(
                                              fontSize: 19,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.16,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: const Text(
                                              'v1.0.0',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      const Text(
                                        'Dibangun dengan Flutter & pustaka open-source',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.sageMuted,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.09),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.verified_outlined,
                                    size: 16,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Atribusi resmi untuk ${allPackages.length} pustaka ($totalLicenses dokumen lisensi)',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white.withValues(
                                          alpha: 0.92,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Search Bar
                      TextField(
                        key: const ValueKey('licenses_search_field'),
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        style: TextStyle(
                          fontSize: 14,
                          color: context.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Cari nama pustaka (mis. flutter, dio)…',
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: context.textSecondary,
                          ),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Hapus pencarian',
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: context.textSecondary,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                        ),
                      ),

                      const SizedBox(height: 14),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            q.isEmpty ? 'Daftar Pustaka' : 'Hasil Pencarian',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                              letterSpacing: -0.2,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.surfaceVariant,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${filtered.length} pustaka',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: context.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (filtered.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 36,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: context.surfaceVariant,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.search_off_rounded,
                              size: 28,
                              color: context.textMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            q.isEmpty
                                ? 'Belum ada data lisensi.'
                                : 'Pustaka "$_query" tidak ditemukan',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final pkg = filtered[index];
                      final count = pkg.entries.length;
                      return Container(
                        decoration: context.cardDecoration(radius: 18),
                        clipBehavior: Clip.antiAlias,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _openDetail(pkg),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: context.brandSoftBg,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Icon(
                                      Icons.code_rounded,
                                      size: 19,
                                      color: context.brandSoftFg,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          pkg.packageName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: context.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$count dokumen lisensi',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: context.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 20,
                                    color: context.textMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PackageLicenseDetailPage extends StatelessWidget {
  final _PackageLicenses packageLicenses;

  const _PackageLicenseDetailPage({required this.packageLicenses});

  @override
  Widget build(BuildContext context) {
    final entries = packageLicenses.entries;
    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(title: Text(packageLicenses.packageName)),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, index) {
          final paragraphs = entries[index].paragraphs.toList();
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: context.cardDecoration(radius: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entries.length > 1) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: context.brandSoftBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Lisensi ${index + 1} dari ${entries.length}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.brandSoftFg,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                for (var i = 0; i < paragraphs.length; i++) ...[
                  Padding(
                    padding: EdgeInsets.only(
                      left: paragraphs[i].indent > 0
                          ? (paragraphs[i].indent * 12.0).clamp(0.0, 48.0)
                          : 0,
                      bottom: i < paragraphs.length - 1 ? 10 : 0,
                    ),
                    child: SelectableText(
                      paragraphs[i].text,
                      textAlign:
                          paragraphs[i].indent == LicenseParagraph.centeredIndent
                          ? TextAlign.center
                          : TextAlign.start,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color:
                            paragraphs[i].indent ==
                                LicenseParagraph.centeredIndent
                            ? context.textPrimary
                            : context.textSecondary,
                        fontWeight:
                            paragraphs[i].indent ==
                                LicenseParagraph.centeredIndent
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
