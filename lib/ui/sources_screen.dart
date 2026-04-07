import 'package:flutter/material.dart';
import '../models/channel.dart';
import '../services/database_service.dart';
import 'subscribe_dialog.dart';

class M3uSourcesScreen extends StatefulWidget {
  const M3uSourcesScreen({super.key});

  @override
  State<M3uSourcesScreen> createState() => _M3uSourcesScreenState();
}

class _M3uSourcesScreenState extends State<M3uSourcesScreen> {
  final DatabaseService _db = DatabaseService();
  List<M3uSource> _sources = [];

  @override
  void initState() {
    super.initState();
    _loadSources();
  }

  Future<void> _loadSources() async {
    final sources = await _db.getSources();
    if (mounted) {
      setState(() => _sources = sources);
    }
  }

  void _addSource() {
    final nameController = TextEditingController();
    final urlController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '添加 M3U 播放源',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如: 我的视频列表',
              ),
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'M3U 链接 URL',
                hintText: 'http://.../playlist.m3u',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty &&
                  urlController.text.isNotEmpty) {
                await _db.insertSource(
                  M3uSource(name: nameController.text, url: urlController.text),
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadSources();
                }
              }
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  void _editSource(M3uSource source) {
    final nameController = TextEditingController(text: source.name);
    final urlController = TextEditingController(text: source.url);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '编辑 M3U 播放源',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如: 我的视频列表',
              ),
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'M3U 链接 URL',
                hintText: 'http://.../playlist.m3u',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty &&
                  urlController.text.isNotEmpty) {
                await _db.updateSource(
                  M3uSource(
                    id: source.id,
                    name: nameController.text,
                    url: urlController.text,
                  ),
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadSources();
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('源管理')),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (context) => Wrap(
              children: [
                ListTile(
                  leading: const Icon(Icons.subscriptions_rounded),
                  title: const Text('通过 M3U 链接批量导入'),
                  onTap: () {
                    Navigator.pop(context);
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const SubscribeDialog(),
                    ).then((_) => _loadSources());
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('手动添加单个频道'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/add-channel');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.source_rounded),
                  title: const Text('添加 M3U 源'),
                  onTap: () {
                    Navigator.pop(context);
                    _addSource();
                  },
                ),
              ],
            ),
          );
        },
        child: const Icon(Icons.add),
      ),
      body: _sources.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.source_rounded, size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  Text(
                    '暂无播放源',
                    style: TextStyle(fontSize: 16, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '点击右下角 + 添加播放源\n然后同步获取频道',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                  ),
                ],
              ),
            )
          : ListView.builder(
              itemCount: _sources.length,
              itemBuilder: (context, index) {
                final source = _sources[index];
                return ListTile(
                  leading: const Icon(Icons.source_rounded),
                  title: Text(
                    source.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    source.url,
                    style: const TextStyle(fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => _editSource(source),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('确认删除'),
                              content: Text('确定要删除播放源 "${source.name}" 吗？'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('取消'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text(
                                    '删除',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            await _db.deleteSource(source.id!);
                            _loadSources();
                          }
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
