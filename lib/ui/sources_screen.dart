import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/channel.dart';
import '../services/database_service.dart';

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
    setState(() => _sources = sources);
  }

  void _addSource() {
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('添加 M3U 播放源', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: '名称', hintText: '例如: 我的视频列表'),
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(labelText: 'M3U 链接 URL', hintText: 'http://.../playlist.m3u'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty && urlController.text.isNotEmpty) {
                await _db.insertSource(M3uSource(
                  name: nameController.text,
                  url: urlController.text,
                ));
                _loadSources();
                Navigator.pop(context);
              }
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('管理数据源')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addSource,
        child: const Icon(Icons.add),
      ),
      body: _sources.isEmpty
          ? const Center(child: Text('暂无数据源'))
          : ListView.builder(
              itemCount: _sources.length,
              itemBuilder: (context, index) {
                final source = _sources[index];
                return ListTile(
                  title: Text(source.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(source.url, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.grey),
                    onPressed: () async {
                      await _db.deleteSource(source.id!);
                      _loadSources();
                    },
                  ),
                );
              },
            ),
    );
  }
}
