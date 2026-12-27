import 'package:flutter/material.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'theme.dart';
import 'ui_kit.dart';

class FileExplorerSheet extends StatefulWidget {
  final void Function(String path, String label, bool isDir, int sizeBytes) onSelectPath;
  const FileExplorerSheet({required this.onSelectPath, super.key});

  @override
  State<FileExplorerSheet> createState() => _FileExplorerSheetState();
}

class _FileExplorerSheetState extends State<FileExplorerSheet> {
  String _currentPath = '/storage/emulated/0';
  List<FsEntryItem> _entries = [];
  bool _loading = true;
  String _filter = '';

  static const _quickDirs = [
    ('Память', '/storage/emulated/0'),
    ('Download', '/storage/emulated/0/Download'),
    ('DCIM', '/storage/emulated/0/DCIM'),
    ('Documents', '/storage/emulated/0/Documents'),
    ('Pictures', '/storage/emulated/0/Pictures'),
    ('Root /data', '/data/data'),
  ];

  @override
  void initState() {
    super.initState();
    _loadDir(_currentPath);
  }

  Future<void> _loadDir(String path) async {
    setState(() {
      _loading = true;
      _currentPath = path;
    });
    final list = await NativeBridge.listDirectory(path);
    if (!mounted) return;
    setState(() {
      _entries = list;
      _loading = false;
    });
  }

  void _goUp() {
    if (_currentPath == '/' || _currentPath.isEmpty) return;
    final idx = _currentPath.lastIndexOf('/');
    _loadDir(idx <= 0 ? '/' : _currentPath.substring(0, idx));
  }

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final kb = MediaQuery.of(context).viewInsets.bottom;
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final visible = _entries.where((e) {
      if (_filter.trim().isEmpty) return true;
      return e.name.toLowerCase().contains(_filter.trim().toLowerCase());
    }).toList();

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(16, 12, 16, kb + (bottomPad > 0 ? bottomPad : 14)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(99)),
            ),
          ),
          const SizedBox(height: 12),
          Text('Выбор файла или папки', style: SText.title(p.ink)),
          Text('Нажмите на папку чтобы открыть, или на «+» чтобы добавить её всю', style: SText.caption(p.sub)),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final q in _quickDirs)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(q.$1),
                      selected: _currentPath == q.$2,
                      selectedColor: p.gold,
                      backgroundColor: p.tint,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(
                        color: _currentPath == q.$2 ? p.onGold : p.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                      onSelected: (_) => _loadDir(q.$2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: _goUp,
                  icon: Icon(Icons.arrow_upward_rounded, color: p.ink, size: 18),
                ),
                Expanded(
                  child: Text(
                    _currentPath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.ink, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => _filter = v),
            style: TextStyle(color: p.ink, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Фильтр по имени…',
              hintStyle: TextStyle(color: p.sub, fontSize: 12.5),
              prefixIcon: Icon(Icons.search_rounded, color: p.sub, size: 18),
              filled: true,
              fillColor: p.tint,
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: p.primary))
                : visible.isEmpty
                    ? Center(child: Text('Пусто или нет доступа', style: SText.body(p.sub)))
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: visible.length,
                        itemBuilder: (_, i) {
                          final item = visible[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              item.isDir ? Icons.folder_rounded : Icons.insert_drive_file_rounded,
                              color: item.isDir ? p.goldText : p.info,
                              size: 22,
                            ),
                            title: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.ink, fontWeight: FontWeight.w600, fontSize: 13.5),
                            ),
                            subtitle: Text(
                              item.isDir ? 'Папка' : formatDataSize(item.sizeBytes),
                              style: SText.caption(p.sub),
                            ),
                            onTap: () {
                              if (item.isDir) {
                                _loadDir(item.path);
                              } else {
                                widget.onSelectPath(item.path, item.name, false, item.sizeBytes);
                                Navigator.of(context).pop();
                              }
                            },
                            trailing: IconButton(
                              onPressed: () {
                                widget.onSelectPath(
                                  item.path,
                                  item.isDir ? 'Папка: ${item.name}' : item.name,
                                  item.isDir,
                                  item.sizeBytes,
                                );
                                Navigator.of(context).pop();
                              },
                              icon: Icon(Icons.add_circle_rounded, color: p.primary, size: 22),
                            ),
                          );
                        },
                      ),
          ),
          const SizedBox(height: 10),
          // Закреплённая снизу главная кнопка!
          PillButton(
            label: 'Выбрать текущую папку',
            bg: p.primary,
            fg: p.onPrimary,
            onPressed: () {
              final parts = _currentPath.split('/').where((s) => s.isNotEmpty).toList();
              final name = parts.isNotEmpty ? parts.last : _currentPath;
              widget.onSelectPath(_currentPath, 'Папка: $name', true, 0);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }
}
