import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import 'category_style.dart';
import 'duplicate_selection.dart';

/// Satu kelompok: salinannya berdampingan, atau bersusun di layar sempit.
class DuplicateCard extends StatefulWidget {
  const DuplicateCard({
    required this.group,
    required this.columns,
    required this.repository,
    required this.volumes,
    required this.isChosen,
    required this.emptied,
    required this.onToggle,
    required this.onOpen,
    super.key,
  });

  final DuplicateGroup group;
  final int columns;
  final CleanerRepository repository;
  final List<StorageVolumeInfo> volumes;
  final bool Function(DuplicateCopy) isChosen;

  /// Semua salinannya disetujui untuk dihapus.
  final bool emptied;
  final ValueChanged<DuplicateCopy> onToggle;
  final ValueChanged<DuplicateCopy> onOpen;

  @override
  State<DuplicateCard> createState() => _DuplicateCardState();
}

class _DuplicateCardState extends State<DuplicateCard> {
  static const _limit = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final group = widget.group;
    final copies = _all ? group.copies : group.copies.take(_limit).toList();
    final hint = keepSuggestion(group);
    final spread = {for (final copy in group.copies) _volume(copy)?.root};
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Neon.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: widget.emptied ? Neon.orange : Neon.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${group.copies.length} salinan, ${formatBytes(group.bytes)} '
            'per file',
            style: text.titleMedium,
          ),
          Text(
            'Bisa dihemat '
            '${formatBytes(group.bytes * (group.copies.length - 1))}',
            style: text.bodyMedium?.copyWith(color: Neon.cyan),
          ),
          if (widget.emptied)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: Neon.orange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tidak ada salinan yang tersisa',
                      style: text.bodyLarge?.copyWith(color: Neon.orange),
                    ),
                  ),
                ],
              ),
            )
          else if (hint != null)
            Text(
              'Saran: simpan yang di ${_place(hint.copy)}, karena '
              '${hint.reason}.',
              style: text.bodyMedium,
            ),
          if (spread.length > 1)
            _warning(
              'Ada di penyimpanan yang berbeda, jadi salah satunya mungkin '
              'cadangan.',
            ),
          const SizedBox(height: 12),
          for (var row = 0; row < copies.length; row += widget.columns)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = row; i < row + widget.columns; i++) ...[
                      if (i > row) const SizedBox(width: 12),
                      Expanded(
                        child: i < copies.length
                            ? _copy(copies[i])
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (group.copies.length > _limit)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(
                _all
                    ? 'Tampilkan lebih sedikit'
                    : 'Tampilkan ${group.copies.length - _limit} salinan lain',
              ),
            ),
        ],
      ),
    );
  }

  Widget _copy(DuplicateCopy copy) {
    final text = Theme.of(context).textTheme;
    final chosen = widget.isChosen(copy);
    final color = chosen ? Neon.magenta : Neon.line;
    final name = copy.path.split('/').last;
    final volume = _volume(copy);
    final preview = _Preview(
      key: ValueKey(copy.path),
      copy: copy,
      repository: widget.repository,
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: text.bodyLarge),
        const SizedBox(height: 2),
        if (widget.volumes.length > 1 && volume != null)
          Text(
            volume.label,
            style: text.bodyMedium?.copyWith(
              color: Neon.cyan,
              fontWeight: FontWeight.w700,
            ),
          ),
        Text(
          _folder(copy.path),
          style: text.bodyMedium?.copyWith(color: Neon.text),
        ),
        Text(
          '${formatMoment(copy.modifiedMs)}\n${formatBytes(widget.group.bytes)}',
          style: text.bodyMedium,
        ),
        if (copy.place == CopyPlace.whatsapp)
          _warning('Bisa hilang dari chat WhatsApp')
        else if (copy.place == CopyPlace.appFolder)
          _warning('Mungkin masih dipakai aplikasinya'),
        if (volume?.readOnly ?? false) _warning('Hanya bisa dibaca'),
      ],
    );
    final open = TextButton(
      onPressed: () => widget.onOpen(copy),
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
      ),
      child: Text('Lihat', semanticsLabel: 'Lihat $name'),
    );
    final status = Row(
      children: [
        Checkbox(
          value: chosen,
          onChanged: (_) => widget.onToggle(copy),
          semanticLabel: 'Hapus $name di ${_place(copy)}',
        ),
        Expanded(
          child: Text(
            !chosen
                ? 'Disimpan'
                : copy.goesToTrash
                ? 'Ke sampah Android'
                : 'Dihapus permanen',
            style: text.bodyMedium?.copyWith(
              color: !chosen
                  ? Neon.cyan
                  : copy.goesToTrash
                  ? Neon.magenta
                  : Neon.orange,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    return Material(
      color: chosen
          ? Color.alphaBlend(Neon.magenta.withValues(alpha: 0.08), Neon.ink)
          : Neon.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onToggle(copy),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: widget.columns == 2
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 110,
                      width: double.infinity,
                      child: preview,
                    ),
                    const SizedBox(height: 8),
                    details,
                    const Spacer(),
                    open,
                    status,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox.square(dimension: 72, child: preview),
                        const SizedBox(width: 12),
                        Expanded(child: details),
                      ],
                    ),
                    open,
                    status,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _warning(String message) => Text(
    message,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Neon.orange),
  );

  StorageVolumeInfo? _volume(DuplicateCopy copy) =>
      volumeOf(widget.volumes, copy.path);

  String _place(DuplicateCopy copy) => widget.volumes.length > 1
      ? placedPath(_parent(copy.path), _volume(copy)?.label)
      : _folder(copy.path);

  static String _parent(String path) =>
      path.substring(0, path.lastIndexOf('/'));

  static String _folder(String path) => shortPath(_parent(path));
}

/// Pratinjau foto dan video. Jenis lain, atau yang gagal dibaca, memakai ikon.
class _Preview extends StatefulWidget {
  const _Preview({required this.copy, required this.repository, super.key});
  final DuplicateCopy copy;
  final CleanerRepository repository;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late final Future<Uint8List?>? _image = switch (widget.copy.kind) {
    StorageCategory.photos || StorageCategory.videos => _load(),
    _ => null,
  };

  Future<Uint8List?> _load() async {
    try {
      return await widget.repository.preview(widget.copy.path, 320);
    } on CleanerException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: Neon.surface,
        child: FutureBuilder(
          future: _image,
          builder: (context, loaded) {
            final bytes = loaded.data;
            if (bytes == null) return _icon();
            return Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => _icon(),
                ),
                if (widget.copy.kind == StorageCategory.videos)
                  const Center(
                    child: Icon(
                      Icons.play_circle_outline,
                      size: 34,
                      color: Neon.text,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _icon() => Center(
    child: Icon(
      switch (widget.copy.kind) {
        StorageCategory.photos => Icons.image_outlined,
        StorageCategory.videos => Icons.movie_outlined,
        StorageCategory.audio => Icons.music_note,
        StorageCategory.documents => Icons.description_outlined,
        _ => Icons.insert_drive_file_outlined,
      },
      size: 34,
      color: widget.copy.kind.color,
    ),
  );
}
