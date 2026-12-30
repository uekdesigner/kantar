import 'package:flutter/material.dart';

import '../../database/database_helper.dart';
import '../../models/company_profile_model.dart';
import 'company_profile_edit_screen.dart';
import 'layout_settings_screen.dart';

/// Tüm şirket profillerini listeler. Kullanıcı burada:
/// - Yeni şirket ekleyebilir (+ butonu)
/// - Bir profile dokunarak onu AKTİF şirket yapabilir (fiş/PDF'te
///   kullanılacak olan budur)
/// - Kalem ikonuyla düzenleyebilir (başlık metni, fontlar, çizgi stili vb.)
/// - Liste ikonuyla, o şirket AKTİF OLMASA BİLE kendi fiş düzenini
///   (hangi alanların hangi sırada göründüğünü) doğrudan düzenleyebilir —
///   düzenlemek için önce o şirketi aktif yapmaya gerek yoktur.
/// - Çöp kutusu ikonuyla silebilir (en az bir profil kalmalı)
class CompanyProfileListScreen extends StatefulWidget {
  const CompanyProfileListScreen({super.key});

  @override
  State<CompanyProfileListScreen> createState() =>
      _CompanyProfileListScreenState();
}

class _CompanyProfileListScreenState extends State<CompanyProfileListScreen> {
  final _db = DatabaseHelper.instance;
  List<CompanyProfile> _profiles = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final profiles = await _db.getAllCompanyProfiles();
    setState(() {
      _profiles = profiles;
      _loading = false;
    });
  }

  Future<void> _setActive(CompanyProfile profile) async {
    if (profile.isActive) return;
    await _db.setActiveCompanyProfile(profile.id!);
    await _load();
  }

  Future<void> _delete(CompanyProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Şirketi Sil'),
        content: Text(
            '"${profile.profileName}" silinsin mi? Bu işlem geri alınamaz.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final deleted = await _db.deleteCompanyProfile(profile.id!);
    if (!mounted) return;
    if (!deleted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('En az bir şirket profili kalmalı, bu profil silinemez.')),
      );
      return;
    }
    await _load();
  }

  Future<void> _openEdit({CompanyProfile? existing}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => CompanyProfileEditScreen(existing: existing)),
    );
    if (changed == true) _load();
  }

  /// Bu şirketin kendi fiş düzenini açar — şirket o an AKTİF olmasa bile
  /// çalışır; "Fiş Düzeni" ekranı doğrudan bu şirkete bağlı satırları
  /// okur/kaydeder, başka hiçbir şirketin düzenine dokunmaz.
  Future<void> _openLayout(CompanyProfile profile) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LayoutSettingsScreen(company: profile)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Şirketler')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Aktif şirket, fiş yazdırırken kullanılır. Bir şirkete dokunarak aktif yapabilirsin. '
                      'Liste ikonuyla, aktif olmasa da o şirketin kendi fiş düzenini düzenleyebilirsin.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Colors.grey[600]),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: _profiles.length,
                    itemBuilder: (context, index) {
                      final p = _profiles[index];
                      final firstLine = p.headerText.split('\n').first;
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: p.isActive
                            ? Theme.of(context)
                                .colorScheme
                                .primaryContainer
                                .withOpacity(0.5)
                            : null,
                        child: ListTile(
                          onTap: () => _setActive(p),
                          leading: Icon(
                            p.isActive
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: p.isActive
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                          ),
                          title: Text(p.profileName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(firstLine,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (p.isActive)
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Chip(
                                      label: Text('Aktif',
                                          style: TextStyle(fontSize: 11))),
                                ),
                              IconButton(
                                icon: const Icon(Icons.view_list_outlined,
                                    size: 20),
                                tooltip: 'Bu Şirketin Fiş Düzeni',
                                onPressed: () => _openLayout(p),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                tooltip: 'Düzenle',
                                onPressed: () => _openEdit(existing: p),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    size: 20, color: Colors.red),
                                tooltip: 'Sil',
                                onPressed: () => _delete(p),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _openEdit(),
        icon: const Icon(Icons.add),
        label: const Text('Yeni Şirket'),
      ),
    );
  }
}
