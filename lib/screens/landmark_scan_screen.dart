import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/user_message.dart';
import '../services/gundua_api_client.dart';
import '../theme/gundua_theme.dart';
import 'place_details_screen.dart';

class LandmarkScanScreen extends StatefulWidget {
  const LandmarkScanScreen({super.key});
  @override
  State<LandmarkScanScreen> createState() => _LandmarkScanScreenState();
}

class _LandmarkScanScreenState extends State<LandmarkScanScreen> {
  Uint8List? _image;
  bool _busy = false;
  String? _message;
  List<Map<String, dynamic>> _results = [];

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      if (await file.length() > 900000) {
        if (mounted) {
          setState(
            () => _message = 'A fotografia é demasiado grande. Escolhe uma imagem JPEG, PNG ou WebP até 900 KB.',
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _image = bytes;
        _results = [];
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Não foi possível abrir a imagem. Verifica as permissões ou utiliza a galeria.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recognize() async {
    final bytes = _image;
    if (bytes == null || _busy) return;
    if (!GunduaApiClient.isConfigured || !await GunduaApiClient().hasSession) {
      if (mounted) {
        setState(() => _message = 'Inicia sessão para identificar lugares.');
      }
      return;
    }
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _results = [];
    });
    try {
      final data = await GunduaApiClient().post('/landmarks/recognize', {
        'imageBase64': base64Encode(bytes),
      }) as Map;
      final results = (data['items'] as List)
          .whereType<Map>()
          .map((p) => Map<String, dynamic>.from(p))
          .toList();
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) _message = 'Não foi possível identificar um monumento com confiança suficiente. Experimenta outra fotografia.';
      });
    } on GunduaApiException catch (e) {
      if (mounted)
        setState(
          () => _message = UserMessage.error(
            e,
            fallback: 'Não foi possível identificar o lugar. Tenta novamente.',
          ),
        );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Não foi possível concluir o reconhecimento. Verifica a ligação.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: GunduaTheme.canvas,
    appBar: AppBar(title: const Text('Identificar lugar')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Que lugar é este?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tira uma fotografia ou escolhe uma da galeria. Confirma o lugar identificado para saberes mais.',
          ),
          const SizedBox(height: 20),
          if (_image != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.memory(
                _image!,
                height: 280,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Center(child: Text('Pré-visualização indisponível')),
              ),
            )
          else
            const SizedBox.shrink(),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Câmara'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galeria'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || _image == null ? null : _recognize,
            icon: const Icon(Icons.search),
            label: Text(_busy ? 'A processar…' : 'Identificar fotografia'),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_message!),
            ),
          if (_results.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Text(
                'Possíveis correspondências',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          for (final result in _results) _resultCard(result),
        ],
      ),
    ),
  );

  Widget _resultCard(Map<String, dynamic> result) {
    final raw = result['place'];
    final place = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final confidence = ((result['score'] as num) * 100).round();
    final address = place?['location']?.toString() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result['name'].toString(),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            Text(
              'Correspondência: $confidence%',
              style: GunduaTheme.tabularNumbers,
            ),
            if (address.isNotEmpty)
              Text(address)
            else if (place != null)
              Text(
                '${result['latitude']}, ${result['longitude']}',
                style: GunduaTheme.tabularNumbers,
              )
            else
              const Text('Localização não confirmada.'),
            const SizedBox(height: 8),
            if (place != null)
              FilledButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlaceDetailsScreen(
                      place: {...place, 'landmarkScan': true},
                    ),
                  ),
                ),
                child: const Text('Confirmar e ver detalhes'),
              ),
          ],
        ),
      ),
    );
  }
}
