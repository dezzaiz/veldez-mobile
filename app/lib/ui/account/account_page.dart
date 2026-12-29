import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/l10n.dart';
import '../../state/balance_state.dart';
import '../../state/settings_state.dart';
import '../../state/veldez_api.dart';
import '../common/app_dialog.dart';
import '../common/brief_notice.dart';
import '../common/overview_card.dart';
import '../onboarding/api_key_page.dart';
import '../settings/settings_widgets.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

/// Veldez API Key & Quota page (`GET https://veldez.eu.cc/api/me`).
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(balanceProvider.notifier).refresh());
    });
  }

  Future<void> _openDashboard() async {
    final uri = Uri.parse(veldezOrigin);
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    if (!mounted) return;
    showBriefNotice(context, 'Tidak dapat membuka browser');
  }

  Future<void> _removeKey() async {
    final colors = DshColors.of(context);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Hapus Veldez API Key?'),
        content: const Text('Key akan dihapus dari perangkat ini. Kamu bisa memasukkannya kembali kapan saja.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger, foregroundColor: colors.onDanger),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(settingsProvider.notifier).setApiKey('');
    await ref.read(settingsProvider.notifier).removeProviderKey(veldezRouteId);
    ref.invalidate(balanceProvider);
    if (mounted) showBriefNotice(context, 'API key dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final balance = ref.watch(balanceProvider);
    final info = balance.balance;
    final colors = DshColors.of(context);
    final hasKey = settings.hasApiKey;
    final used = info?.used ?? 0;
    final limit = info?.limit ?? 0;
    final ratio = limit > 0 ? (used / limit).clamp(0.0, 1.0).toDouble() : 0.0;

    return AppPage.list(
      title: 'Veldez API',
      actions: [
        if (hasKey)
          GlassIconButton(
            icon: AppIcons.refresh,
            tooltip: 'Refresh kuota',
            onPressed: () {
              ref.invalidate(balanceProvider);
              unawaited(ref.read(balanceProvider.notifier).refresh());
            },
          ),
      ],
      children: [
        OverviewCard(
          leading: const OverviewGlyph(AppIcons.apiKey),
          title: Text(hasKey ? (info?.keyName ?? 'Veldez API Key') : 'Belum ada API Key'),
          subtitle: Text(
            !hasKey
                ? 'Masukkan API key dari veldez.eu.cc'
                : balance.status == BalanceStatus.invalidKey
                ? 'API Key tidak valid atau nonaktif'
                : info != null
                ? info.quotaSummary
                : maskApiKey(settings.apiKey),
            style: balance.status == BalanceStatus.invalidKey ? TextStyle(color: colors.danger) : null,
          ),
        ),
        if (hasKey && info != null && limit > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                color: ratio > 0.9 ? colors.warning : Theme.of(context).colorScheme.primary,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
          ),
        if (hasKey)
          SettingsSection(
            title: 'Informasi Key',
            children: [
              SettingsTile(
                title: 'Endpoint',
                value: const Text('veldez.eu.cc'),
                chevron: false,
              ),
              SettingsTile(
                title: 'API Key',
                value: Text(maskApiKey(settings.apiKey), style: AppType.monoLabel(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                chevron: false,
              ),
              if (info?.keyName != null)
                SettingsTile(
                  title: 'Nama Key',
                  value: Text(info!.keyName!),
                  chevron: false,
                ),
              if (info != null && info.isVeldezQuota)
                SettingsTile(
                  title: 'Kuota Terpakai',
                  value: Text(limit > 0 ? '$used / $limit' : '$used'),
                  chevron: false,
                ),
              if (info?.exp != null)
                SettingsTile(
                  title: 'Kedaluwarsa',
                  value: Text(info!.exp!),
                  chevron: false,
                ),
            ],
          ),
        SettingsSection(
          title: 'Aksi',
          children: [
            SettingsTile(
              icon: AppIcons.apiKey,
              title: hasKey ? 'Ganti API Key' : 'Masukkan API Key',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ApiKeyPage(onboarding: false)),
              ),
            ),
            SettingsTile(
              icon: AppIcons.openExternal,
              title: 'Buka Dashboard Veldez',
              subtitle: 'veldez.eu.cc',
              onTap: _openDashboard,
            ),
            if (hasKey)
              SettingsTile(
                icon: AppIcons.delete,
                title: 'Hapus API Key',
                danger: true,
                chevron: false,
                onTap: _removeKey,
              ),
          ],
        ),
      ],
    );
  }
}
