import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/browser.dart' as browser;
import '../core/ids.dart';

/// Key of the App's own selected environment: read as the first default, never written here.
const appEnvironmentKey = 'mc_current_env';

/// Key of this client's choice, per user (only the environment UUID is stored).
String environmentKeyFor(String userUuid) =>
    'mnscloud_conversations_env:${userUuid.toLowerCase()}';

class SessionUser {
  const SessionUser({
    required this.uuid,
    required this.email,
    required this.firstName,
    required this.lastName,
  });

  final String uuid;
  final String email;
  final String firstName;
  final String lastName;

  String get displayName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? email : name;
  }

  String get initials {
    final parts = displayName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  /// `user/profile` answer: `{ data: { UserUUID, Email, FirstName, LastName } }`.
  static SessionUser? fromProfile(dynamic body) {
    final data = body is Map ? body['data'] : null;
    if (data is! Map) return null;
    final uuid = data['UserUUID']?.toString();
    if (uuid == null || uuid.isEmpty) return null;
    return SessionUser(
      uuid: uuid,
      email: data['Email']?.toString() ?? '',
      firstName: data['FirstName']?.toString() ?? '',
      lastName: data['LastName']?.toString() ?? '',
    );
  }
}

class EnvironmentAccess {
  const EnvironmentAccess({
    required this.uuid,
    required this.name,
    this.isDefault = false,
    this.taxId,
  });

  final String uuid;
  final String name;
  final bool isDefault;
  final String? taxId;

  /// `user/access` answer: `{ data: { access: [{ EnvironmentUUID, EnvironmentName, ... }] } }`.
  static List<EnvironmentAccess> listFrom(dynamic body) {
    final data = body is Map ? body['data'] : null;
    final access = data is Map ? data['access'] : null;
    if (access is! List) return const [];
    final result = <EnvironmentAccess>[];
    for (final item in access) {
      if (item is! Map) continue;
      final uuid = normalizeUuid(item['EnvironmentUUID']?.toString());
      if (uuid == null) continue;
      result.add(
        EnvironmentAccess(
          uuid: uuid,
          name: item['EnvironmentName']?.toString() ?? '',
          isDefault: (num.tryParse('${item['IsDefault'] ?? 0}') ?? 0) == 1,
          taxId: item['TaxIdDisplay']?.toString(),
        ),
      );
    }
    return result;
  }
}

/// Which environment opens first: the one chosen here for this user, then the App's, then the
/// default of the user, then the first.
EnvironmentAccess? pickEnvironment(
  List<EnvironmentAccess> access, {
  String? remembered,
  String? appChoice,
}) {
  EnvironmentAccess? byUuid(String? uuid) {
    final normalized = normalizeUuid(uuid);
    if (normalized == null) return null;
    for (final item in access) {
      if (item.uuid == normalized) return item;
    }
    return null;
  }

  return byUuid(remembered) ??
      byUuid(appChoice) ??
      access.where((item) => item.isDefault).firstOrNull ??
      access.firstOrNull;
}

enum SessionStatus { loading, ready, signedOut, failed }

/// Session of the App cookie: who is signed in and which environment is selected.
class SessionController extends ChangeNotifier {
  SessionController(this.api);

  final ApiClient api;

  SessionStatus _status = SessionStatus.loading;
  SessionUser? _user;
  List<EnvironmentAccess> _environments = const [];
  EnvironmentAccess? _environment;

  SessionStatus get status => _status;
  SessionUser? get user => _user;
  List<EnvironmentAccess> get environments => _environments;
  EnvironmentAccess? get environment => _environment;

  /// True when the user can choose between environments.
  bool get canSwitchEnvironment => _environments.length > 1;

  /// Checks the session with the App's own endpoint (`user/profile`), then loads the
  /// environments (`user/access`). A 401 sends the browser to the App sign-in.
  Future<void> start() async {
    _status = SessionStatus.loading;
    notifyListeners();
    try {
      final profile = await api.get('user/profile');
      final user = SessionUser.fromProfile(profile);
      if (user == null) throw const ApiException(0, code: 'PROFILE_INVALID');
      final access = EnvironmentAccess.listFrom(await api.get('user/access'));
      _user = user;
      _environments = access;
      _environment = pickEnvironment(
        access,
        remembered: browser.readLocal(environmentKeyFor(user.uuid)),
        appChoice: browser.readLocal(appEnvironmentKey),
      );
      api.environmentUuid = _environment?.uuid;
      _status = SessionStatus.ready;
    } on ApiException catch (error) {
      _status = error.isUnauthorized
          ? SessionStatus.signedOut
          : SessionStatus.failed;
    }
    notifyListeners();
  }

  void selectEnvironment(EnvironmentAccess environment) {
    final user = _user;
    if (user == null || environment.uuid == _environment?.uuid) return;
    browser.writeLocal(environmentKeyFor(user.uuid), environment.uuid);
    _environment = environment;
    api.environmentUuid = environment.uuid;
    notifyListeners();
  }

  Future<void> signOut() => api.signOut();
}
