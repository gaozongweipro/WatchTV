import 'package:flutter/material.dart';

/// 自定义数字键盘对话框
/// 不使用系统键盘，直接显示前端数字按键
class NumberPadDialog extends StatefulWidget {
  final int maxChannel;
  final void Function(int number) onConfirm;

  const NumberPadDialog({
    super.key,
    required this.maxChannel,
    required this.onConfirm,
  });

  @override
  State<NumberPadDialog> createState() => _NumberPadDialogState();
}

class _NumberPadDialogState extends State<NumberPadDialog> {
  String _input = '';

  void _onKeyTap(String key) {
    setState(() {
      if (key == 'C') {
        _input = '';
      } else if (key == '⌫') {
        if (_input.isNotEmpty) {
          _input = _input.substring(0, _input.length - 1);
        }
      } else if (_input.length < 5) {
        _input += key;
      }
    });
  }

  void _onConfirm() {
    final number = int.tryParse(_input);
    if (number != null && number >= 1 && number <= widget.maxChannel) {
      Navigator.pop(context);
      widget.onConfirm(number);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF2d2d2d),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 输入显示区
            Container(
              width: double.infinity,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF1a1a1a),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _input.isEmpty ? '输入频道号' : _input,
                style: TextStyle(
                  color: _input.isEmpty ? Colors.white30 : Colors.white,
                  fontSize: _input.isEmpty ? 14 : 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
              ),
            ),
            if (widget.maxChannel > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '范围: 1 - ${widget.maxChannel}',
                  style: const TextStyle(color: Colors.white30, fontSize: 10),
                ),
              ),
            const SizedBox(height: 12),
            // 数字键盘网格
            _buildKeyRow(['1', '2', '3']),
            const SizedBox(height: 6),
            _buildKeyRow(['4', '5', '6']),
            const SizedBox(height: 6),
            _buildKeyRow(['7', '8', '9']),
            const SizedBox(height: 6),
            _buildKeyRow(['C', '0', '⌫']),
            const SizedBox(height: 12),
            // 确定按钮
            SizedBox(
              width: double.infinity,
              height: 40,
              child: ElevatedButton(
                onPressed: _input.isNotEmpty ? _onConfirm : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  disabledBackgroundColor: Colors.green.withValues(alpha: 0.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  '确定',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyRow(List<String> keys) {
    return Row(
      children: keys.map((key) {
        final isSpecial = key == 'C' || key == '⌫';
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: isSpecial
                  ? const Color(0xFF3a3a3a)
                  : const Color(0xFF444444),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _onKeyTap(key),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  child: Text(
                    key,
                    style: TextStyle(
                      color: isSpecial ? Colors.orange : Colors.white,
                      fontSize: key == '⌫' ? 18 : 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
