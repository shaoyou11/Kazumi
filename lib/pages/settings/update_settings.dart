import 'dart:io';

import 'package:kazumi/services/update/kazumit_update.dart';
import 'package:flutter/material.dart';

import 'package:kazumi/bean/settings/settings_list.dart';
import 'package:kazumi/services/storage/storage.dart';

class UpdateSettingsPage extends StatefulWidget {
  const UpdateSettingsPage({super.key});

  @override
  State<UpdateSettingsPage> createState() => _UpdateSettingsPageState();
}

class _UpdateSettingsPageState extends State<UpdateSettingsPage> {
  bool _autoUpdate = GStorage.getSetting(SettingsKeys.autoUpdate);
  bool _pluginUpdate = GStorage.getSetting(
    SettingsKeys.checkPluginUpdateOnStartup,
  );

  @override
  Widget build(BuildContext context) => SettingsListPage(
    title: '更新',
    sections: [
      SettingsSection(
        tiles: [
          if (Platform.isIOS)
            SettingsTile(
              title: const Text('签名更新入口'),
              description: const Text('NAS 检查并签名；在“关于”中打开新版安装页面'),
              onPressed: (_) => KazumiTUpdate.configure(),
            ),
          if (!Platform.isIOS)
            SettingsTile.switchTile(
              title: const Text('启动时检查应用更新'),
              initialValue: _autoUpdate,
              onToggle: (value) {
                setState(() => _autoUpdate = value ?? !_autoUpdate);
                GStorage.putSetting(SettingsKeys.autoUpdate, _autoUpdate);
              },
            ),
          SettingsTile.switchTile(
            title: const Text('启动时检查规则更新'),
            initialValue: _pluginUpdate,
            onToggle: (value) {
              setState(() => _pluginUpdate = value ?? !_pluginUpdate);
              GStorage.putSetting(
                SettingsKeys.checkPluginUpdateOnStartup,
                _pluginUpdate,
              );
            },
          ),
        ],
      ),
    ],
  );
}
