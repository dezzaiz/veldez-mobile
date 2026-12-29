import '../l10n/l10n.dart';
import '../update/update_config.dart' show updateRepo;

/// Build-time app metadata.
abstract final class AppInfo {
  static const version = String.fromEnvironment('DSH_APP_VERSION', defaultValue: '1.0.0+1');

  /// "1.0.0 (1)" for display.
  static String get displayVersion {
    final parts = version.split('+');
    return parts.length == 2 ? '${parts[0]} (${parts[1]})' : version;
  }

  /// App display name across launcher, Recents, notifications, and settings.
  static const name = 'Veldez';

  /// In-app wordmark.
  static const wordmark = 'Veldez';

  static String get disclaimer => appL10n.stateAppDisclaimer;

  static String get slogan => appL10n.appSlogan;

  /// Official Veldez Mobile channels.
  static const officialRepo = updateRepo;
  static const officialRepoHost = 'github.com/$officialRepo';
  static const officialRepoUrl = 'https://github.com/$officialRepo';
  static const officialWebsiteHost = 'veldez.eu.cc';
  static const officialWebsiteUrl = 'https://veldez.eu.cc';

  static const author = 'Veldez';
  static const authorWebsiteHost = 'veldez.eu.cc';
  static const authorWebsiteUrl = 'https://veldez.eu.cc';
  static const authorBilibiliName = '';
  static const authorBilibiliUrl = 'https://veldez.eu.cc';
  static const authorXHandle = '';
  static const authorXUrl = 'https://veldez.eu.cc';
  static const authorGithubUrl = 'https://github.com/dezzaiz';

  static const deepseekPlatform = 'https://veldez.eu.cc';
  static const remoteConsole = 'https://veldez.eu.cc';

  static const remoteProject = 'dezzaiz/veldez-mobile';
  static const remoteProjectUrl = 'https://github.com/$remoteProject';
}
