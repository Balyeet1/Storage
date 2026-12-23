import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_data.dart';
import '../controllers/auth_controller.dart';
import 'package:onde_esta_shared/models/item.dart';
import 'package:onde_esta_shared/models/space.dart';
import '../services/voice_assistant.dart';
import '../theme/app_theme.dart';
import '../widgets/floorplan_view.dart';
import 'estado_items_screen.dart';
import 'space_detail_screen.dart';

/// Ecrã inicial: planta 2D, pesquisa, assistente de voz e modo de edição.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final VoiceAssistant _voice = VoiceAssistant();
  final TextEditingController _search = TextEditingController();

  bool _editMode = false;
  bool _listening = false;
  String _query = '';
  String? _highlightSpaceId;
  String? _highlightUnitId;
  String? _answerText;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppDataController>().loadAll();
      _voice.init();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Pesquisa / voz
  // ---------------------------------------------------------------------------

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      if (value.trim().isEmpty) {
        _highlightSpaceId = null;
        _highlightUnitId = null;
        _answerText = null;
      }
    });
  }

  void _selectItem(Item item) {
    if (item.isEmprestado) {
      _openEstado('emprestado');
      return;
    }
    if (item.isDesaparecido) {
      _openEstado('desaparecido');
      return;
    }
    final data = context.read<AppDataController>();
    setState(() {
      _highlightSpaceId = data.spaceOfItem(item)?.id;
      _highlightUnitId = data.unitOfItem(item)?.id;
      _answerText = data.answerFor(item);
    });
  }

  Future<void> _startVoice() async {
    if (_listening) {
      await _voice.stop();
      setState(() => _listening = false);
      return;
    }
    setState(() => _listening = true);
    final phrase = await _voice.listen();
    if (!mounted) return;
    setState(() => _listening = false);

    if (phrase.isEmpty) {
      _showAnswer(_voice.isAvailable
          ? 'Não te ouvi bem. Tenta outra vez.'
          : 'Microfone indisponível. Verifica as permissões da app.');
      return;
    }

    final data = context.read<AppDataController>();
    final keyword = _voice.extractKeyword(phrase);
    final results = keyword.isEmpty ? [] : data.searchItems(keyword);

    if (results.isEmpty) {
      _showAnswer('Não encontrei esse item.');
    } else if (results.length == 1) {
      final item = results.first;
      setState(() {
        _highlightSpaceId = data.spaceOfItem(item)?.id;
        _highlightUnitId = data.unitOfItem(item)?.id;
        _answerText = data.answerFor(item);
      });
      await _voice.speak(_answerText!);
    } else {
      final names = results.map((i) => i.nome).join(', ');
      _showAnswer('Encontrei vários: $names');
    }
  }

  void _showAnswer(String text) {
    setState(() => _answerText = text);
    _voice.speak(text);
  }

  // ---------------------------------------------------------------------------
  // Páginas de emprestados / desaparecidos
  // ---------------------------------------------------------------------------

  void _openEstado(String estado) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EstadoItemsScreen(estado: estado)),
    );
  }

  // ---------------------------------------------------------------------------
  // Diálogos de divisões
  // ---------------------------------------------------------------------------

  Future<void> _showAddSpaceDialog() async {
    final data = context.read<AppDataController>();
    final name = TextEditingController();
    var type = 'divisao';
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Nova divisão'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Divisão'),
                    selected: type == 'divisao',
                    onSelected: (_) => setDlg(() => type = 'divisao'),
                  ),
                  ChoiceChip(
                    label: const Text('Corredor'),
                    selected: type == 'corredor',
                    onSelected: (_) => setDlg(() => type = 'corredor'),
                  ),
                ],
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
                'name': name.text.trim(),
                'type': type,
              }),
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    if (result != null && result['name']!.isNotEmpty) {
      await data.addSpace(
        name: result['name']!,
        type: result['type']!,
      );
    }
  }

  Future<void> _showEditSpaceDialog(Space s) async {
    final data = context.read<AppDataController>();
    final name = TextEditingController(text: s.name);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.name),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nome'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: const Text('Apagar',
                style: TextStyle(color: AppColors.danger)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (action == 'delete') {
      await data.deleteSpace(s.id);
    } else if (action == 'save' && name.text.trim().isNotEmpty) {
      s.name = name.text.trim();
      await data.updateSpace(s);
    }
  }

  Future<void> _openSpace(Space s) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SpaceDetailScreen(
          space: s,
          highlightUnitId: _highlightUnitId,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppDataController>();
    final results = data.searchItems(_query);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Onde Está?'),
        actions: [
          IconButton(
            tooltip: 'Pesquisar por voz',
            icon: Icon(
              _listening ? Icons.stop : Icons.mic,
              color: _listening ? AppColors.primary : null,
            ),
            onPressed: _startVoice,
          ),
          IconButton(
            tooltip: 'Emprestados',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => _openEstado('emprestado'),
          ),
          IconButton(
            tooltip: 'Desaparecidos',
            icon: const Icon(Icons.search_off),
            onPressed: () => _openEstado('desaparecido'),
          ),
          IconButton(
            tooltip: _editMode ? 'Concluir edição' : 'Editar planta',
            icon: Icon(_editMode ? Icons.check : Icons.edit_outlined),
            onPressed: () => setState(() => _editMode = !_editMode),
          ),
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthController>().signOut(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Pesquisar por nome ou categoria',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _onSearchChanged('');
                        },
                      ),
              ),
            ),
          ),
          if (results.isNotEmpty)
            _SearchResults(results: results, onSelect: _selectItem),
          if (_answerText != null) _AnswerBanner(text: _answerText!),
          Expanded(
            child: data.loading
                ? const Center(child: CircularProgressIndicator())
                : data.spaces.isEmpty
                    ? _emptyState()
                    : FloorplanView(
                        spaces: data.spaces,
                        editMode: _editMode,
                        highlightSpaceId: _highlightSpaceId,
                        onOpen: _openSpace,
                        onEdit: _showEditSpaceDialog,
                        onPersist: data.updateSpace,
                      ),
          ),
        ],
      ),
      floatingActionButton: _editMode
          ? FloatingActionButton.extended(
              onPressed: _showAddSpaceDialog,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar'),
            )
          : null,
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.map_outlined, size: 48, color: AppColors.textSecondary),
          SizedBox(height: 12),
          Text(
            'A planta está vazia.',
            style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
          ),
          SizedBox(height: 4),
          Text(
            'Toca em "Editar planta" para adicionar a primeira divisão.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  final List<Item> results;
  final void Function(Item) onSelect;

  const _SearchResults({required this.results, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 160,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: ListView.separated(
        itemCount: results.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final item = results[i];
          return ListTile(
            dense: true,
            leading: Icon(
              item.isDesaparecido
                  ? Icons.search_off
                  : item.isEmprestado
                      ? Icons.share_outlined
                      : Icons.inventory_2_outlined,
              color: AppColors.textSecondary,
            ),
            title: Text(item.nome,
                style: const TextStyle(color: AppColors.textPrimary)),
            subtitle: Text(item.estadoLabel,
                style: const TextStyle(color: AppColors.textSecondary)),
            onTap: () => onSelect(item),
          );
        },
      ),
    );
  }
}

class _AnswerBanner extends StatelessWidget {
  final String text;

  const _AnswerBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
