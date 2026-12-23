import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:onde_esta_shared/answers.dart';
import 'package:onde_esta_shared/app_config.dart';
import 'package:onde_esta_shared/models/compartment.dart';
import 'package:onde_esta_shared/models/furniture.dart';
import 'package:onde_esta_shared/models/item.dart';
import 'package:onde_esta_shared/models/opening.dart';
import 'package:onde_esta_shared/models/space.dart';
import 'package:onde_esta_shared/models/storage_unit.dart';

/// Fonte única de dados do inventário, sincronizada com o Supabase.
class AppDataController extends ChangeNotifier {
  final SupabaseClient _db = Supabase.instance.client;

  List<Space> spaces = [];
  List<StorageUnit> units = [];
  List<Compartment> compartments = [];
  List<Item> items = [];
  List<Opening> openings = [];
  List<Furniture> furniture = [];
  bool loading = false;

  // ---------------------------------------------------------------------------
  // Carregamento
  // ---------------------------------------------------------------------------

  Future<void> loadAll() async {
    loading = true;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        _db.from('spaces').select(),
        _db.from('storage_units').select(),
        _db.from('compartments').select().order('position'),
        _db.from('items').select().order('nome'),
        _db.from('openings').select(),
        _db.from('furniture').select(),
      ]);
      spaces = _toList(results[0], Space.fromJson);
      units = _toList(results[1], StorageUnit.fromJson);
      compartments = _toList(results[2], Compartment.fromJson);
      items = _toList(results[3], Item.fromJson);
      openings = _toList(results[4], Opening.fromJson);
      furniture = _toList(results[5], Furniture.fromJson);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  static List<T> _toList<T>(
    dynamic data,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (data == null) return [];
    return (data as List)
        .map((e) => fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Lookups
  // ---------------------------------------------------------------------------

  Space? spaceById(String id) {
    for (final s in spaces) {
      if (s.id == id) return s;
    }
    return null;
  }

  StorageUnit? unitById(String id) {
    for (final u in units) {
      if (u.id == id) return u;
    }
    return null;
  }

  List<StorageUnit> unitsOfSpace(String spaceId) =>
      units.where((u) => u.spaceId == spaceId).toList();

  Compartment? compartmentById(String id) {
    for (final c in compartments) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Compartimentos de um móvel, por ordem.
  List<Compartment> compartmentsOfUnit(String unitId) {
    final list =
        compartments.where((c) => c.storageUnitId == unitId).toList();
    list.sort((a, b) => a.position.compareTo(b.position));
    return list;
  }

  /// Itens guardados numa unidade (emprestados e desaparecidos têm aba própria).
  List<Item> itemsOfUnit(String unitId) => items
      .where((i) =>
          i.storageUnitId == unitId && !i.isEmprestado && !i.isDesaparecido)
      .toList();

  /// Itens guardados num compartimento específico de um móvel.
  List<Item> itemsOfCompartment(String compartmentId) => items
      .where((i) =>
          i.compartmentId == compartmentId &&
          !i.isEmprestado &&
          !i.isDesaparecido)
      .toList();

  /// Itens colocados diretamente numa divisão, sem sistema de arrumação.
  List<Item> itemsOfSpaceDirect(String spaceId) => items
      .where((i) =>
          i.spaceId == spaceId &&
          i.storageUnitId == null &&
          !i.isEmprestado &&
          !i.isDesaparecido)
      .toList();

  /// Itens atualmente emprestados.
  List<Item> get borrowedItems =>
      items.where((i) => i.isEmprestado).toList();

  /// Itens marcados como desaparecidos.
  List<Item> get missingItems =>
      items.where((i) => i.isDesaparecido).toList();

  List<Opening> openingsOfSpace(String spaceId) =>
      openings.where((o) => o.spaceId == spaceId).toList();

  List<Furniture> furnitureOfSpace(String spaceId) =>
      furniture.where((f) => f.spaceId == spaceId).toList();

  // ---------------------------------------------------------------------------
  // Pesquisa (nome ou categoria, sem distinção de maiúsculas)
  // ---------------------------------------------------------------------------

  List<Item> searchItems(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return items.where((i) {
      final nome = i.nome.toLowerCase();
      final cat = (i.categoria ?? '').toLowerCase();
      return nome.contains(q) || cat.contains(q);
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Frase de localização (pt-PT)
  // ---------------------------------------------------------------------------

  Space? spaceOfItem(Item item) {
    final u = unitById(item.storageUnitId ?? '');
    if (u != null) return spaceById(u.spaceId);
    return item.spaceId == null ? null : spaceById(item.spaceId!);
  }

  StorageUnit? unitOfItem(Item item) =>
      unitById(item.storageUnitId ?? '');

  Compartment? compartmentOfItem(Item item) =>
      compartmentById(item.compartmentId ?? '');

  /// Localização legível, ex.: "Na Gaveta 2 do guarda-fatos, no Quarto".
  String? itemLocation(Item item) {
    final unit = unitOfItem(item);
    if (unit != null) {
      final comp = compartmentOfItem(item);
      return locationPhrase(
        unit,
        spaceById(unit.spaceId),
        compartment: comp?.name,
      );
    }
    final space = spaceOfItem(item);
    return space == null ? null : spacePhrase(space);
  }

  /// Resposta completa conforme o estado do item.
  String answerFor(Item item) {
    final unit = unitOfItem(item);
    final comp = unit != null ? compartmentOfItem(item) : null;
    return answerPhrase(
      item,
      unit: unit,
      space: unit != null ? spaceById(unit.spaceId) : spaceOfItem(item),
      compartment: comp?.name,
    );
  }

  // ---------------------------------------------------------------------------
  // CRUD: spaces
  // ---------------------------------------------------------------------------

  Future<void> addSpace({
    required String name,
    required String type,
    double width = 3,
    double height = 2,
  }) async {
    await _db.from('spaces').insert({
      'name': name,
      'type': type,
      'width': width,
      'height': height,
    });
    await loadAll();
  }

  Future<void> updateSpace(Space s) async {
    await _db.from('spaces').update({
      'name': s.name,
      'type': s.type,
      'pos_x': s.posX,
      'pos_y': s.posY,
      'width': s.width,
      'height': s.height,
    }).eq('id', s.id);
  }

  Future<void> deleteSpace(String id) async {
    await _db.from('spaces').delete().eq('id', id);
    await loadAll();
  }

  // ---------------------------------------------------------------------------
  // CRUD: storage_units
  // ---------------------------------------------------------------------------

  Future<void> addUnit({
    required String spaceId,
    String tipo = kStorageUnitTypeDefault,
    double posX = 0,
    double posY = 0,
  }) async {
    await _db.from('storage_units').insert({
      'space_id': spaceId,
      'tipo': tipo,
      'pos_x': posX,
      'pos_y': posY,
    });
    await loadAll();
  }

  Future<void> updateUnit(StorageUnit u) async {
    await _db.from('storage_units').update({
      'tipo': u.tipo,
      'rotation': u.rotation,
      'width': u.width,
      'height': u.height,
      'pos_x': u.posX,
      'pos_y': u.posY,
    }).eq('id', u.id);
  }

  /// Remove o sistema de arrumação e move os seus itens para "Lixo"
  /// (soft delete, mantendo-os na BD sem localização).
  Future<void> deleteUnitAndTrashItems(StorageUnit unit) async {
    await _db.from('items').update({
      'estado': 'lixo',
      'storage_unit_id': null,
      'compartment_id': null,
    }).eq('storage_unit_id', unit.id);
    await _db.from('storage_units').delete().eq('id', unit.id);
    await loadAll();
  }

  // ---------------------------------------------------------------------------
  // CRUD: compartments (zonas internas dos móveis)
  // ---------------------------------------------------------------------------

  Future<void> addCompartment({
    required String storageUnitId,
    required String name,
  }) async {
    final position = compartmentsOfUnit(storageUnitId).length;
    await _db.from('compartments').insert({
      'storage_unit_id': storageUnitId,
      'name': name,
      'position': position,
    });
    await loadAll();
  }

  Future<void> renameCompartment(Compartment c, String name) async {
    await _db.from('compartments').update({'name': name}).eq('id', c.id);
    await loadAll();
  }

  /// Reordena os compartimentos de um móvel (a lista já vem na ordem nova).
  Future<void> reorderCompartments(List<Compartment> ordered) async {
    for (var i = 0; i < ordered.length; i++) {
      await _db
          .from('compartments')
          .update({'position': i}).eq('id', ordered[i].id);
    }
    await loadAll();
  }

  Future<void> deleteCompartment(String id) async {
    await _db.from('compartments').delete().eq('id', id);
    await loadAll();
  }

  // ---------------------------------------------------------------------------
  // CRUD: openings (portas e janelas, apenas visual)
  // ---------------------------------------------------------------------------

  Future<void> addOpening({
    required String spaceId,
    required String type,
    required String side,
    required double position,
  }) async {
    await _db.from('openings').insert({
      'space_id': spaceId,
      'type': type,
      'side': side,
      'position': position,
    });
    await loadAll();
  }

  Future<void> deleteOpening(String id) async {
    await _db.from('openings').delete().eq('id', id);
    await loadAll();
  }

  // ---------------------------------------------------------------------------
  // CRUD: furniture (mobília apenas visual)
  // ---------------------------------------------------------------------------

  Future<void> addFurniture({
    required String spaceId,
    required String tipo,
    double posX = 0,
    double posY = 0,
  }) async {
    await _db.from('furniture').insert({
      'space_id': spaceId,
      'tipo': tipo,
      'pos_x': posX,
      'pos_y': posY,
    });
    await loadAll();
  }

  Future<void> updateFurniture(Furniture f) async {
    await _db.from('furniture').update({
      'tipo': f.tipo,
      'pos_x': f.posX,
      'pos_y': f.posY,
      'width': f.width,
      'height': f.height,
      'rotation': f.rotation,
    }).eq('id', f.id);
  }

  Future<void> deleteFurniture(String id) async {
    await _db.from('furniture').delete().eq('id', id);
    await loadAll();
  }

  // ---------------------------------------------------------------------------
  // CRUD: items
  // ---------------------------------------------------------------------------

  Future<void> addItem({
    required String nome,
    String? storageUnitId,
    String? compartmentId,
    String? spaceId,
    String? categoria,
    String? informacaoAdicional,
    DateTime? dataAquisicao,
    String? fotoUrl,
  }) async {
    await _db.from('items').insert({
      'nome': nome,
      'storage_unit_id': storageUnitId,
      'compartment_id': compartmentId,
      'space_id': storageUnitId == null ? spaceId : null,
      'categoria': categoria,
      'informacao_adicional': informacaoAdicional,
      'data_aquisicao': dataAquisicao == null
          ? null
          : DateFormat('yyyy-MM-dd').format(dataAquisicao),
      'foto_url': fotoUrl,
    });
    await loadAll();
  }

  Future<void> moveItem(
    Item item,
    String? newUnitId, {
    String? spaceId,
    String? compartmentId,
  }) async {
    await _db.from('items').update({
      'storage_unit_id': newUnitId,
      'space_id': newUnitId == null ? spaceId : null,
      'compartment_id': compartmentId,
      'estado': 'guardado',
      'emprestado_a': null,
      'emprestado_em': null,
    }).eq('id', item.id);
    await loadAll();
  }

  Future<void> markBorrowed(Item item, String person) async {
    await _db.from('items').update({
      'estado': 'emprestado',
      'emprestado_a': person,
      'emprestado_em': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', item.id);
    await loadAll();
  }

  Future<void> markReturned(Item item) async {
    await _db.from('items').update({
      'estado': 'guardado',
      'emprestado_a': null,
      'emprestado_em': null,
    }).eq('id', item.id);
    await loadAll();
  }

  Future<void> markFound(Item item) async {
    await _db.from('items').update({'estado': 'guardado'}).eq('id', item.id);
    await loadAll();
  }

  Future<void> markMissing(Item item) async {
    await _db.from('items').update({'estado': 'desaparecido'}).eq('id', item.id);
    await loadAll();
  }

  /// Elimina permanentemente um ou vários itens.
  Future<void> deleteItems(Iterable<String> ids) async {
    final idList = ids.toList();
    if (idList.isEmpty) return;
    await _db.from('items').delete().inFilter('id', idList);
    await loadAll();
  }

  // ---------------------------------------------------------------------------
  // Fotos (bucket privado item-photos)
  // ---------------------------------------------------------------------------

  /// Faz upload da foto e devolve a URL pública (assinada).
  Future<String> uploadPhoto(
    Uint8List bytes,
    String fileName,
    String contentType,
  ) async {
    final userId = _db.auth.currentUser?.id;
    final path =
        '$userId/${DateTime.now().millisecondsSinceEpoch}_$fileName';
    await _db.storage.from(AppConfig.photosBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );
    return _db.storage.from(AppConfig.photosBucket).getPublicUrl(path);
  }
}
