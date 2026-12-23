import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_data.dart';
import 'package:onde_esta_shared/models/compartment.dart';
import 'package:onde_esta_shared/models/furniture.dart';
import 'package:onde_esta_shared/models/item.dart';
import 'package:onde_esta_shared/models/opening.dart';
import 'package:onde_esta_shared/models/space.dart';
import 'package:onde_esta_shared/models/storage_unit.dart';
import '../theme/app_theme.dart';
import 'item_form_screen.dart';

const double _kGrid = 80.0;
const double _kMargin = 60.0;
const double _kWallThickness = 10.0;
const double _kWallTapThreshold = 28.0;
const double _kOpenHitThreshold = 18.0;
const Color _kWallColor = Color(0xFF3B4252);

enum _EditTool { move, porta, janela, mobilia }

/// Vista interior de uma Divisão: a sala (paredes) com portas/janelas
/// e os Sistemas de Arrumação dispostos num mapa 2D.
class SpaceDetailScreen extends StatefulWidget {
  final Space space;
  final String? highlightUnitId;

  const SpaceDetailScreen({
    super.key,
    required this.space,
    this.highlightUnitId,
  });

  @override
  State<SpaceDetailScreen> createState() => _SpaceDetailScreenState();
}

class _SpaceDetailScreenState extends State<SpaceDetailScreen> {
  bool _editMode = false;
  _EditTool _tool = _EditTool.move;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppDataController>();
    final units = data.unitsOfSpace(widget.space.id);
    final openings = data.openingsOfSpace(widget.space.id);
    final furniture = data.furnitureOfSpace(widget.space.id);
    final looseItems = data.itemsOfSpaceDirect(widget.space.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.space.name),
        actions: [
          IconButton(
            tooltip: 'Adicionar sistema de arrumação',
            icon: const Icon(Icons.add),
            onPressed: () => _showAddUnitDialog(context),
          ),
          IconButton(
            tooltip: _editMode ? 'Concluir edição' : 'Editar planta',
            icon: Icon(_editMode ? Icons.check : Icons.edit_outlined),
            onPressed: () => setState(() {
              _editMode = !_editMode;
              _tool = _EditTool.move;
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _showSpaceItemsSheet,
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: Text(
                  looseItems.isEmpty
                      ? 'Itens na divisão'
                      : 'Itens na divisão (${looseItems.length})',
                ),
              ),
            ),
          ),
          Expanded(
            child: _UnitFloorplan(
              space: widget.space,
              units: units,
              openings: openings,
              furniture: furniture,
              highlightUnitId: widget.highlightUnitId,
              editMode: _editMode,
              tool: _tool,
              itemCountOf: (u) => data.itemsOfUnit(u.id).length,
              onOpen: _showUnitSheet,
              onEdit: _showEditUnitDialog,
              onPersist: data.updateUnit,
              onDeleteUnit: _confirmDeleteUnit,
              onAddOpening: (type, side, position) => data.addOpening(
                spaceId: widget.space.id,
                type: type,
                side: side,
                position: position,
              ),
              onDeleteOpening: data.deleteOpening,
              onAddFurniture: (tipo, posX, posY) async {
                await data.addFurniture(
                  spaceId: widget.space.id,
                  tipo: tipo,
                  posX: posX,
                  posY: posY,
                );
                if (mounted) {
                  setState(() {
                    _editMode = true;
                    _tool = _EditTool.move;
                  });
                }
              },
              onPersistFurniture: data.updateFurniture,
              onDeleteFurniture: _confirmDeleteFurniture,
            ),
          ),
          if (_editMode) _editToolbar(),
        ],
      ),
      floatingActionButton: _editMode
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showAddItem(context, null),
              icon: const Icon(Icons.add),
              label: const Text('Item'),
            ),
    );
  }

  Widget _editToolbar() {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _toolChip(_EditTool.move, Icons.open_with, 'Mover'),
            const SizedBox(width: 8),
            _toolChip(_EditTool.porta, Icons.door_front_door_outlined, 'Porta'),
            const SizedBox(width: 8),
            _toolChip(_EditTool.janela, Icons.window_outlined, 'Janela'),
            const SizedBox(width: 8),
            _toolChip(_EditTool.mobilia, Icons.chair_outlined, 'Mobília'),
          ],
        ),
      ),
    );
  }

  Widget _toolChip(_EditTool t, IconData icon, String label) {
    final selected = _tool == t;
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => setState(() => _tool = t),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 16,
              color: selected ? Colors.white : AppColors.textSecondary),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              )),
        ],
      ),
    );
  }

  Future<void> _showAddUnitDialog(BuildContext context) async {
    final data = context.read<AppDataController>();
    var tipo = kStorageUnitTypeDefault;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Novo sistema de arrumação'),
          content: DropdownButtonFormField<String>(
            initialValue: tipo,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Tipo'),
            items: [
              for (final t in kStorageUnitTypes)
                DropdownMenuItem(value: t.id, child: Text(t.label)),
            ],
            onChanged: (v) =>
                setDlg(() => tipo = v ?? kStorageUnitTypeDefault),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, {
                'tipo': tipo,
              }),
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      final posX = math.max(
        0.0,
        (widget.space.width - kStorageUnitDefaultWidth) / 2,
      );
      final posY = math.max(
        0.0,
        (widget.space.height - kStorageUnitDefaultHeight) / 2,
      );
      await data.addUnit(
        spaceId: widget.space.id,
        tipo: result['tipo'] ?? kStorageUnitTypeDefault,
        posX: posX,
        posY: posY,
      );
      if (mounted) {
        setState(() {
          _editMode = true;
          _tool = _EditTool.move;
        });
      }
    }
  }

  Future<void> _showEditUnitDialog(StorageUnit unit) async {
    final data = context.read<AppDataController>();
    var tipo = kStorageUnitTypes.any((t) => t.id == unit.tipo)
        ? unit.tipo
        : kStorageUnitTypeDefault;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Editar sistema de arrumação'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: tipo,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  for (final t in kStorageUnitTypes)
                    DropdownMenuItem(value: t.id, child: Text(t.label)),
                ],
                onChanged: (v) =>
                    setDlg(() => tipo = v ?? kStorageUnitTypeDefault),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, {
                'tipo': tipo,
              }),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      unit.tipo = result['tipo'] ?? kStorageUnitTypeDefault;
      await data.updateUnit(unit);
      if (mounted) setState(() {});
    }
  }

  Future<void> _showAddItem(BuildContext context, String? unitId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ItemFormScreen(
          initialUnitId: unitId,
          initialSpaceId: widget.space.id,
        ),
      ),
    );
  }

  Future<void> _showSpaceItemsSheet() async {
    final data = context.read<AppDataController>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final items = data.itemsOfSpaceDirect(widget.space.id);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Na divisão',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showAddItem(this.context, null);
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Item'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Sem itens diretamente nesta divisão.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: items.length,
                        itemBuilder: (_, i) => _ItemTile(
                          item: items[i],
                          selecting: false,
                          selected: false,
                          onToggleSelection: () {},
                          onLongPress: () {},
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteFurniture(Furniture f) async {
    final data = context.read<AppDataController>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover mobília?'),
        content: Text('Remover "${f.tipoLabel}" da divisão?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await data.deleteFurniture(f.id);
    }
  }

  Future<void> _confirmDeleteUnit(StorageUnit unit) async {
    final data = context.read<AppDataController>();
    final count = data.itemsOfUnit(unit.id).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover sistema de arrumação?'),
        content: Text(
          count == 0
              ? 'Este sistema de arrumação está vazio.'
              : 'Tem a certeza? Este sistema de arrumação tem $count '
                  '${count == 1 ? 'item' : 'itens'}. '
                  '${count == 1 ? 'O item será movido' : 'Os itens serão movidos'} '
                  'para o Lixo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await data.deleteUnitAndTrashItems(unit);
    }
  }

  // ---------------------------------------------------------------------------
  // Ficha de um sistema de arrumação (itens e ações)
  // ---------------------------------------------------------------------------

  Future<void> _showUnitSheet(StorageUnit unit) async {
    final data = context.read<AppDataController>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _UnitSheet(
        unit: unit,
        data: data,
        onAddItem: () {
          Navigator.pop(ctx);
          _showAddItem(context, unit.id);
        },
        onDeleteUnit: () {
          Navigator.pop(ctx);
          _confirmDeleteUnit(unit);
        },
      ),
    );
  }
}

/// Ficha de um sistema de arrumação, com seleção múltipla para apagar itens.
class _UnitSheet extends StatefulWidget {
  final StorageUnit unit;
  final AppDataController data;
  final VoidCallback onAddItem;
  final VoidCallback onDeleteUnit;

  const _UnitSheet({
    required this.unit,
    required this.data,
    required this.onAddItem,
    required this.onDeleteUnit,
  });

  @override
  State<_UnitSheet> createState() => _UnitSheetState();
}

class _UnitSheetState extends State<_UnitSheet> {
  bool _selecting = false;
  final Set<String> _selected = {};

  List<Compartment> get _compartments =>
      widget.data.compartmentsOfUnit(widget.unit.id);

  void _toggle(Item item) {
    setState(() {
      if (!_selected.add(item.id)) _selected.remove(item.id);
    });
  }

  void _startSelecting(Item item) {
    setState(() {
      _selecting = true;
      _selected
        ..clear()
        ..add(item.id);
    });
  }

  void _cancelSelection() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggleAll(List<Item> items) {
    setState(() {
      if (_selected.length == items.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(items.map((i) => i.id));
      }
    });
  }

  Future<void> _deleteSelected() async {
    final ids = _selected.toList();
    if (ids.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          ids.length == 1
              ? 'Apagar item permanentemente?'
              : 'Apagar ${ids.length} itens permanentemente?',
        ),
        content: const Text('Esta ação é permanente e não pode ser desfeita.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.data.deleteItems(ids);
    if (!mounted) return;
    _cancelSelection();
  }

  Future<void> _addCompartment() async {
    final name = TextEditingController();
    final ok = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nova zona'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nome (ex.: Gaveta 1)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, name.text.trim()),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
    if (ok != null && ok.isNotEmpty) {
      await widget.data.addCompartment(
        storageUnitId: widget.unit.id,
        name: ok,
      );
    }
  }

  Future<void> _renameCompartment(Compartment c) async {
    final name = TextEditingController(text: c.name);
    final ok = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renomear zona'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nome'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, name.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (ok != null && ok.isNotEmpty && ok != c.name) {
      await widget.data.renameCompartment(c, ok);
    }
  }

  Future<void> _deleteCompartment(Compartment c) async {
    final count = widget.data.itemsOfCompartment(c.id).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar zona?'),
        content: Text(
          count == 0
              ? 'Esta zona está vazia.'
              : 'Esta zona tem $count ${count == 1 ? 'item' : 'itens'}. '
                  '${count == 1 ? 'O item fica' : 'Os itens ficam'} sem zona.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.data.deleteCompartment(c.id);
    }
  }

  Future<void> _moveCompartment(Compartment c, int delta) async {
    final list = _compartments.toList();
    final idx = list.indexWhere((e) => e.id == c.id);
    final target = idx + delta;
    if (idx < 0 || target < 0 || target >= list.length) return;
    final tmp = list[idx];
    list[idx] = list[target];
    list[target] = tmp;
    await widget.data.reorderCompartments(list);
  }

  Widget _compartmentTile(Compartment c) {
    final count = widget.data.itemsOfCompartment(c.id).length;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.view_agenda_outlined,
          color: AppColors.textSecondary),
      title: Text(c.name,
          style: const TextStyle(color: AppColors.textPrimary)),
      subtitle: Text(
        count == 0 ? 'Sem itens' : '$count ${count == 1 ? 'item' : 'itens'}',
        style: const TextStyle(color: AppColors.textSecondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Subir',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_upward, size: 18),
            onPressed: () => _moveCompartment(c, -1),
          ),
          IconButton(
            tooltip: 'Descer',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_downward, size: 18),
            onPressed: () => _moveCompartment(c, 1),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
            onSelected: (a) => a == 'rename'
                ? _renameCompartment(c)
                : _deleteCompartment(c),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Renomear')),
              PopupMenuItem(
                value: 'delete',
                child: Text('Apagar zona',
                    style: TextStyle(color: AppColors.danger)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _groupHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 2),
      child: Text(
        '$title · $count',
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _itemTile(Item item) {
    return _ItemTile(
      item: item,
      selecting: _selecting,
      selected: _selected.contains(item.id),
      onToggleSelection: () => _toggle(item),
      onLongPress: () => _startSelecting(item),
    );
  }

  List<Widget> _zonesSection(List<Compartment> compartments) {
    return [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Zonas internas',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: _addCompartment,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Zona'),
          ),
        ],
      ),
      if (compartments.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Sem zonas. Adiciona, por ex., "Parte de cima" ou "Gaveta 1".',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        )
      else
        for (final c in compartments) _compartmentTile(c),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.data,
      builder: (context, _) {
        final items = widget.data.itemsOfUnit(widget.unit.id);
        final compartments = _compartments;
        final selectedCount =
            items.where((i) => _selected.contains(i.id)).length;
        final looseItems =
            items.where((i) => i.compartmentId == null).toList();

        final itemWidgets = <Widget>[];
        if (items.isEmpty) {
          itemWidgets.add(const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Sem itens.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ));
        } else if (compartments.isEmpty) {
          itemWidgets.addAll(items.map(_itemTile));
        } else {
          for (final c in compartments) {
            final its =
                items.where((i) => i.compartmentId == c.id).toList();
            if (its.isEmpty) continue;
            itemWidgets.add(_groupHeader(c.name, its.length));
            itemWidgets.addAll(its.map(_itemTile));
          }
          if (looseItems.isNotEmpty) {
            itemWidgets.add(_groupHeader('Sem zona', looseItems.length));
            itemWidgets.addAll(looseItems.map(_itemTile));
          }
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.unit.fullName,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_selecting)
                      TextButton(
                        onPressed: _cancelSelection,
                        child: const Text('Cancelar'),
                      )
                    else if (items.isNotEmpty)
                      IconButton(
                        tooltip: 'Selecionar itens',
                        icon: const Icon(Icons.checklist,
                            color: AppColors.textSecondary),
                        onPressed: () => setState(() => _selecting = true),
                      ),
                    if (!_selecting)
                      Text(
                        items.isEmpty
                            ? 'Sem itens'
                            : '${items.length} ${items.length == 1 ? 'item' : 'itens'}',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      ..._zonesSection(compartments),
                      const Divider(height: 24),
                      ...itemWidgets,
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_selecting)
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => _toggleAll(items),
                        child: Text(
                          selectedCount == items.length
                              ? 'Limpar seleção'
                              : 'Selecionar todos',
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        onPressed:
                            selectedCount == 0 ? null : _deleteSelected,
                        icon: const Icon(Icons.delete_outline),
                        label: Text('Apagar ($selectedCount)'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.danger,
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onAddItem,
                          icon: const Icon(Icons.add),
                          label: const Text('Item'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: widget.onDeleteUnit,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Apagar'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Mapa 2D da divisão: paredes + portas/janelas + sistemas de arrumação
// ---------------------------------------------------------------------------

class _UnitFloorplan extends StatefulWidget {
  final Space space;
  final List<StorageUnit> units;
  final List<Opening> openings;
  final List<Furniture> furniture;
  final String? highlightUnitId;
  final bool editMode;
  final _EditTool tool;
  final int Function(StorageUnit) itemCountOf;
  final void Function(StorageUnit) onOpen;
  final void Function(StorageUnit) onEdit;
  final Future<void> Function(StorageUnit) onPersist;
  final Future<void> Function(StorageUnit) onDeleteUnit;
  final Future<void> Function(String type, String side, double position)
      onAddOpening;
  final Future<void> Function(String id) onDeleteOpening;
  final Future<void> Function(String tipo, double posX, double posY)
      onAddFurniture;
  final Future<void> Function(Furniture) onPersistFurniture;
  final Future<void> Function(Furniture) onDeleteFurniture;

  const _UnitFloorplan({
    required this.space,
    required this.units,
    required this.openings,
    required this.furniture,
    this.highlightUnitId,
    required this.editMode,
    required this.tool,
    required this.itemCountOf,
    required this.onOpen,
    required this.onEdit,
    required this.onPersist,
    required this.onDeleteUnit,
    required this.onAddOpening,
    required this.onDeleteOpening,
    required this.onAddFurniture,
    required this.onPersistFurniture,
    required this.onDeleteFurniture,
  });

  @override
  State<_UnitFloorplan> createState() => _UnitFloorplanState();
}

class _UnitFloorplanState extends State<_UnitFloorplan> {
  static const double _minUnitSize = 0.8;
  static const double _minFurnitureSize = 0.5;

  final TransformationController _controller = TransformationController();
  bool _didFit = false;

  // A sala usa as mesmas proporções (largura/altura) da planta inicial,
  // ampliadas pelo tamanho da célula interior (_kGrid, 2x a planta).
  Rect get _room {
    final w = math.max(1.0, widget.space.width) * _kGrid;
    final h = math.max(1.0, widget.space.height) * _kGrid;
    return Rect.fromLTWH(_kMargin, _kMargin, w, h);
  }

  double get _canvasW => _room.right + _kMargin;
  double get _canvasH => _room.bottom + _kMargin;

  bool get _canPlaceOpening =>
      widget.editMode &&
      (widget.tool == _EditTool.porta || widget.tool == _EditTool.janela);

  bool get _canPlaceFurniture =>
      widget.editMode && widget.tool == _EditTool.mobilia;

  bool get _canTapCanvas => _canPlaceOpening || _canPlaceFurniture;

  bool get _canMoveUnits =>
      widget.editMode && widget.tool == _EditTool.move;

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final canvasW = _canvasW;
    final canvasH = _canvasH;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        if (!_didFit && viewport.width > 0 && viewport.height > 0) {
          _didFit = true;
          final scale = math.min(
            viewport.width / canvasW,
            viewport.height / canvasH,
          );
          final tx = (viewport.width - canvasW * scale) / 2;
          final ty = (viewport.height - canvasH * scale) / 2;
          _controller.value = Matrix4.identity()
            ..translateByDouble(tx, ty, 0.0, 1.0)
            ..scaleByDouble(scale, scale, 1.0, 1.0);
        }
        return InteractiveViewer(
          transformationController: _controller,
          constrained: false,
          minScale: 0.05,
          maxScale: 5.0,
          boundaryMargin: const EdgeInsets.all(double.infinity),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _canTapCanvas ? _handleCanvasTap : null,
            child: SizedBox(
              width: canvasW,
              height: canvasH,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _GridPainter(grid: _kGrid)),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter:
                          _RoomPainter(room: room, openings: widget.openings),
                    ),
                  ),
                  for (final u in widget.units) _buildUnit(u),
                  for (final f in widget.furniture) _buildFurniture(f),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  double _effectiveWidth(StorageUnit u) =>
      (u.isVertical ? u.height : u.width) * _kGrid;
  double _effectiveHeight(StorageUnit u) =>
      (u.isVertical ? u.width : u.height) * _kGrid;

  void _rotateUnit(StorageUnit u) {
    final room = _room;
    setState(() {
      u.rotation = (u.rotation + 90) % 360;
      final maxX =
          math.max(0.0, (room.width - _effectiveWidth(u)) / _kGrid);
      final maxY =
          math.max(0.0, (room.height - _effectiveHeight(u)) / _kGrid);
      u.posX = u.posX.clamp(0.0, maxX).toDouble();
      u.posY = u.posY.clamp(0.0, maxY).toDouble();
    });
    widget.onPersist(u);
  }

  void _resizeUnit(StorageUnit u, Offset delta) {
    final room = _room;
    setState(() {
      final maxOuterW = math.max(0.0, (room.width - u.posX * _kGrid) / _kGrid);
      final maxOuterH = math.max(0.0, (room.height - u.posY * _kGrid) / _kGrid);
      final outerW = (_effectiveWidth(u) / _kGrid + delta.dx / _kGrid)
          .clamp(_minUnitSize, math.max(_minUnitSize, maxOuterW))
          .toDouble();
      final outerH = (_effectiveHeight(u) / _kGrid + delta.dy / _kGrid)
          .clamp(_minUnitSize, math.max(_minUnitSize, maxOuterH))
          .toDouble();
      if (u.isVertical) {
        u.width = outerH;
        u.height = outerW;
      } else {
        u.width = outerW;
        u.height = outerH;
      }
    });
  }

  Widget _buildUnit(StorageUnit u) {
    final count = widget.itemCountOf(u);
    final room = _room;
    final w = _effectiveWidth(u);
    final h = _effectiveHeight(u);
    final maxX = math.max(0.0, (room.width - w) / _kGrid);
    final maxY = math.max(0.0, (room.height - h) / _kGrid);
    final style = _storageStyleFor(u.tipo);
    final custom = u.tipo != kStorageUnitTypeDefault;
    final highlight = widget.highlightUnitId == u.id;
    final turns = (u.rotation ~/ 90) % 4;
    return Positioned(
      left: room.left + u.posX * _kGrid,
      top: room.top + u.posY * _kGrid,
      width: w,
      height: h,
      child: GestureDetector(
        onTap: widget.editMode ? () => widget.onEdit(u) : () => widget.onOpen(u),
        onPanUpdate: _canMoveUnits
            ? (d) {
                setState(() {
                  u.posX =
                      (u.posX + d.delta.dx / _kGrid).clamp(0, maxX).toDouble();
                  u.posY =
                      (u.posY + d.delta.dy / _kGrid).clamp(0, maxY).toDouble();
                });
              }
            : null,
        onPanEnd: _canMoveUnits ? (_) => widget.onPersist(u) : null,
        child: Stack(
          children: [
            RotatedBox(
              quarterTurns: turns,
              child: SizedBox(
                width: u.width * _kGrid,
                height: u.height * _kGrid,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: highlight
                        ? Color.alphaBlend(
                            AppColors.primary.withValues(alpha: 0.16),
                            AppColors.surface,
                          )
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(style.radius),
                    border: Border.all(
                      color: highlight
                          ? AppColors.primary
                          : custom
                              ? style.color.withValues(alpha: 0.45)
                              : AppColors.border,
                      width: highlight ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        color: highlight
                            ? AppColors.primary
                            : custom
                                ? style.color
                                : Colors.transparent,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: style.color.withValues(
                                          alpha: custom ? 0.16 : 0.0),
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                    child: Icon(
                                      style.icon,
                                      size: 16,
                                      color: style.color,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      u.fullName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                count == 0
                                    ? 'Sem itens'
                                    : '$count ${count == 1 ? 'item' : 'itens'}',
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_canMoveUnits)
              Positioned(
                top: 2,
                right: 2,
                child: Tooltip(
                  message: 'Rodar 90°',
                  child: GestureDetector(
                    onTap: () => _rotateUnit(u),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary),
                      ),
                      child: const Icon(
                        Icons.rotate_right,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            if (_canMoveUnits)
              Positioned(
                left: 2,
                bottom: 2,
                child: Tooltip(
                  message: 'Remover',
                  child: GestureDetector(
                    onTap: () => widget.onDeleteUnit(u),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.danger),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ),
              ),
            if (_canMoveUnits)
              Positioned(
                right: 0,
                bottom: 0,
                child: Tooltip(
                  message: 'Redimensionar',
                  child: GestureDetector(
                    onPanUpdate: (d) => _resizeUnit(u, d.delta),
                    onPanEnd: (_) => widget.onPersist(u),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(10),
                          bottomRight: Radius.circular(10),
                        ),
                      ),
                      child: const Icon(Icons.open_in_full,
                          size: 12, color: Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  double _effectiveFurnitureWidth(Furniture f) =>
      (f.isVertical ? f.height : f.width) * _kGrid;
  double _effectiveFurnitureHeight(Furniture f) =>
      (f.isVertical ? f.width : f.height) * _kGrid;

  void _rotateFurniture(Furniture f) {
    final room = _room;
    setState(() {
      f.rotation = (f.rotation + 90) % 360;
      final maxX =
          math.max(0.0, (room.width - _effectiveFurnitureWidth(f)) / _kGrid);
      final maxY =
          math.max(0.0, (room.height - _effectiveFurnitureHeight(f)) / _kGrid);
      f.posX = f.posX.clamp(0.0, maxX).toDouble();
      f.posY = f.posY.clamp(0.0, maxY).toDouble();
    });
    widget.onPersistFurniture(f);
  }

  void _resizeFurniture(Furniture f, Offset delta) {
    final room = _room;
    setState(() {
      final maxOuterW =
          math.max(0.0, (room.width - f.posX * _kGrid) / _kGrid);
      final maxOuterH =
          math.max(0.0, (room.height - f.posY * _kGrid) / _kGrid);
      final outerW = (_effectiveFurnitureWidth(f) / _kGrid + delta.dx / _kGrid)
          .clamp(_minFurnitureSize, math.max(_minFurnitureSize, maxOuterW))
          .toDouble();
      final outerH = (_effectiveFurnitureHeight(f) / _kGrid + delta.dy / _kGrid)
          .clamp(_minFurnitureSize, math.max(_minFurnitureSize, maxOuterH))
          .toDouble();
      if (f.isVertical) {
        f.width = outerH;
        f.height = outerW;
      } else {
        f.width = outerW;
        f.height = outerH;
      }
    });
  }

  Widget _buildFurniture(Furniture f) {
    final room = _room;
    final w = _effectiveFurnitureWidth(f);
    final h = _effectiveFurnitureHeight(f);
    final maxX = math.max(0.0, (room.width - w) / _kGrid);
    final maxY = math.max(0.0, (room.height - h) / _kGrid);
    final style = _furnitureStyleFor(f.tipo);
    final turns = (f.rotation ~/ 90) % 4;
    return Positioned(
      left: room.left + f.posX * _kGrid,
      top: room.top + f.posY * _kGrid,
      width: w,
      height: h,
      child: GestureDetector(
        onTap:
            _canPlaceFurniture ? () => widget.onDeleteFurniture(f) : null,
        onPanUpdate: _canMoveUnits
            ? (d) {
                setState(() {
                  f.posX =
                      (f.posX + d.delta.dx / _kGrid).clamp(0.0, maxX).toDouble();
                  f.posY =
                      (f.posY + d.delta.dy / _kGrid).clamp(0.0, maxY).toDouble();
                });
              }
            : null,
        onPanEnd: _canMoveUnits ? (_) => widget.onPersistFurniture(f) : null,
        child: Stack(
          children: [
            RotatedBox(
              quarterTurns: turns,
              child: SizedBox(
                width: f.width * _kGrid,
                height: f.height * _kGrid,
                child: Container(
                  decoration: BoxDecoration(
                    color: style.color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: style.color.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(style.icon, color: style.color, size: 26),
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          f.tipoLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_canMoveUnits)
              Positioned(
                top: 2,
                right: 2,
                child: Tooltip(
                  message: 'Rodar 90°',
                  child: GestureDetector(
                    onTap: () => _rotateFurniture(f),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary),
                      ),
                      child: const Icon(
                        Icons.rotate_right,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            if (_canMoveUnits)
              Positioned(
                left: 2,
                bottom: 2,
                child: Tooltip(
                  message: 'Remover',
                  child: GestureDetector(
                    onTap: () => widget.onDeleteFurniture(f),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.danger),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ),
              ),
            if (_canMoveUnits)
              Positioned(
                right: 0,
                bottom: 0,
                child: Tooltip(
                  message: 'Redimensionar',
                  child: GestureDetector(
                    onPanUpdate: (d) => _resizeFurniture(f, d.delta),
                    onPanEnd: (_) => widget.onPersistFurniture(f),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(10),
                          bottomRight: Radius.circular(10),
                        ),
                      ),
                      child: const Icon(Icons.open_in_full,
                          size: 12, color: Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Furniture? _hitFurniture(Offset pos) {
    final room = _room;
    for (final f in widget.furniture) {
      final w = _effectiveFurnitureWidth(f);
      final h = _effectiveFurnitureHeight(f);
      final rect = Rect.fromLTWH(
        room.left + f.posX * _kGrid,
        room.top + f.posY * _kGrid,
        w,
        h,
      );
      if (rect.inflate(6).contains(pos)) return f;
    }
    return null;
  }

  Future<String?> _showFurnitureTypeDialog() async {
    var tipo = kFurnitureTypeDefault;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Nova mobília'),
          content: DropdownButtonFormField<String>(
            initialValue: tipo,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Tipo'),
            items: [
              for (final t in kFurnitureTypes)
                DropdownMenuItem(value: t.id, child: Text(t.label)),
            ],
            onChanged: (v) =>
                setDlg(() => tipo = v ?? kFurnitureTypeDefault),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, {'tipo': tipo}),
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    return result?['tipo'];
  }

  Future<void> _handleCanvasTap(TapUpDetails d) async {
    final pos = d.localPosition;

    if (_canPlaceFurniture) {
      final hit = _hitFurniture(pos);
      if (hit != null) {
        widget.onDeleteFurniture(hit);
        return;
      }
      if (!_room.contains(pos)) return;
      final tipo = await _showFurnitureTypeDialog();
      if (tipo == null) return;
      final room = _room;
      final maxX =
          math.max(0.0, room.width / _kGrid - kFurnitureDefaultWidth);
      final maxY =
          math.max(0.0, room.height / _kGrid - kFurnitureDefaultHeight);
      final x = ((pos.dx - room.left) / _kGrid).clamp(0.0, maxX).toDouble();
      final y = ((pos.dy - room.top) / _kGrid).clamp(0.0, maxY).toDouble();
      widget.onAddFurniture(tipo, x, y);
      return;
    }

    final type = widget.tool == _EditTool.porta ? 'porta' : 'janela';

    final hit = _hitOpening(pos);
    if (hit != null) {
      widget.onDeleteOpening(hit.id);
      return;
    }

    final wall = _nearestWall(pos);
    if (wall != null) {
      widget.onAddOpening(type, wall.side, wall.position);
    }
  }

  Opening? _hitOpening(Offset pos) {
    final room = _room;
    for (final o in widget.openings) {
      final rect = _openingHitRect(room, o).inflate(_kOpenHitThreshold);
      if (rect.contains(pos)) return o;
    }
    return null;
  }

  _WallHit? _nearestWall(Offset p) {
    final room = _room;
    final candidates = <_WallHit>[
      _nearestH(p, room.left, room.right, room.top, 'norte', room.width),
      _nearestH(p, room.left, room.right, room.bottom, 'sul', room.width),
      _nearestV(p, room.top, room.bottom, room.left, 'oeste', room.height),
      _nearestV(p, room.top, room.bottom, room.right, 'este', room.height),
    ];
    candidates.sort((a, b) => a.distance.compareTo(b.distance));
    final best = candidates.first;
    return best.distance <= _kWallTapThreshold ? best : null;
  }

  _WallHit _nearestH(
      Offset p, double x0, double x1, double y, String side, double length) {
    final cx = p.dx.clamp(x0, x1).toDouble();
    final nearest = Offset(cx, y);
    return _WallHit(side, ((cx - x0) / length).clamp(0.0, 1.0).toDouble(),
        (p - nearest).distance);
  }

  _WallHit _nearestV(
      Offset p, double y0, double y1, double x, String side, double length) {
    final cy = p.dy.clamp(y0, y1).toDouble();
    final nearest = Offset(x, cy);
    return _WallHit(side, ((cy - y0) / length).clamp(0.0, 1.0).toDouble(),
        (p - nearest).distance);
  }
}

class _WallHit {
  final String side;
  final double position;
  final double distance;

  _WallHit(this.side, this.position, this.distance);
}

Offset _openingCenter(Rect room, Opening o) {
  switch (o.side) {
    case 'norte':
      return Offset(room.left + o.position * room.width, room.top);
    case 'sul':
      return Offset(room.left + o.position * room.width, room.bottom);
    case 'oeste':
      return Offset(room.left, room.top + o.position * room.height);
    case 'este':
      return Offset(room.right, room.top + o.position * room.height);
  }
  return Offset.zero;
}

Rect _openingHitRect(Rect room, Opening o) {
  final center = _openingCenter(room, o);
  final length = o.isPorta ? 64.0 : 48.0;
  final horizontal = o.side == 'norte' || o.side == 'sul';
  return horizontal
      ? Rect.fromCenter(
          center: center, width: length, height: _kWallThickness)
      : Rect.fromCenter(
          center: center, width: _kWallThickness, height: length);
}

class _GridPainter extends CustomPainter {
  final double grid;

  _GridPainter({required this.grid});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.4)
      ..strokeWidth = 0.5;

    for (double x = 0; x <= size.width; x += grid) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += grid) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.grid != grid;
}

class _RoomPainter extends CustomPainter {
  final Rect room;
  final List<Opening> openings;

  _RoomPainter({required this.room, required this.openings});

  @override
  void paint(Canvas canvas, Size size) {
    final wallPaint = Paint()
      ..color = _kWallColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _kWallThickness
      ..strokeCap = StrokeCap.square;
    canvas.drawRect(room, wallPaint);

    for (final o in openings) {
      _paintOpening(canvas, o);
    }
  }

  void _paintOpening(Canvas canvas, Opening o) {
    final length = o.isPorta ? 64.0 : 48.0;
    final center = _openingCenter(room, o);
    final horizontal = o.side == 'norte' || o.side == 'sul';

    // Rasgo na parede (apaga a parede nesse ponto).
    final gap = horizontal
        ? Rect.fromCenter(
            center: center, width: length, height: _kWallThickness + 8)
        : Rect.fromCenter(
            center: center, width: _kWallThickness + 8, height: length);
    canvas.drawRect(gap, Paint()..color = AppColors.background);

    final paint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    if (o.isPorta) {
      _paintDoor(canvas, o, center, length, paint);
    } else {
      _paintWindow(canvas, center, length, horizontal, paint);
    }
  }

  void _paintDoor(
      Canvas canvas, Opening o, Offset center, double length, Paint paint) {
    final wallDir = _wallDir(o.side);
    final inwardDir = _inwardDir(o.side);
    final hinge = center - wallDir * (length / 2);
    final leafEnd = hinge + inwardDir * length;

    canvas.drawLine(hinge, leafEnd, paint);

    final a0 = math.atan2(wallDir.dy, wallDir.dx);
    final a1 = math.atan2(inwardDir.dy, inwardDir.dx);
    var sweep = a1 - a0;
    while (sweep > math.pi) {
      sweep -= 2 * math.pi;
    }
    while (sweep < -math.pi) {
      sweep += 2 * math.pi;
    }
    canvas.drawArc(
      Rect.fromCircle(center: hinge, radius: length),
      a0,
      sweep,
      false,
      paint,
    );
  }

  void _paintWindow(Canvas canvas, Offset center, double length,
      bool horizontal, Paint paint) {
    final offset = _kWallThickness / 4;
    if (horizontal) {
      canvas.drawLine(Offset(center.dx - length / 2, center.dy - offset),
          Offset(center.dx + length / 2, center.dy - offset), paint);
      canvas.drawLine(Offset(center.dx - length / 2, center.dy + offset),
          Offset(center.dx + length / 2, center.dy + offset), paint);
    } else {
      canvas.drawLine(Offset(center.dx - offset, center.dy - length / 2),
          Offset(center.dx - offset, center.dy + length / 2), paint);
      canvas.drawLine(Offset(center.dx + offset, center.dy - length / 2),
          Offset(center.dx + offset, center.dy + length / 2), paint);
    }
  }

  Offset _wallDir(String side) {
    switch (side) {
      case 'norte':
      case 'sul':
        return const Offset(1, 0);
      default:
        return const Offset(0, 1);
    }
  }

  Offset _inwardDir(String side) {
    switch (side) {
      case 'norte':
        return const Offset(0, 1);
      case 'sul':
        return const Offset(0, -1);
      case 'oeste':
        return const Offset(1, 0);
      default: // este
        return const Offset(-1, 0);
    }
  }

  @override
  bool shouldRepaint(covariant _RoomPainter old) =>
      old.room != room || old.openings != openings;
}

class _ItemTile extends StatelessWidget {
  final Item item;
  final bool selecting;
  final bool selected;
  final VoidCallback onToggleSelection;
  final VoidCallback onLongPress;

  const _ItemTile({
    required this.item,
    required this.selecting,
    required this.selected,
    required this.onToggleSelection,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final color = _estadoColor(item.estado);
    if (selecting) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Checkbox(
          value: selected,
          onChanged: (_) => onToggleSelection(),
        ),
        title: Text(item.nome,
            style: const TextStyle(color: AppColors.textPrimary)),
        subtitle: Text(item.estadoLabel, style: TextStyle(color: color)),
        onTap: onToggleSelection,
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: CircleAvatar(
        radius: 4,
        backgroundColor: color,
      ),
      title: Text(item.nome,
          style: const TextStyle(color: AppColors.textPrimary)),
      subtitle: Text(item.estadoLabel, style: TextStyle(color: color)),
      onLongPress: onLongPress,
      trailing: PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
        onSelected: (action) => _handleAction(context, action),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'mover', child: Text('Mover')),
          PopupMenuItem(value: 'emprestado', child: Text('Emprestado')),
          PopupMenuItem(value: 'desaparecido', child: Text('Desaparecido')),
          PopupMenuItem(
            value: 'apagar',
            child: Text('Apagar', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }

  Future<void> _handleAction(BuildContext context, String action) async {
    final data = context.read<AppDataController>();
    switch (action) {
      case 'mover':
        await _showMoveDialog(context, data);
        break;
      case 'emprestado':
        await _showBorrowDialog(context, data);
        break;
      case 'desaparecido':
        await data.markMissing(item);
        break;
      case 'apagar':
        await _confirmDelete(context, data);
        break;
    }
  }

  Future<void> _showMoveDialog(
      BuildContext context, AppDataController data) async {
    var selected = item.storageUnitId != null
        ? item.storageUnitId!
        : item.spaceId != null
            ? 'space:${item.spaceId}'
            : '';
    var compartment = item.compartmentId ?? '';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final isUnit =
              selected.isNotEmpty && !selected.startsWith('space:');
          final comps =
              isUnit ? data.compartmentsOfUnit(selected) : const <Compartment>[];
          return AlertDialog(
            title: const Text('Mover para'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<String>(
                  value: selected,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(
                        value: '', child: Text('Sem localização')),
                    for (final s in data.spaces)
                      DropdownMenuItem(
                        value: 'space:${s.id}',
                        child: Text(
                          '${s.name} (só na divisão)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    for (final u in data.units)
                      DropdownMenuItem(
                        value: u.id,
                        child: Text(_unitLabel(data, u),
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setDlg(() {
                    selected = v ?? '';
                    compartment = '';
                  }),
                ),
                if (comps.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButton<String>(
                    value: compartment,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('Sem zona específica')),
                      for (final c in comps)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) =>
                        setDlg(() => compartment = v ?? ''),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Mover'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true) {
      if (selected.startsWith('space:')) {
        await data.moveItem(item, null, spaceId: selected.substring(6));
      } else {
        await data.moveItem(
          item,
          selected.isEmpty ? null : selected,
          compartmentId: compartment.isEmpty ? null : compartment,
        );
      }
    }
  }

  Future<void> _showBorrowDialog(
      BuildContext context, AppDataController data) async {
    final person = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Emprestado a'),
        content: TextField(
          controller: person,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nome da pessoa'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok == true && person.text.trim().isNotEmpty) {
      await data.markBorrowed(item, person.text.trim());
    }
  }

  Future<void> _confirmDelete(
      BuildContext context, AppDataController data) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar item permanentemente?'),
        content: const Text('Esta ação é permanente e não pode ser desfeita.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await data.deleteItems([item.id]);
    }
  }
}

class _StorageStyle {
  final IconData icon;
  final Color color;
  final double radius;

  const _StorageStyle(this.icon, this.color, this.radius);
}

/// Pequenas variações visuais na planta 2D conforme o tipo escolhido.
_StorageStyle _storageStyleFor(String tipo) => switch (tipo) {
      'armario' =>
        const _StorageStyle(Icons.door_sliding_outlined, Color(0xFF8B7CF6), 8),
      'guarda_fatos' =>
        const _StorageStyle(Icons.checkroom, Color(0xFF4F8CFF), 10),
      'secretaria' =>
        const _StorageStyle(Icons.desk_outlined, Color(0xFF30A46C), 6),
      'gavetas' => const _StorageStyle(Icons.inbox_outlined, Color(0xFFFFB224), 6),
      'mesa_cabeceira' =>
        const _StorageStyle(Icons.nightlight_outlined, Color(0xFF9B8AFB), 12),
      'cama' => const _StorageStyle(Icons.bed_outlined, Color(0xFFF76B8A), 16),
      'estante' =>
        const _StorageStyle(Icons.menu_book_outlined, Color(0xFF2DB7C4), 6),
      'comoda' =>
        const _StorageStyle(Icons.view_module_outlined, Color(0xFFE8A87C), 8),
      'sapateira' =>
        const _StorageStyle(Icons.style_outlined, Color(0xFFC084FC), 8),
      'caixa' => const _StorageStyle(Icons.archive_outlined, Color(0xFFC9A227), 10),
      'prateleira' =>
        const _StorageStyle(Icons.grid_view_outlined, Color(0xFF6B9BD1), 4),
      'aparador' =>
        const _StorageStyle(Icons.countertops_outlined, Color(0xFF8CA6A0), 8),
      'mesa' =>
        const _StorageStyle(Icons.table_restaurant_outlined, Color(0xFFB08968), 10),
      'movel_tv' =>
        const _StorageStyle(Icons.tv_outlined, Color(0xFF7A8CFF), 8),
      'movel_superior_parede' =>
        const _StorageStyle(Icons.kitchen_outlined, Color(0xFF7FB3D5), 4),
      'arca' => const _StorageStyle(Icons.all_inbox_outlined, Color(0xFFA98467), 8),
      _ => const _StorageStyle(Icons.inventory_2_outlined, AppColors.textSecondary, 10),
    };

class _FurnitureStyle {
  final IconData icon;
  final Color color;

  const _FurnitureStyle(this.icon, this.color);
}

/// Aspeto visual de cada tipo de mobília no mapa 2D.
_FurnitureStyle _furnitureStyleFor(String tipo) => switch (tipo) {
      'sanita' => const _FurnitureStyle(Icons.wc, Color(0xFF7FB3D5)),
      'chuveiro' => const _FurnitureStyle(Icons.shower, Color(0xFF4F8CFF)),
      'fogao' =>
        const _FurnitureStyle(Icons.local_fire_department, Color(0xFFFF8A5C)),
      'frigorifico' => const _FurnitureStyle(Icons.kitchen, Color(0xFF6B9BD1)),
      'lava_loicas' => const _FurnitureStyle(Icons.wash, Color(0xFF2DB7C4)),
      'cadeira' => const _FurnitureStyle(Icons.chair, Color(0xFFE8A87C)),
      'outro' => const _FurnitureStyle(Icons.weekend, Color(0xFF9CA3AF)),
      _ => const _FurnitureStyle(Icons.weekend, AppColors.textSecondary),
    };

String _unitLabel(AppDataController data, StorageUnit u) {
  final space = data.spaceById(u.spaceId);
  return '${space?.name ?? '?'} — ${u.fullName}';
}

Color _estadoColor(String estado) => switch (estado) {
      'emprestado' => AppColors.warning,
      'desaparecido' => AppColors.danger,
      'lixo' => AppColors.textSecondary,
      _ => AppColors.success,
    };
