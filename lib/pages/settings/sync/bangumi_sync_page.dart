import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:mobx/mobx.dart' as mobx;
import 'package:url_launcher/url_launcher.dart';

import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/bean/settings/settings_list.dart';
import 'package:kazumi/bean/widget/content_section.dart';
import 'package:kazumi/bean/widget/split_list_row.dart';
import 'package:kazumi/modules/bangumi/sync_priority.dart';
import 'package:kazumi/pages/settings/sync/sync_settings_widgets.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/services/sync/bangumi_sync_service.dart';

class BangumiSyncPage extends StatefulWidget {
  const BangumiSyncPage({super.key});

  @override
  State<BangumiSyncPage> createState() => _BangumiSyncPageState();
}

class _BangumiSyncPageState extends State<BangumiSyncPage> {
  final _token = TextEditingController(
    text: GStorage.getSetting(SettingsKeys.bangumiAccessToken),
  );
  final _bangumi = BangumiSyncService();
  late final bool _connected = _token.text.trim().isNotEmpty;
  late String? _error = _bangumi.lastError;
  late final mobx.ReactionDisposer _stopWatchingErrors;
  bool _saving = false;
  bool _connecting = false;
  bool _syncing = false;
  String? _syncMessage;
  double? _syncProgress;

  bool get _busy =>
      _saving ||
      _connecting ||
      _syncing ||
      _bangumi.isConnecting ||
      _bangumi.isSyncing;

  @override
  void initState() {
    super.initState();
    _stopWatchingErrors = mobx.reaction((_) => _bangumi.lastError, (error) {
      if (mounted) setState(() => _error = error);
    });
  }

  @override
  void dispose() {
    _stopWatchingErrors();
    _token.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_token.text.trim().isEmpty) {
      setState(() => _error = '请填写 Access Token');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _error = null;
      _syncMessage = null;
    });
    try {
      await _bangumi.saveToken(_token.text);
    } catch (e) {
      _error = '${BangumiSyncService.describeError(e)}。修改未保存';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (_error != null) return;
    KazumiDialog.showToast(message: '已连接 ${_bangumi.username}');
    context.pop();
  }

  Future<void> _ping() async {
    if (_busy) return;
    setState(() {
      _connecting = true;
      _syncMessage = null;
    });
    try {
      await _bangumi.ping();
    } catch (e) {
      if (mounted) {
        setState(() => _syncMessage = BangumiSyncService.describeError(e));
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _sync() async {
    if (_busy) return;
    if (_token.text.trim() !=
        GStorage.getSetting(SettingsKeys.bangumiAccessToken).trim()) {
      setState(() => _syncMessage = '账号信息已修改，请先验证并保存。');
      return;
    }
    setState(() {
      _syncing = true;
      _syncMessage = '正在连接 Bangumi…';
      _syncProgress = null;
    });
    try {
      await _bangumi.syncCollectibles(
        onProgress: (message, current, total) {
          if (!mounted) return;
          setState(() {
            _syncMessage = total > 0 ? '$message · $current / $total' : message;
            _syncProgress = total > 0
                ? (current / total).clamp(0.0, 1.0).toDouble()
                : null;
          });
        },
      );
      if (mounted) setState(() => _syncMessage = null);
    } catch (e) {
      // Prefer the persisted partial count; show any remaining failure.
      if (mounted)
        setState(
          () => _syncMessage = _bangumi.lastSyncReport?.failed == true
              ? null
              : BangumiSyncService.describeError(e),
        );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _getToken() async {
    bool opened;
    try {
      opened = await launchUrl(
        Uri.parse('https://next.bgm.tv/demo/access-token'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      setState(() => _error = '无法打开浏览器，请稍后重试');
    }
  }

  Future<void> _put<T>(SettingKey<T> key, T value) async {
    if (_busy) return;
    await GStorage.putSetting(key, value);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Observer(builder: _buildPage);

  Widget _buildPage(BuildContext context) => SyncPageScaffold(
    title: 'Bangumi',
    subtitle: _bangumi.initialized
        ? _bangumi.username
        : _connected
        ? '尚未验证'
        : '尚未连接',
    canPop: !_busy,
    content: _connected ? _buildOptions() : _buildForm(),
    supporting: _connected ? _buildForm() : null,
    supportingTitle: '授权码',
  );

  Widget _buildOptions() {
    final showToast = GStorage.getSetting(
      SettingsKeys.bangumiImmediateSyncToastEnable,
    );
    final enabled = GStorage.getSetting(SettingsKeys.bangumiSyncEnable);
    final report = _bangumi.lastSyncReport;
    final reportError = report?.error;
    final connectionError = _bangumi.lastError;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        if (report != null && !_busy)
          ListTile(
            leading: Icon(
              report.failed
                  ? Icons.sync_problem_rounded
                  : Icons.check_circle_outline_rounded,
            ),
            title: Text(report.summary),
            subtitle: reportError == null
                ? null
                : Text(reportError, style: TextStyle(color: colors.error)),
          ),
        if (_syncMessage != null)
          Text(
            _syncMessage!,
            style: TextStyle(
              color: _syncing ? colors.onSurfaceVariant : colors.error,
            ),
          ),
        if (_syncing) LinearProgressIndicator(value: _syncProgress),
        if (connectionError != null &&
            !_busy &&
            connectionError != _syncMessage &&
            connectionError != reportError)
          Text(connectionError, style: TextStyle(color: colors.error)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SyncActionButton(
              label: connectionError != null ? '重试连接' : '测试连接',
              icon: Icons.refresh_rounded,
              onPressed: _busy ? null : _ping,
              busy: _connecting,
            ),
            SyncActionButton(
              label: report?.failed == true ? '重试同步追番' : '立即同步追番',
              icon: Icons.sync_rounded,
              onPressed: enabled && !_busy ? _sync : null,
              primary: true,
              busy: _syncing,
            ),
          ],
        ),
        SplitListGroup(
          children: [
            SettingsTile.switchTile(
              title: const Text('同步结果提示'),
              description: const Text('修改追番状态后显示'),
              initialValue: showToast,
              enabled: !_busy,
              onToggle: (value) => _put(
                SettingsKeys.bangumiImmediateSyncToastEnable,
                value ?? !showToast,
              ),
            ),
          ],
        ),
        RadioGroup<BangumiSyncPriority>(
          groupValue: BangumiSyncPriority.fromValue(
            GStorage.getSetting(SettingsKeys.bangumiSyncPriority),
          ),
          onChanged: (value) {
            if (!_busy && value != null) {
              _put(SettingsKeys.bangumiSyncPriority, value.value);
            }
          },
          child: const ContentSection.group(
            title: '状态冲突时',
            children: [
              SettingsTile<BangumiSyncPriority>.radioTile(
                title: Text('保留最近更新'),
                description: Text('比较两边的更新时间'),
                radioValue: BangumiSyncPriority.timeFirst,
              ),
              SettingsTile<BangumiSyncPriority>.radioTile(
                title: Text('保留本机'),
                description: Text('覆盖 Bangumi 上的状态'),
                radioValue: BangumiSyncPriority.localFirst,
              ),
              SettingsTile<BangumiSyncPriority>.radioTile(
                title: Text('保留 Bangumi'),
                description: Text('覆盖本机的状态'),
                radioValue: BangumiSyncPriority.bangumiFirst,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm() => SyncForm(
    fields: [
      SyncTextField(
        controller: _token,
        label: 'Access Token',
        secret: true,
        enabled: !_busy,
        errorText: _error,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _save(),
      ),
    ],
    actions: [
      SyncActionButton(
        label: '获取授权码',
        icon: Icons.open_in_new_rounded,
        onPressed: _busy ? null : _getToken,
      ),
      SyncActionButton(
        label: '验证并保存',
        icon: Icons.check_rounded,
        onPressed: _busy ? null : _save,
        primary: true,
        busy: _saving,
      ),
    ],
  );
}
