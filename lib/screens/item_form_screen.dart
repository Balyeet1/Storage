import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../controllers/app_data.dart';
import 'package:onde_esta_shared/models/item.dart';
import '../theme/app_theme.dart';

/// Formulário minimalista para adicionar um item.
class ItemFormScreen extends StatefulWidget {
  final String? initialUnitId;
  final String? initialSpaceId;

  const ItemFormScreen({
    super.key,
    this.initialUnitId,
    this.initialSpaceId,
  });

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

class _ItemFormScreenState extends State<ItemFormScreen> {
  final _nome = TextEditingController();
  final _informacao = TextEditingController();

  String? _categoria;
  String _unitId = '';
  String? _spaceId;
  String? _compartmentId;
  DateTime? _dataAquisicao;
  Uint8List? _photoBytes;
  String _photoName = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _unitId = widget.initialUnitId ?? '';
    _spaceId = widget.initialUnitId == null ? widget.initialSpaceId : null;
  }

  /// Valor atual do dropdown de localização:
  /// '' (nenhuma), `space:<id>` (só divisão) ou `<unitId>`.
  String get _locationValue {
    if (_unitId.isNotEmpty) return _unitId;
    if (_spaceId != null) return 'space:$_spaceId';
    return '';
  }

  void _onLocationChanged(String? value) {
    final v = value ?? '';
    setState(() {
      if (v.startsWith('space:')) {
        _unitId = '';
        _spaceId = v.substring(6);
      } else {
        _unitId = v;
        _spaceId = null;
      }
      _compartmentId = null;
    });
  }

  @override
  void dispose() {
    _nome.dispose();
    _informacao.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file =
        await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _photoBytes = bytes;
      _photoName = file.name;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dataAquisicao ?? now,
      firstDate: DateTime(1970),
      lastDate: now,
    );
    if (picked != null) setState(() => _dataAquisicao = picked);
  }

  Future<void> _save() async {
    if (_nome.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('O nome é obrigatório.')),
      );
      return;
    }
    setState(() => _saving = true);
    final data = context.read<AppDataController>();
    try {
      String? fotoUrl;
      if (_photoBytes != null) {
        fotoUrl = await data.uploadPhoto(
          _photoBytes!,
          _photoName,
          _contentType(_photoName),
        );
      }
      await data.addItem(
        nome: _nome.text.trim(),
        storageUnitId: _unitId.isEmpty ? null : _unitId,
        compartmentId: _unitId.isEmpty ? null : _compartmentId,
        spaceId: _unitId.isEmpty ? _spaceId : null,
        categoria: _categoria,
        informacaoAdicional:
            _informacao.text.trim().isEmpty ? null : _informacao.text.trim(),
        dataAquisicao: _dataAquisicao,
        fotoUrl: fotoUrl,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Erro ao guardar: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _contentType(String name) {
    final ext = name.toLowerCase().split('.').last;
    return switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppDataController>();

    return Scaffold(
      appBar: AppBar(title: const Text('Adicionar item')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nome,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Nome *'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey(_categoria),
              initialValue: _categoria ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoria'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Sem categoria')),
                for (final c in kItemCategorias)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(
                () => _categoria = (v == null || v.isEmpty) ? null : v,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _informacao,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Informação adicional (opcional)',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey(_locationValue),
              initialValue: _locationValue,
              decoration: const InputDecoration(labelText: 'Localização'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Sem localização')),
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
                    child: Text(
                      '${data.spaceById(u.spaceId)?.name ?? '?'} — ${u.fullName}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _onLocationChanged,
            ),
            if (_unitId.isNotEmpty &&
                data.compartmentsOfUnit(_unitId).isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey('compartment:$_unitId:$_compartmentId'),
                initialValue: _compartmentId ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Zona interna'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Sem zona específica'),
                  ),
                  for (final c in data.compartmentsOfUnit(_unitId))
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(
                  () => _compartmentId = (v == null || v.isEmpty) ? null : v,
                ),
              ),
            ],
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Data de aquisição',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                ),
                child: Text(
                  _dataAquisicao == null
                      ? 'Selecionar'
                      : DateFormat('dd/MM/yyyy').format(_dataAquisicao!),
                  style: TextStyle(
                    color: _dataAquisicao == null
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _photoBytes == null
                ? OutlinedButton.icon(
                    onPressed: _pickPhoto,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Adicionar foto'),
                  )
                : Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          _photoBytes!,
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(_photoName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AppColors.textSecondary)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            color: AppColors.textSecondary),
                        onPressed: () => setState(() {
                          _photoBytes = null;
                          _photoName = '';
                        }),
                      ),
                    ],
                  ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
