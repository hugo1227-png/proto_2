import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/user_message.dart';
import '../services/community_places_store.dart';
import '../services/gundua_api_client.dart';
import '../services/place_service.dart';
import '../services/location_service.dart';
import '../theme/gundua_theme.dart';

class AddPlaceScreen extends StatefulWidget {
  const AddPlaceScreen({super.key});

  @override
  State<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends State<AddPlaceScreen> {
  static const categories = [
    'Restaurante',
    'Museu',
    'Monumento',
    'Jardim',
    'Natureza',
    'Cultura',
    'Praia',
    'Praça',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _description = TextEditingController();
  String _category = categories.first;
  String _priceLevel = 'unknown';
  String _spaceType = 'unknown';
  String? _imageDataUrl;
  bool _saving = false;
  Map<String, dynamic>? _position;
  bool _locating = false;

  Future<void> _locate({bool gps = false}) async {
    if (_locating || _saving) return;
    final address = _address.text.trim();
    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Indica primeiro a morada do lugar.')),
      );
      return;
    }
    setState(() => _locating = true);
    try {
      if (gps) {
        final position = await LocationService.getCurrentPosition();
        if (!mounted) return;
        setState(
          () => _position = {
            'latitude': position.latitude,
            'longitude': position.longitude,
            'location': address,
          },
        );
        return;
      }
      final results = (await PlaceService().geocode(address))
          .where((p) => p['latitude'] is num && p['longitude'] is num)
          .toList();
      if (!mounted) return;
      if (results.isEmpty) {
        throw StateError('Morada não encontrada. Podes usar o GPS no local.');
      }
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Confirma a morada do lugar'),
          children: results
              .map(
                (p) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, p),
                  child: Text((p['location'] ?? p['name']).toString()),
                ),
              )
              .toList(),
        ),
      );
      if (mounted && selected != null) {
        setState(() {
          _position = selected;
          _address.text = (selected['location'] ?? address).toString();
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              UserMessage.error(
                error,
                fallback: 'Não foi possível encontrar a localização. Tenta novamente.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _chooseImage() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 480,
        imageQuality: 45,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > 65000) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Escolhe uma imagem mais pequena.')),
          );
        }
        return;
      }
      if (mounted) {
        setState(
          () => _imageDataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}',
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir a galeria.')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    if (_position == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Confirma primeiro a morada ou usa o GPS no local.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await CommunityPlacesStore.instance.add(
        name: _name.text,
        category: _category,
        address: _address.text,
        description: _description.text,
        imageDataUrl: _imageDataUrl,
        latitude: (_position!['latitude'] as num).toDouble(),
        longitude: (_position!['longitude'] as num).toDouble(),
        locality: (_position!['locality'] ?? '').toString(),
        priceLevel: _priceLevel == 'unknown' ? null : _priceLevel,
        indoor: _spaceType == 'unknown' ? null : _spaceType == 'indoor',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            UserMessage.error(
              error,
              fallback: 'Não foi possível guardar o lugar. Tenta novamente.',
            ),
          ),
        ),
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Adicionar lugar')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
          children: [
            const Text(
              'Conheces um sítio especial?',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: GunduaTheme.ink,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'Partilha uma descoberta com a tua comunidade.',
              style: TextStyle(color: GunduaTheme.muted),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              maxLength: 200,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nome do lugar'),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Indica o nome do lugar.'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Categoria'),
              items: categories
                  .map(
                    (item) => DropdownMenuItem(value: item, child: Text(item)),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _category = value ?? _category),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _priceLevel,
              decoration: const InputDecoration(
                labelText: 'Preço aproximado (opcional)',
              ),
              items: const [
                DropdownMenuItem(value: 'unknown', child: Text('Não sei')),
                DropdownMenuItem(value: 'free', child: Text('Gratuito')),
                DropdownMenuItem(
                  value: 'inexpensive',
                  child: Text('Económico'),
                ),
                DropdownMenuItem(value: 'moderate', child: Text('Moderado')),
                DropdownMenuItem(value: 'expensive', child: Text('Caro')),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _priceLevel = value ?? 'unknown'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _spaceType,
              decoration: const InputDecoration(
                labelText: 'Tipo de espaço (opcional)',
              ),
              items: const [
                DropdownMenuItem(
                  value: 'unknown',
                  child: Text('Não sei / misto'),
                ),
                DropdownMenuItem(value: 'indoor', child: Text('Interior')),
                DropdownMenuItem(value: 'outdoor', child: Text('Exterior')),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _spaceType = value ?? 'unknown'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _address,
              maxLength: 250,
              enabled: !_locating && !_saving,
              onChanged: (_) => setState(() => _position = null),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Morada ou localização',
                hintText: 'Ex.: Alfama, Lisboa',
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Indica onde fica o lugar.'
                  : null,
            ),
            Wrap(
              spacing: GunduaTheme.spaceSm,
              runSpacing: GunduaTheme.spaceSm,
              children: [
                OutlinedButton(
                  onPressed: _locating || _saving ? null : () => _locate(),
                  child: const Text('Confirmar morada'),
                ),
                OutlinedButton.icon(
                  onPressed: _locating || _saving
                      ? null
                      : () => _locate(gps: true),
                  icon: const Icon(Icons.my_location),
                  label: const Text('GPS no local'),
                ),
              ],
            ),
            if (_locating) const LinearProgressIndicator(),
            if (_position != null)
              Text(
                'Localização confirmada: ${(_position!['latitude'] as num).toStringAsFixed(5)}, ${(_position!['longitude'] as num).toStringAsFixed(5)}',
                style: GunduaTheme.tabularNumbers.copyWith(
                  color: GunduaTheme.forest,
                ),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              maxLines: 4,
              maxLength: 750,
              decoration: const InputDecoration(
                labelText: 'O que torna este lugar especial?',
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Escreve uma pequena descrição.'
                  : null,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving ? null : _chooseImage,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                _imageDataUrl == null
                    ? 'Adicionar fotografia (opcional)'
                    : 'Alterar fotografia',
              ),
            ),
            if (_imageDataUrl != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.memory(
                  base64Decode(_imageDataUrl!.split(',').last),
                  width: double.infinity,
                  height: 240,
                  fit: BoxFit.cover,
                ),
              ),
            ],
            const SizedBox(height: 15),
            Text(
              GunduaApiClient.isConfigured
                  ? 'O lugar e as coordenadas serão públicos na comunidade. Confirma que não estás a divulgar uma morada privada.'
                  : 'Modo local: guardado apenas neste dispositivo.',
              style: const TextStyle(fontSize: 12, color: GunduaTheme.muted),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _saving || _locating ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_location_alt_outlined),
              label: Text(_saving ? 'A guardar...' : 'Guardar lugar'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.primary,
                minimumSize: const Size(double.infinity, 54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
