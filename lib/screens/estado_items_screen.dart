import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_data.dart';
import 'package:onde_esta_shared/models/item.dart';
import '../theme/app_theme.dart';

/// Página com a lista de itens emprestados ou desaparecidos.
class EstadoItemsScreen extends StatelessWidget {
  /// 'emprestado' ou 'desaparecido'.
  final String estado;

  const EstadoItemsScreen({super.key, required this.estado});

  bool get _isEmprestado => estado == 'emprestado';

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppDataController>();
    final items =
        _isEmprestado ? data.borrowedItems : data.missingItems;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEmprestado ? 'Emprestados' : 'Desaparecidos'),
      ),
      body: items.isEmpty
          ? _emptyState()
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _itemCard(context, data, items[i]),
            ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _isEmprestado ? Icons.share_outlined : Icons.search_off,
            size: 48,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            _isEmprestado
                ? 'Sem itens emprestados.'
                : 'Sem itens desaparecidos.',
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            _isEmprestado
                ? 'Quando marcares um item como emprestado, aparece aqui.'
                : 'Quando marcares um item como desaparecido, aparece aqui.',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _itemCard(BuildContext context, AppDataController data, Item item) {
    final color = _isEmprestado ? AppColors.warning : AppColors.danger;
    final icon = _isEmprestado ? Icons.share_outlined : Icons.search_off;
    final local = data.itemLocation(item);
    final String subtitle;
    if (_isEmprestado) {
      final quem = item.emprestadoA?.trim();
      final titular = (quem == null || quem.isEmpty)
          ? 'Emprestado'
          : 'Emprestado a $quem';
      subtitle = local == null ? titular : '$titular · $local';
    } else {
      subtitle = local == null
          ? 'Desaparecido'
          : 'Desaparecido · Último local: $local';
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(item.nome,
            style: const TextStyle(color: AppColors.textPrimary)),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
          onSelected: (action) => _handleAction(context, data, item, action),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'return',
              child: Text(_isEmprestado ? 'Devolver' : 'Encontrado'),
            ),
            const PopupMenuItem(
              value: 'apagar',
              child: Text('Apagar', style: TextStyle(color: AppColors.danger)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    AppDataController data,
    Item item,
    String action,
  ) async {
    if (action == 'return') {
      await (_isEmprestado
          ? data.markReturned(item)
          : data.markFound(item));
      return;
    }
    if (action == 'apagar') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Apagar item permanentemente?'),
          content: const Text(
              'Esta ação é permanente e não pode ser desfeita.'),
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
}
