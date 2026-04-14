import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/channel.dart';
import '../providers/channel_provider.dart';

class AddEditChannelScreen extends StatefulWidget {
  final Channel? channel;
  const AddEditChannelScreen({super.key, this.channel});

  @override
  State<AddEditChannelScreen> createState() => _AddEditChannelScreenState();
}

class _AddEditChannelScreenState extends State<AddEditChannelScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _urlController;
  late TextEditingController _logoController;
  late TextEditingController _groupController;
  late bool _isAvailable;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.channel?.name ?? '');
    _urlController = TextEditingController(text: widget.channel?.url ?? '');
    _logoController = TextEditingController(text: widget.channel?.logo ?? '');
    _groupController = TextEditingController(text: widget.channel?.group ?? '');
    _isAvailable = widget.channel?.isAvailable ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _logoController.dispose();
    _groupController.dispose();
    super.dispose();
  }

  void _saveChannel() {
    if (_formKey.currentState!.validate()) {
      final updatedChannel = Channel(
        id: widget.channel?.id,
        name: _nameController.text,
        url: _urlController.text,
        logo: _logoController.text,
        group: _groupController.text,
        isAvailable: _isAvailable,
      );

      if (widget.channel == null) {
        context.read<ChannelProvider>().addChannel(updatedChannel);
      } else {
        context.read<ChannelProvider>().updateChannel(updatedChannel);
      }
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.channel == null ? '添加频道' : '编辑频道'),
        actions: [
          IconButton(icon: const Icon(Icons.check), onPressed: _saveChannel),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: '频道名称 *',
                  filled: true,
                  fillColor: Colors.grey[100],
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                validator: (value) => value!.isEmpty ? '请输入名称' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _urlController,
                decoration: InputDecoration(
                  labelText: '播放链接 (m3u8) *',
                  filled: true,
                  fillColor: Colors.grey[100],
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                validator: (value) => value!.isEmpty ? '请输入 URL' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _logoController,
                decoration: InputDecoration(
                  labelText: '频道 Logo 链接',
                  filled: true,
                  fillColor: Colors.grey[100],
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _groupController,
                decoration: InputDecoration(
                  labelText: '分组',
                  filled: true,
                  fillColor: Colors.grey[100],
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '状态: 是否可用',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Switch(
                    value: _isAvailable,
                    onChanged: (value) => setState(() => _isAvailable = value),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _saveChannel,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  backgroundColor: Theme.of(context).primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: Text(widget.channel == null ? '添加' : '保存'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
