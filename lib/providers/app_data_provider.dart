import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../models/company_profile_model.dart';
import '../models/field_definition_model.dart';
import '../models/ticket_layout_item_model.dart';

/// Uygulama genelinde tekrar tekrar veritabanından okumamak için aktif
/// şirket profilini, tüm profil listesini, alan havuzunu ve aktif fiş
/// düzenini önbellekte tutan provider. Ayarlar ekranı bunları
/// değiştirdiğinde [reload] çağrılarak tüm ekranlar güncel veriyle
/// yeniden çizilir.
///
/// [activeLayout], her zaman o an aktif olan [activeCompany]'e ÖZEL fiş
/// düzenidir — başka bir şirket seçildiğinde otomatik olarak o şirketin
/// kendi düzeniyle değişir.
class AppDataProvider extends ChangeNotifier {
  final _db = DatabaseHelper.instance;

  CompanyProfile? activeCompany;
  List<CompanyProfile> allCompanyProfiles = [];
  List<FieldDefinition> fieldDefinitions = [];
  List<TicketLayoutItem> activeLayout = [];

  bool isLoading = true;
  String? error;

  AppDataProvider() {
    reload();
  }

  Map<String, FieldDefinition> get fieldByKey => {
        for (final f in fieldDefinitions) f.fieldKey: f,
      };

  Future<void> reload() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final active = await _db.getActiveCompanyProfile();
      final allProfiles = await _db.getAllCompanyProfiles();
      final defs = await _db.getAllFieldDefinitions();
      final layout = active.id == null
          ? <TicketLayoutItem>[]
          : await _db.getActiveLayout(companyProfileId: active.id!);
      activeCompany = active;
      allCompanyProfiles = allProfiles;
      fieldDefinitions = defs;
      activeLayout = layout;
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Ana ekrandaki şirket combobox'ından seçim yapıldığında çağrılır:
  /// seçilen şirketi aktif yapar ve o şirkete ait fiş düzenini/ayarlarını
  /// yükler.
  Future<void> selectCompany(int companyProfileId) async {
    if (activeCompany?.id == companyProfileId) return;
    await _db.setActiveCompanyProfile(companyProfileId);
    await reload();
  }

  /// Ana ekrandan seçilen ayırıcı çizgi stilini (kesikli/düz/noktalı),
  /// o an aktif olan şirket profiline kalıcı olarak kaydeder.
  Future<void> updateActiveDividerStyle(String dividerStyleDbValue) async {
    final current = activeCompany;
    if (current == null) return;
    final updated = current.copyWith(dividerStyle: dividerStyleDbValue);
    await _db.updateCompanyProfile(updated);
    await reload();
  }
}
