import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../conversations/presentation.dart';
import '../core/api_client.dart';
import 'offline_api.dart';
import 'offline_models.dart';

enum OfflineSettingsFeedback {
  loadFailed,
  revokeFailed,
  policySaved,
  policyInvalid,
  policyConflict,
  policySaveFailed,
}

/// State and actions for Settings › "Dispositivos offline".
class OfflineSettingsController extends ChangeNotifier {
  OfflineSettingsController({
    required this.api,
    this.currentGrantUuid,
    this.currentDeviceId,
    this.onCurrentGrantRevoked,
    this.onPolicyUpdated,
  });

  final OfflineApi api;
  final String? currentGrantUuid;
  final String? currentDeviceId;
  final Future<void> Function()? onCurrentGrantRevoked;
  final Future<void> Function(OfflinePolicy policy)? onPolicyUpdated;

  bool _loading = true;
  bool _loadingAll = false;
  bool _savingPolicy = false;
  bool _disposed = false;
  final Set<String> _revoking = <String>{};

  OfflinePolicy _policy = const OfflinePolicy();
  List<OfflineGrant> _ownGrants = const [];
  List<OfflineGrant> _allGrants = const [];
  int _allTotal = 0;
  String _search = '';
  OfflineSettingsFeedback? _feedback;

  bool get loading => _loading;
  bool get loadingAll => _loadingAll;
  bool get savingPolicy => _savingPolicy;
  OfflinePolicy get policy => _policy;
  bool get canManage => _policy.canManage;
  List<OfflineGrant> get ownGrants => _ownGrants;
  List<OfflineGrant> get allGrants => _allGrants;
  int get allTotal => _allTotal;
  String get search => _search;
  OfflineSettingsFeedback? get feedback => _feedback;

  bool isRevoking(String grantUuid) => _revoking.contains(grantUuid);

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> load() async {
    _loading = true;
    _feedback = null;
    notifyListeners();
    try {
      final results = await Future.wait<Object>([
        api.getPolicy(),
        api.listGrants(scope: 'own'),
      ]);
      if (_disposed) return;
      _policy = results[0] as OfflinePolicy;
      _ownGrants = (results[1] as OfflineGrantsPage).items;
      if (_policy.canManage) {
        await _loadAllGrants();
      }
    } on ApiException {
      if (_disposed) return;
      _feedback = OfflineSettingsFeedback.loadFailed;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> searchAll(String query) async {
    _search = query.trim();
    await _loadAllGrants();
  }

  Future<void> _loadAllGrants() async {
    if (!_policy.canManage) return;
    _loadingAll = true;
    notifyListeners();
    try {
      final page = await api.listGrants(
        scope: 'all',
        search: _search.isEmpty ? null : _search,
      );
      if (_disposed) return;
      _allGrants = page.items;
      _allTotal = page.total;
    } on ApiException {
      if (_disposed) return;
      _feedback = OfflineSettingsFeedback.loadFailed;
    } finally {
      _loadingAll = false;
      notifyListeners();
    }
  }

  Future<void> revoke(OfflineGrant grant) async {
    if (_revoking.contains(grant.uuid)) return;
    _revoking.add(grant.uuid);
    _feedback = null;
    notifyListeners();
    try {
      await api.revokeGrant(grant.uuid);
      if (_disposed) return;
      final isCurrent =
          (currentGrantUuid != null && grant.uuid == currentGrantUuid) ||
          (currentDeviceId != null &&
              grant.deviceId.isNotEmpty &&
              grant.deviceId == currentDeviceId);
      if (isCurrent) {
        await onCurrentGrantRevoked?.call();
      }
      final own = await api.listGrants(scope: 'own');
      if (_disposed) return;
      _ownGrants = own.items;
      if (_policy.canManage) {
        await _loadAllGrants();
      }
    } on ApiException {
      if (_disposed) return;
      _feedback = OfflineSettingsFeedback.revokeFailed;
    } finally {
      _revoking.remove(grant.uuid);
      notifyListeners();
    }
  }

  Future<bool> savePolicy(OfflinePolicy next) async {
    if (_savingPolicy) return false;
    if (!next.isValid) {
      _feedback = OfflineSettingsFeedback.policyInvalid;
      notifyListeners();
      return false;
    }
    _savingPolicy = true;
    _feedback = null;
    notifyListeners();
    try {
      final saved = await api.setPolicy(next);
      if (_disposed) return false;
      _policy = saved.copyWith(canManage: true);
      _feedback = OfflineSettingsFeedback.policySaved;
      await onPolicyUpdated?.call(_policy);
      if (_policy.canManage) {
        final own = await api.listGrants(scope: 'own');
        if (!_disposed) _ownGrants = own.items;
        await _loadAllGrants();
      }
      return true;
    } on ApiException catch (error) {
      if (_disposed) return false;
      if (error.code == conversationConflictCode || error.isConflict) {
        _feedback = OfflineSettingsFeedback.policyConflict;
        try {
          _policy = await api.getPolicy();
        } on ApiException {
          // Keep previous snapshot if reload failed too.
        }
      } else if (error.code == offlinePolicyInvalidCode || error.status == 400) {
        _feedback = OfflineSettingsFeedback.policyInvalid;
      } else {
        _feedback = OfflineSettingsFeedback.policySaveFailed;
      }
      return false;
    } finally {
      _savingPolicy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Settings › "Dispositivos offline": own grants, and (when `canManage`) tenant grants + policy.
class OfflineSettingsPage extends StatefulWidget {
  const OfflineSettingsPage({
    super.key,
    required this.create,
    this.isOffline = false,
  });

  final OfflineSettingsController Function() create;
  final bool isOffline;

  @override
  State<OfflineSettingsPage> createState() => _OfflineSettingsPageState();
}

class _OfflineSettingsPageState extends State<OfflineSettingsPage> {
  late final OfflineSettingsController _controller = widget.create();

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final canManage = _controller.canManage;
        if (!canManage) {
          return Scaffold(
            appBar: AppBar(title: Text(l.offlineDevicesTitle)),
            body: SafeArea(
              child: _bodyWrapper(
                context,
                child: _controller.loading
                    ? const Center(child: CircularProgressIndicator())
                    : _GrantsList(
                        key: const Key('ownGrantsList'),
                        grants: _controller.ownGrants,
                        controller: _controller,
                        showUser: false,
                        offline: widget.isOffline,
                      ),
              ),
            ),
          );
        }
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(l.offlineDevicesTitle),
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(key: const Key('offlineTabMine'), text: l.offlineTabMine),
                  Tab(key: const Key('offlineTabAll'), text: l.offlineTabAll),
                  Tab(
                    key: const Key('offlineTabPolicy'),
                    text: l.offlineTabPolicy,
                  ),
                ],
              ),
            ),
            body: SafeArea(
              child: _controller.loading
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_controller.feedback != null)
                          _FeedbackBanner(feedback: _controller.feedback!),
                        Expanded(
                          child: TabBarView(
                            children: [
                              _centered(
                                _GrantsList(
                                  key: const Key('ownGrantsList'),
                                  grants: _controller.ownGrants,
                                  controller: _controller,
                                  showUser: false,
                                  offline: widget.isOffline,
                                ),
                              ),
                              _centered(
                                _AllGrantsTab(
                                  controller: _controller,
                                  offline: widget.isOffline,
                                ),
                              ),
                              _centered(
                                _PolicyForm(
                                  controller: _controller,
                                  offline: widget.isOffline,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _bodyWrapper(BuildContext context, {required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.feedback != null)
          _FeedbackBanner(feedback: _controller.feedback!),
        Expanded(child: _centered(child)),
      ],
    );
  }

  Widget _centered(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: child,
    ),
  );
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.feedback});

  final OfflineSettingsFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final success = feedback == OfflineSettingsFeedback.policySaved;
    final text = switch (feedback) {
      OfflineSettingsFeedback.loadFailed => l.offlineLoadFailed,
      OfflineSettingsFeedback.revokeFailed => l.offlineGrantRevokeFailed,
      OfflineSettingsFeedback.policySaved => l.offlinePolicySaved,
      OfflineSettingsFeedback.policyInvalid => l.offlinePolicyInvalid,
      OfflineSettingsFeedback.policyConflict => l.offlinePolicyConflict,
      OfflineSettingsFeedback.policySaveFailed => l.offlinePolicySaveFailed,
    };
    return Material(
      key: const Key('offlineSettingsFeedback'),
      color: success ? scheme.primaryContainer : scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          text,
          style: TextStyle(
            color: success
                ? scheme.onPrimaryContainer
                : scheme.onErrorContainer,
          ),
        ),
      ),
    );
  }
}

class _AllGrantsTab extends StatefulWidget {
  const _AllGrantsTab({required this.controller, required this.offline});

  final OfflineSettingsController controller;
  final bool offline;

  @override
  State<_AllGrantsTab> createState() => _AllGrantsTabState();
}

class _AllGrantsTabState extends State<_AllGrantsTab> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.text = widget.controller.search;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(widget.controller.searchAll(value));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            key: const Key('offlineGrantsSearch'),
            controller: _search,
            onChanged: _onChanged,
            onSubmitted: (value) {
              _debounce?.cancel();
              unawaited(widget.controller.searchAll(value));
            },
            decoration: InputDecoration(
              hintText: l.offlineSearchGrants,
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        if (widget.controller.loadingAll) const LinearProgressIndicator(),
        Expanded(
          child: _GrantsList(
            key: const Key('allGrantsList'),
            grants: widget.controller.allGrants,
            controller: widget.controller,
            showUser: true,
            offline: widget.offline,
          ),
        ),
      ],
    );
  }
}

class _GrantsList extends StatelessWidget {
  const _GrantsList({
    super.key,
    required this.grants,
    required this.controller,
    required this.showUser,
    required this.offline,
  });

  final List<OfflineGrant> grants;
  final OfflineSettingsController controller;
  final bool showUser;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (grants.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l.offlineNoGrants, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: grants.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final grant = grants[index];
        final isCurrent =
            (controller.currentGrantUuid != null &&
                grant.uuid == controller.currentGrantUuid) ||
            (controller.currentDeviceId != null &&
                grant.deviceId.isNotEmpty &&
                grant.deviceId == controller.currentDeviceId);
        return _GrantCard(
          grant: grant,
          isCurrent: isCurrent,
          showUser: showUser,
          revoking: controller.isRevoking(grant.uuid),
          offline: offline,
          onRevoke: () => unawaited(controller.revoke(grant)),
        );
      },
    );
  }
}

class _GrantCard extends StatelessWidget {
  const _GrantCard({
    required this.grant,
    required this.isCurrent,
    required this.showUser,
    required this.revoking,
    required this.offline,
    required this.onRevoke,
  });

  final OfflineGrant grant;
  final bool isCurrent;
  final bool showUser;
  final bool revoking;
  final bool offline;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = (grant.deviceLabel ?? '').trim().isEmpty
        ? grant.deviceId
        : grant.deviceLabel!;
    final title = isCurrent ? '$label · ${l.offlineThisDevice}' : label;
    final (stateText, stateBg, stateFg) = switch (grant.state) {
      OfflineGrantState.active => (
        l.offlineGrantStateActive,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      OfflineGrantState.expired => (
        l.offlineGrantStateExpired,
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      OfflineGrantState.revoked => (
        l.offlineGrantStateRevoked,
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return Card(
      key: Key('offlineGrant-${grant.uuid}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.devices_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (showUser &&
                          grant.userName != null &&
                          grant.userName!.isNotEmpty)
                        Text(
                          grant.userName!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  key: Key('offlineGrantState-${grant.uuid}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: stateBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    stateText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: stateFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  l.offlineGrantIssued(formatDateTime(grant.issuedAt)),
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  l.offlineGrantExpires(formatDateTime(grant.expiresAt)),
                  style: theme.textTheme.bodySmall,
                ),
                if (grant.lastSeenAt != null)
                  Text(
                    l.offlineGrantLastSeen(formatDateTime(grant.lastSeenAt)),
                    style: theme.textTheme.bodySmall,
                  ),
                if (grant.rejectedCount > 0)
                  Text(
                    l.offlineGrantRejected(grant.rejectedCount),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
              ],
            ),
            if (grant.state == OfflineGrantState.active) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Tooltip(
                  message: offline ? l.offlineActionDisabled : '',
                  child: OutlinedButton.icon(
                    key: Key('revokeOfflineGrant-${grant.uuid}'),
                    icon: const Icon(Icons.block, size: 16),
                    label: Text(l.offlineGrantRevoke),
                    onPressed: (revoking || offline) ? null : onRevoke,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PolicyForm extends StatefulWidget {
  const _PolicyForm({required this.controller, required this.offline});

  final OfflineSettingsController controller;
  final bool offline;

  @override
  State<_PolicyForm> createState() => _PolicyFormState();
}

class _PolicyFormState extends State<_PolicyForm> {
  late bool _enabled;
  late final TextEditingController _maxConversations;
  late final TextEditingController _maxMessages;
  late final TextEditingController _grantHours;
  late final TextEditingController _outboxMax;
  String? _syncedRevision;

  @override
  void initState() {
    super.initState();
    final p = widget.controller.policy;
    _enabled = p.enabled;
    _maxConversations = TextEditingController(text: '${p.maxConversations}');
    _maxMessages = TextEditingController(
      text: '${p.maxMessagesPerConversation}',
    );
    _grantHours = TextEditingController(text: '${p.grantHours}');
    _outboxMax = TextEditingController(text: '${p.outboxMax}');
    _syncedRevision = p.revision;
    widget.controller.addListener(_syncFromController);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromController);
    _maxConversations.dispose();
    _maxMessages.dispose();
    _grantHours.dispose();
    _outboxMax.dispose();
    super.dispose();
  }

  void _syncFromController() {
    final p = widget.controller.policy;
    if (p.revision != _syncedRevision) {
      setState(() {
        _syncedRevision = p.revision;
        _enabled = p.enabled;
        _maxConversations.text = '${p.maxConversations}';
        _maxMessages.text = '${p.maxMessagesPerConversation}';
        _grantHours.text = '${p.grantHours}';
        _outboxMax.text = '${p.outboxMax}';
      });
    }
  }

  Future<void> _submit() async {
    final maxConv = int.tryParse(_maxConversations.text.trim()) ?? -1;
    final maxMsg = int.tryParse(_maxMessages.text.trim()) ?? -1;
    final hours = int.tryParse(_grantHours.text.trim()) ?? -1;
    final outbox = int.tryParse(_outboxMax.text.trim()) ?? -1;
    final next = widget.controller.policy.copyWith(
      enabled: _enabled,
      maxConversations: maxConv,
      maxMessagesPerConversation: maxMsg,
      grantHours: hours,
      outboxMax: outbox,
    );
    await widget.controller.savePolicy(next);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final busy = widget.controller.savingPolicy || widget.offline;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          key: const Key('policyEnabled'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.offlinePolicyEnabled),
          subtitle: Text(l.offlinePolicyEnabledHelp),
          value: _enabled,
          onChanged: busy ? null : (value) => setState(() => _enabled = value),
        ),
        const SizedBox(height: 12),
        _intField(
          key: const Key('policyMaxConversations'),
          controller: _maxConversations,
          label: l.offlinePolicyMaxConversations,
          enabled: !busy,
        ),
        const SizedBox(height: 12),
        _intField(
          key: const Key('policyMaxMessages'),
          controller: _maxMessages,
          label: l.offlinePolicyMaxMessages,
          enabled: !busy,
        ),
        const SizedBox(height: 12),
        _intField(
          key: const Key('policyGrantHours'),
          controller: _grantHours,
          label: l.offlinePolicyGrantHours,
          enabled: !busy,
        ),
        const SizedBox(height: 12),
        _intField(
          key: const Key('policyOutboxMax'),
          controller: _outboxMax,
          label: l.offlinePolicyOutboxMax,
          enabled: !busy,
        ),
        const SizedBox(height: 20),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Tooltip(
            message: widget.offline ? l.offlineActionDisabled : '',
            child: FilledButton(
              key: const Key('policySave'),
              onPressed: busy ? null : () => unawaited(_submit()),
              child: Text(l.offlinePolicySave),
            ),
          ),
        ),
      ],
    );
  }

  Widget _intField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required bool enabled,
  }) => TextField(
    key: key,
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      isDense: true,
    ),
  );
}
