import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/company_profile_model.dart';
import '../models/field_definition_model.dart';
import '../models/ticket_layout_item_model.dart';
import '../models/ticket_model.dart';

/// Tüm veritabanı erişimini tek noktadan yöneten singleton yardımcı sınıf.
///
/// Masaüstü (Windows/Linux/macOS) platformlarda sqflite'ın varsayılan
/// motoru çalışmadığı için `sqflite_common_ffi` ile FFI tabanlı motora
/// geçiliyor; mobilde (Android/iOS) standart sqflite motoru kullanılıyor.
class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static Database? _db;

  Future<Database> get database async {
    _db ??= await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final documentsDir = await getApplicationDocumentsDirectory();
    final dbPath = join(documentsDir.path, 'kantar_fisi.db');

    return openDatabase(
      dbPath,
      version: 6,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Şema her değiştiğinde (yeni sütun/tablo eklendiğinde) buraya yeni bir
  /// `if (oldVersion < X)` bloğu eklenir ve yukarıdaki `version:` değeri
  /// artırılır. Bu sayede kullanıcı uygulamayı SİLMEDEN, var olan
  /// verisini kaybetmeden güncellemeleri alır.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE company_settings ADD COLUMN weight_unit_uppercase INTEGER NOT NULL DEFAULT 1',
      );
    }
    if (oldVersion < 3) {
      // v3: Tekli "company_settings" satırı yerine çoklu "company_profiles"
      // tablosuna geçildi (birden fazla şirket profili desteği).
      await db.execute('''
        CREATE TABLE company_profiles (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          profile_name TEXT NOT NULL,
          header_text TEXT NOT NULL,
          header_alignment TEXT NOT NULL,
          header_font_family TEXT NOT NULL,
          header_font_size REAL NOT NULL,
          header_bold INTEGER NOT NULL,
          body_font_family TEXT NOT NULL,
          body_font_size REAL NOT NULL,
          body_bold INTEGER NOT NULL,
          divider_style TEXT NOT NULL,
          pdf_page_size TEXT NOT NULL,
          weight_unit_uppercase INTEGER NOT NULL DEFAULT 1,
          is_active INTEGER NOT NULL DEFAULT 0
        )
      ''');

      // Eski tek satırlık company_settings verisi varsa, onu ilk profil
      // olarak taşı (kullanıcı hiçbir veri kaybetmesin diye).
      final oldRows = await db.query('company_settings');
      if (oldRows.isNotEmpty) {
        final old = oldRows.first;
        final headerText = [
          old['company_title'],
          old['company_address'],
          'TEL: ${old['company_phone']}',
        ].whereType<String>().join('\n');

        await db.insert('company_profiles', {
          'profile_name':
              (old['company_title'] as String?) ?? 'Varsayılan Şirket',
          'header_text': headerText,
          'header_alignment': 'center',
          'header_font_family': old['header_font_family'],
          'header_font_size': old['header_font_size'],
          'header_bold': old['header_bold'],
          'body_font_family': old['body_font_family'],
          'body_font_size': old['body_font_size'],
          'body_bold': old['body_bold'],
          'divider_style': old['divider_style'],
          'pdf_page_size': old['pdf_page_size'],
          'weight_unit_uppercase': old['weight_unit_uppercase'] ?? 1,
          'is_active': 1,
        });
      } else {
        await db.insert('company_profiles', CompanyProfile.defaults().toMap());
      }

      await db.execute('DROP TABLE IF EXISTS company_settings');
    }
    if (oldVersion < 4) {
      // v4: Fiş düzeni artık TÜM şirketler için ortak/global değil,
      // her şirket profiline özel. "ticket_layout" tablosuna
      // "company_profile_id" sütunu eklenir ve o ana kadar var olan
      // (ortak) düzen satırları, hiçbir veri kaybı olmadan mevcut HER
      // şirket profiline kopyalanır. Böylece kullanıcı güncellemeden
      // sonra da fişleri aynı şekilde görmeye devam eder, sonrasında
      // dilerse her şirket için ayrı ayrı özelleştirebilir.
      await db.execute(
        'ALTER TABLE ticket_layout ADD COLUMN company_profile_id INTEGER',
      );

      final oldLayoutRows = await db.query('ticket_layout');
      final profileRows = await db.query('company_profiles');

      if (profileRows.isNotEmpty && oldLayoutRows.isNotEmpty) {
        final firstProfileId = profileRows.first['id'] as int;

        // İlk profile: var olan satırları güncelleyerek ata (yeni satır
        // oluşturmaya gerek yok).
        for (final row in oldLayoutRows) {
          await db.update(
            'ticket_layout',
            {'company_profile_id': firstProfileId},
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }

        // Diğer profillere: aynı düzeni kopyalayarak yeni satırlar ekle.
        for (final profile in profileRows.skip(1)) {
          final profileId = profile['id'] as int;
          final batch = db.batch();
          for (final row in oldLayoutRows) {
            batch.insert('ticket_layout', {
              'field_key': row['field_key'],
              'sort_order': row['sort_order'],
              'is_active': row['is_active'],
              'company_profile_id': profileId,
            });
          }
          await batch.commit(noResult: true);
        }
      } else if (profileRows.isNotEmpty) {
        // Elde hiç düzen satırı yoksa, her profil için varsayılan
        // düzeni seed et.
        for (final profile in profileRows) {
          final profileId = profile['id'] as int;
          final batch = db.batch();
          for (final item in TicketLayoutItem.seedDefaultLayout) {
            batch.insert(
              'ticket_layout',
              item.copyWith(companyProfileId: profileId).toMap(),
            );
          }
          await batch.commit(noResult: true);
        }
      }
    }
    if (oldVersion < 5) {
      // v5: Sayfa kenar boşlukları (üst/alt/sağ/sol) artık sabit değil,
      // her şirket profiline özel, milimetre cinsinden ayarlanabilir.
      // Eskiden kod içinde sabit olan değerler (A4 için 32pt, A5 için
      // 20pt ~ yaklaşık 11.3mm / 7.1mm) BAŞLANGIÇ değeri olarak
      // korunuyor ki mevcut kullanıcıların fişlerinin görünümü aniden
      // değişmesin; dilerlerse Şirketi Düzenle ekranından değiştirebilirler.
      await db.execute(
        'ALTER TABLE company_profiles ADD COLUMN margin_left_mm REAL NOT NULL DEFAULT 11.3',
      );
      await db.execute(
        'ALTER TABLE company_profiles ADD COLUMN margin_right_mm REAL NOT NULL DEFAULT 11.3',
      );
      await db.execute(
        'ALTER TABLE company_profiles ADD COLUMN margin_top_mm REAL NOT NULL DEFAULT 11.3',
      );
      await db.execute(
        'ALTER TABLE company_profiles ADD COLUMN margin_bottom_mm REAL NOT NULL DEFAULT 11.3',
      );
      // A5 kağıt kullanan profiller eskiden biraz daha dar boşlukla
      // basılıyordu (20pt ~ 7.1mm); bu görünümü koru.
      await db.execute('''
        UPDATE company_profiles
        SET margin_left_mm = 7.1, margin_right_mm = 7.1,
            margin_top_mm = 7.1, margin_bottom_mm = 7.1
        WHERE pdf_page_size = 'A5'
      ''');
    }
    if (oldVersion < 6) {
      // v6: Alan etiketi ("GİRİŞ TARİH" gibi) ve metin alanlarının fişte
      // basılan değeri artık HER ZAMAN büyük harfe zorlanmıyor; her alan
      // için ayrı ayrı açılıp kapatılabiliyor. Var olan tüm alanlar
      // (sistem + kullanıcının önceden eklediği özel alanlar) eskisi gibi
      // görünmeye devam etsin diye varsayılan olarak "açık" (1) geliyor;
      // dileyen kullanıcı "Özel Alan Oluştur" ekranından yeni eklediği
      // alanlarda bunu kapatabilir.
      await db.execute(
        'ALTER TABLE field_definitions ADD COLUMN label_uppercase INTEGER NOT NULL DEFAULT 1',
      );
      await db.execute(
        'ALTER TABLE field_definitions ADD COLUMN value_uppercase INTEGER NOT NULL DEFAULT 1',
      );
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE company_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_name TEXT NOT NULL,
        header_text TEXT NOT NULL,
        header_alignment TEXT NOT NULL,
        header_font_family TEXT NOT NULL,
        header_font_size REAL NOT NULL,
        header_bold INTEGER NOT NULL,
        body_font_family TEXT NOT NULL,
        body_font_size REAL NOT NULL,
        body_bold INTEGER NOT NULL,
        divider_style TEXT NOT NULL,
        pdf_page_size TEXT NOT NULL,
        weight_unit_uppercase INTEGER NOT NULL DEFAULT 1,
        margin_left_mm REAL NOT NULL DEFAULT 11.3,
        margin_right_mm REAL NOT NULL DEFAULT 11.3,
        margin_top_mm REAL NOT NULL DEFAULT 11.3,
        margin_bottom_mm REAL NOT NULL DEFAULT 11.3,
        is_active INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE field_definitions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        field_key TEXT NOT NULL UNIQUE,
        label TEXT NOT NULL,
        value_type TEXT NOT NULL,
        is_system INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        label_uppercase INTEGER NOT NULL DEFAULT 1,
        value_uppercase INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // "company_profile_id" NULL olabilir (örn. ileride ortak/varsayılan bir
    // düzen tutmak istenirse), ancak uygulama her zaman belirli bir şirkete
    // ait satırlarla çalışır.
    await db.execute('''
      CREATE TABLE ticket_layout (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        field_key TEXT,
        sort_order INTEGER NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        company_profile_id INTEGER,
        FOREIGN KEY (field_key) REFERENCES field_definitions (field_key)
          ON DELETE CASCADE,
        FOREIGN KEY (company_profile_id) REFERENCES company_profiles (id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tickets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ticket_values (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ticket_id INTEGER NOT NULL,
        field_key TEXT NOT NULL,
        value TEXT,
        FOREIGN KEY (ticket_id) REFERENCES tickets (id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
        'CREATE INDEX idx_ticket_values_ticket_id ON ticket_values (ticket_id)');
    await db.execute(
        'CREATE INDEX idx_ticket_values_field_key ON ticket_values (field_key)');
    await db.execute(
        'CREATE INDEX idx_ticket_layout_company_profile_id ON ticket_layout (company_profile_id)');

    await _seedInitialData(db);
  }

  Future<void> _seedInitialData(Database db) async {
    final companyId =
        await db.insert('company_profiles', CompanyProfile.defaults().toMap());

    final batch = db.batch();
    for (final field in FieldDefinition.seedDefaults) {
      batch.insert('field_definitions', field.toMap());
    }
    await batch.commit(noResult: true);

    final layoutBatch = db.batch();
    for (final item in TicketLayoutItem.seedDefaultLayout) {
      layoutBatch.insert(
        'ticket_layout',
        item.copyWith(companyProfileId: companyId).toMap(),
      );
    }
    await layoutBatch.commit(noResult: true);
  }

  // ===========================================================
  // ŞİRKET PROFİLLERİ (COMPANY PROFILES)
  // ===========================================================

  Future<List<CompanyProfile>> getAllCompanyProfiles() async {
    final db = await database;
    final rows =
        await db.query('company_profiles', orderBy: 'profile_name ASC');
    return rows.map(CompanyProfile.fromMap).toList();
  }

  /// O an aktif olan (fişte/PDF'te kullanılan) profili döner. Hiçbir
  /// profil aktif değilse (beklenmedik durum) ilk profili aktif yapıp onu
  /// döner; hiç profil yoksa varsayılanı oluşturur.
  Future<CompanyProfile> getActiveCompanyProfile() async {
    final db = await database;
    final activeRows =
        await db.query('company_profiles', where: 'is_active = 1', limit: 1);
    if (activeRows.isNotEmpty) {
      return CompanyProfile.fromMap(activeRows.first);
    }

    final anyRows = await db.query('company_profiles', limit: 1);
    if (anyRows.isNotEmpty) {
      final first = CompanyProfile.fromMap(anyRows.first);
      await setActiveCompanyProfile(first.id!);
      return first.copyWith(isActive: true);
    }

    final defaults = CompanyProfile.defaults();
    final id = await db.insert('company_profiles', defaults.toMap());
    final created = CompanyProfile(
      id: id,
      profileName: defaults.profileName,
      headerText: defaults.headerText,
      headerAlignment: defaults.headerAlignment,
      headerFontFamily: defaults.headerFontFamily,
      headerFontSize: defaults.headerFontSize,
      headerBold: defaults.headerBold,
      bodyFontFamily: defaults.bodyFontFamily,
      bodyFontSize: defaults.bodyFontSize,
      bodyBold: defaults.bodyBold,
      dividerStyle: defaults.dividerStyle,
      pdfPageSize: defaults.pdfPageSize,
      weightUnitUppercase: defaults.weightUnitUppercase,
      isActive: true,
    );
    await _seedLayoutForNewProfile(id);
    return created;
  }

  Future<int> insertCompanyProfile(CompanyProfile profile) async {
    final db = await database;
    final id =
        await db.insert('company_profiles', profile.toMap()..remove('id'));
    // Yeni şirket, boş bir fiş düzeniyle başlamasın diye varsayılan
    // düzenle seed edilir; kullanıcı sonrasında "Fiş Düzeni" ekranından
    // bu şirkete özel olarak dilediği gibi değiştirebilir.
    await _seedLayoutForNewProfile(id);
    return id;
  }

  Future<void> _seedLayoutForNewProfile(int companyProfileId) async {
    final db = await database;
    final batch = db.batch();
    for (final item in TicketLayoutItem.seedDefaultLayout) {
      batch.insert(
        'ticket_layout',
        item.copyWith(companyProfileId: companyProfileId).toMap(),
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> updateCompanyProfile(CompanyProfile profile) async {
    if (profile.id == null) {
      throw ArgumentError('updateCompanyProfile için profile.id gereklidir');
    }
    final db = await database;
    await db.update('company_profiles', profile.toMap(),
        where: 'id = ?', whereArgs: [profile.id]);
  }

  /// Belirtilen profili aktif yapar, diğer tüm profilleri pasifleştirir.
  Future<void> setActiveCompanyProfile(int profileId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('company_profiles', {'is_active': 0});
      await txn.update('company_profiles', {'is_active': 1},
          where: 'id = ?', whereArgs: [profileId]);
    });
  }

  /// Bir profili siler. Silinen profil aktifse ve başka profil varsa,
  /// otomatik olarak listedeki ilk profil aktif hale getirilir. Sistemde
  /// tek profil kaldıysa silme işlemi engellenir (her zaman en az bir
  /// profil olmalı).
  Future<bool> deleteCompanyProfile(int profileId) async {
    final db = await database;
    final all = await getAllCompanyProfiles();
    if (all.length <= 1) return false; // son profil silinemez

    final wasActive = all.firstWhere((p) => p.id == profileId).isActive;
    await db.transaction((txn) async {
      await txn.delete('ticket_layout',
          where: 'company_profile_id = ?', whereArgs: [profileId]);
      await txn
          .delete('company_profiles', where: 'id = ?', whereArgs: [profileId]);
    });

    if (wasActive) {
      final remaining = await getAllCompanyProfiles();
      if (remaining.isNotEmpty) {
        await setActiveCompanyProfile(remaining.first.id!);
      }
    }
    return true;
  }

  // ===========================================================
  // ALAN HAVUZU (FIELD DEFINITIONS)
  // ===========================================================

  Future<List<FieldDefinition>> getAllFieldDefinitions() async {
    final db = await database;
    final rows = await db.query('field_definitions', orderBy: 'label ASC');
    return rows.map(FieldDefinition.fromMap).toList();
  }

  Future<FieldDefinition> addCustomFieldDefinition({
    required String label,
    required String valueType,
    bool labelUppercase = true,
    bool valueUppercase = true,
  }) async {
    final db = await database;
    final baseKey = _slugify(label);
    var key = baseKey;
    var suffix = 1;
    while ((await db.query('field_definitions',
            where: 'field_key = ?', whereArgs: [key]))
        .isNotEmpty) {
      suffix++;
      key = '${baseKey}_$suffix';
    }

    final def = FieldDefinition(
      fieldKey: key,
      // ARTIK zorla büyük harfe çevrilmiyor — kullanıcı etiketi tam
      // olarak nasıl yazdıysa (örn. "Giriş Tarih") o şekilde saklanır;
      // gösterimde büyük/küçük harf tercihi [labelUppercase] ile ayrıca
      // yönetilir.
      label: label.trim(),
      valueType: valueType,
      isSystem: false,
      createdAt: DateTime.now(),
      labelUppercase: labelUppercase,
      valueUppercase: valueUppercase,
    );
    final id = await db.insert('field_definitions', def.toMap());
    return FieldDefinition(
      id: id,
      fieldKey: def.fieldKey,
      label: def.label,
      valueType: def.valueType,
      isSystem: def.isSystem,
      createdAt: def.createdAt,
      labelUppercase: def.labelUppercase,
      valueUppercase: def.valueUppercase,
    );
  }

  Future<void> deleteCustomFieldDefinition(String fieldKey) async {
    final db = await database;
    final rows = await db.query('field_definitions',
        where: 'field_key = ? AND is_system = 0', whereArgs: [fieldKey]);
    if (rows.isEmpty) return;
    await db.delete('field_definitions',
        where: 'field_key = ?', whereArgs: [fieldKey]);
    await db
        .delete('ticket_layout', where: 'field_key = ?', whereArgs: [fieldKey]);
  }

  String _slugify(String input) {
    var s = input.trim().toLowerCase();
    const trMap = {
      'ç': 'c',
      'ğ': 'g',
      'ı': 'i',
      'ö': 'o',
      'ş': 's',
      'ü': 'u',
      'İ': 'i',
    };
    trMap.forEach((tr, en) => s = s.replaceAll(tr, en));
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    s = s.replaceAll(RegExp(r'^_+|_+$'), '');
    return s.isEmpty ? 'ozel_alan' : s;
  }

  // ===========================================================
  // FİŞ DÜZENİ (TICKET LAYOUT) — artık HER ŞİRKETE ÖZEL
  // ===========================================================

  /// Belirtilen şirkete ait TÜM satırları (aktif/pasif hepsi) döner.
  /// "Fiş Düzeni" ayarlar ekranında kullanılır.
  Future<List<TicketLayoutItem>> getFullLayout({
    required int companyProfileId,
  }) async {
    final db = await database;
    final rows = await db.query(
      'ticket_layout',
      where: 'company_profile_id = ?',
      whereArgs: [companyProfileId],
      orderBy: 'sort_order ASC',
    );
    return rows.map(TicketLayoutItem.fromMap).toList();
  }

  /// Belirtilen şirketin fişte/PDF'te basılacak (aktif) satırlarını döner.
  /// Ana form ekranı, o an seçili şirketin id'siyle bunu çağırır.
  Future<List<TicketLayoutItem>> getActiveLayout({
    required int companyProfileId,
  }) async {
    final db = await database;
    final rows = await db.query(
      'ticket_layout',
      where: 'company_profile_id = ? AND is_active = 1',
      whereArgs: [companyProfileId],
      orderBy: 'sort_order ASC',
    );
    return rows.map(TicketLayoutItem.fromMap).toList();
  }

  /// Belirtilen şirketin düzenini tamamen yenisiyle değiştirir. Diğer
  /// şirketlerin düzenine dokunulmaz.
  Future<void> replaceLayout({
    required int companyProfileId,
    required List<TicketLayoutItem> items,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('ticket_layout',
          where: 'company_profile_id = ?', whereArgs: [companyProfileId]);
      final batch = txn.batch();
      for (var i = 0; i < items.length; i++) {
        final item =
            items[i].copyWith(sortOrder: i, companyProfileId: companyProfileId);
        batch.insert('ticket_layout', item.toMap());
      }
      await batch.commit(noResult: true);
    });
  }

  // ===========================================================
  // FİŞLER (TICKETS) - CRUD
  // ===========================================================

  Future<int> insertTicket(Ticket ticket) async {
    final db = await database;
    return db.transaction((txn) async {
      final ticketId = await txn.insert('tickets', {
        'created_at': ticket.createdAt.toIso8601String(),
      });
      final batch = txn.batch();
      ticket.values.forEach((key, value) {
        batch.insert('ticket_values', {
          'ticket_id': ticketId,
          'field_key': key,
          'value': value,
        });
      });
      await batch.commit(noResult: true);
      return ticketId;
    });
  }

  Future<void> updateTicket(Ticket ticket) async {
    if (ticket.id == null) {
      throw ArgumentError('updateTicket için ticket.id gereklidir');
    }
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('ticket_values',
          where: 'ticket_id = ?', whereArgs: [ticket.id]);
      final batch = txn.batch();
      ticket.values.forEach((key, value) {
        batch.insert('ticket_values', {
          'ticket_id': ticket.id,
          'field_key': key,
          'value': value,
        });
      });
      await batch.commit(noResult: true);
    });
  }

  Future<void> deleteTicket(int ticketId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('ticket_values',
          where: 'ticket_id = ?', whereArgs: [ticketId]);
      await txn.delete('tickets', where: 'id = ?', whereArgs: [ticketId]);
    });
  }

  Future<Ticket?> getTicketById(int ticketId) async {
    final db = await database;
    final rows =
        await db.query('tickets', where: 'id = ?', whereArgs: [ticketId]);
    if (rows.isEmpty) return null;
    final values = await db
        .query('ticket_values', where: 'ticket_id = ?', whereArgs: [ticketId]);
    return Ticket.fromMapAndValues(rows.first, values);
  }

  Future<List<Ticket>> getAllTickets({String? searchQuery}) async {
    final db = await database;

    List<Map<String, dynamic>> ticketRows;
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim()}%';
      final matchingIds = await db.rawQuery('''
        SELECT DISTINCT ticket_id FROM ticket_values
        WHERE value LIKE ?
      ''', [q]);
      final ids = matchingIds.map((r) => r['ticket_id'] as int).toList();
      if (ids.isEmpty) return [];
      ticketRows = await db.query(
        'tickets',
        where: 'id IN (${ids.map((_) => '?').join(',')})',
        whereArgs: ids,
        orderBy: 'created_at DESC',
      );
    } else {
      ticketRows = await db.query('tickets', orderBy: 'created_at DESC');
    }

    final tickets = <Ticket>[];
    for (final row in ticketRows) {
      final values = await db.query('ticket_values',
          where: 'ticket_id = ?', whereArgs: [row['id']]);
      tickets.add(Ticket.fromMapAndValues(row, values));
    }
    return tickets;
  }

  // ===========================================================
  // OTOMATİK TAMAMLAMA (AUTOCOMPLETE)
  // ===========================================================

  Future<List<String>> getDistinctValuesForField(String fieldKey) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT value FROM ticket_values
      WHERE field_key = ? AND value IS NOT NULL AND TRIM(value) != ''
      ORDER BY value ASC
    ''', [fieldKey]);
    return rows.map((r) => r['value'] as String).toList();
  }

  Future<void> closeDatabase() async {
    final db = _db;
    if (db != null) {
      await db.close();
      _db = null;
    }
  }
}
