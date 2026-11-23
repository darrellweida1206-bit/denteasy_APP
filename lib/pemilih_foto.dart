import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'foto_denteasy.dart';
import 'foto_lokal.dart';

class PemilihFoto extends StatefulWidget {
  const PemilihFoto({
    super.key,
    required this.judul,
    required this.foto,
    required this.fotoTersimpan,
    required this.file,
    required this.onChanged,
    required this.onFile,
    required this.aktif,
  });

  final String judul;
  final String foto;
  final String fotoTersimpan;
  final FotoLokal? file;
  final ValueChanged<String> onChanged;
  final ValueChanged<FotoLokal?> onFile;
  final bool aktif;

  @override
  State<PemilihFoto> createState() => _PemilihFotoState();
}

class _PemilihFotoState extends State<PemilihFoto> {
  bool memilih = false;
  String? pesan;

  Future<void> pilihFile() async {
    setState(() {
      memilih = true;
      pesan = null;
    });
    try {
      final file = await openFile(acceptedTypeGroups: [tipeFotoLokal]);
      if (file == null || !mounted) return;
      final foto = await FotoLokal.buka(file);
      if (mounted && widget.aktif) widget.onFile(foto);
    } catch (error) {
      if (mounted) {
        setState(
          () => pesan = error is FormatException
              ? error.message
              : 'File foto tidak bisa dibuka. Coba pilih gambar lain.',
        );
      }
    } finally {
      if (mounted) setState(() => memilih = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final foto = widget.foto;
    final file = widget.file;
    final dariAset = fotoBawaan.containsKey(foto);
    final pratinjau = dariAset ? foto : widget.fotoTersimpan;
    final uriPratinjau = Uri.tryParse(pratinjau);
    final nama =
        file?.nama ??
        (uriPratinjau != null &&
                uriPratinjau.pathSegments.isNotEmpty &&
                uriPratinjau.pathSegments.last.isNotEmpty
            ? uriPratinjau.pathSegments.last
            : 'Foto belum dipilih');
    const ikon = Center(child: Icon(Icons.image_outlined));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.judul, style: tema.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 72,
                height: 56,
                child: ColoredBox(
                  color: tema.colorScheme.surfaceContainerHighest,
                  child: file != null
                      ? Image.memory(
                          file.bytes,
                          fit: BoxFit.cover,
                          cacheWidth: 180,
                          errorBuilder: (_, _, _) => ikon,
                        )
                      : FotoDentEasy(
                          pratinjau,
                          errorBuilder: (_, _, _) => ikon,
                        ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Tooltip(
                message: nama,
                child: Text(nama, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (file != null)
              IconButton(
                tooltip: 'Batalkan pilihan file',
                onPressed: widget.aktif ? () => widget.onFile(null) : null,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: widget.aktif && !memilih ? pilihFile : null,
          icon: const Icon(Icons.upload_file_outlined),
          label: Text(memilih ? 'Membuka file…' : 'Pilih file foto'),
        ),
        if (pesan != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              pesan!,
              style: TextStyle(color: tema.colorScheme.error),
            ),
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          maintainState: true,
          title: const Text('Pilihan gambar lain'),
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: dariAset ? foto : '',
              decoration: const InputDecoration(
                labelText: 'Foto bawaan atau tautan',
              ),
              items: [
                for (final pilihan in fotoBawaan.entries)
                  DropdownMenuItem(
                    value: pilihan.key,
                    child: Text(pilihan.value),
                  ),
                const DropdownMenuItem(
                  value: '',
                  child: Text('Tautan gambar HTTPS'),
                ),
              ],
              onChanged: widget.aktif
                  ? (nilai) => widget.onChanged(nilai!)
                  : null,
            ),
            if (!dariAset) ...[
              const SizedBox(height: 12),
              TextFormField(
                enabled: widget.aktif,
                initialValue: foto,
                decoration: const InputDecoration(
                  labelText: 'URL gambar publik',
                ),
                keyboardType: TextInputType.url,
                validator: (nilai) =>
                    file != null || tautanFotoValid(nilai?.trim() ?? '')
                    ? null
                    : 'Masukkan tautan gambar HTTPS yang valid.',
                onChanged: (nilai) => widget.onChanged(nilai.trim()),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
