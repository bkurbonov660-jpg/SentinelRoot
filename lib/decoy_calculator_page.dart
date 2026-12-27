import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_state.dart';
import 'main.dart';

// Полноценный научный + базовый калькулятор для скрытого прикрытия.
// Секретный вход: введите <PIN>+<PIN> (например, 9058+9058) и нажмите «=»!
class DecoyCalculatorPage extends StatefulWidget {
  const DecoyCalculatorPage({super.key});

  @override
  State<DecoyCalculatorPage> createState() => _DecoyCalculatorPageState();
}

class _DecoyCalculatorPageState extends State<DecoyCalculatorPage> {
  static const _histKey = 'decoy_calc_history_v1';

  String _expr = '';
  String _preview = '';
  bool _scientific = false;
  List<String> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_histKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is List && mounted) {
        setState(() => _history = list.map((e) => e.toString()).toList());
      }
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_histKey, jsonEncode(_history.take(30).toList()));
  }

  void _append(String token) {
    HapticFeedback.selectionClick();
    setState(() {
      _expr += token;
      _updatePreview();
    });
  }

  void _clear() {
    HapticFeedback.lightImpact();
    setState(() {
      _expr = '';
      _preview = '';
    });
  }

  void _backspace() {
    if (_expr.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _expr = _expr.substring(0, _expr.length - 1);
      _updatePreview();
    });
  }

  void _toggleSign() {
    if (_expr.isEmpty) return;
    setState(() {
      if (_expr.startsWith('-(') && _expr.endsWith(')')) {
        _expr = _expr.substring(2, _expr.length - 1);
      } else {
        _expr = '-($_expr)';
      }
      _updatePreview();
    });
  }

  void _updatePreview() {
    try {
      final v = evaluateMathExpression(_expr);
      if (v != null && v.isFinite) {
        _preview = _formatNum(v);
      } else {
        _preview = '';
      }
    } catch (_) {
      _preview = '';
    }
  }

  String _formatNum(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e14) {
      return v.toInt().toString();
    }
    return v.toStringAsFixed(8).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  Future<void> _onEquals() async {
    HapticFeedback.mediumImpact();
    final trimmed = _expr.replaceAll(' ', '').trim();
    if (trimmed.isEmpty) return;

    // Секретная проверка: строго шаблон <число>+<такое же число> (например 9058+9058)
    final secretMatch = RegExp(r'^(\d{4,8})\+(\d{4,8})$').firstMatch(trimmed);
    if (secretMatch != null && secretMatch.group(1) == secretMatch.group(2)) {
      final candidatePin = secretMatch.group(1)!;
      final res = await appState.verifyPinCentralized(candidatePin, triggerSideEffects: false);
      if (res == 'OWNER') {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const CalmCommandShell()),
        );
        return;
      } else if (res == 'DURESS') {
        await appState.triggerWipeNow();
        // При Duress PIN остаётся обычным калькулятором!
      }
    }

    final val = evaluateMathExpression(_expr);
    if (val == null || !val.isFinite) {
      setState(() => _preview = 'Ошибка');
      return;
    }
    final resStr = _formatNum(val);
    setState(() {
      _history.insert(0, '$_expr = $resStr');
      if (_history.length > 30) _history.removeLast();
      _expr = resStr;
      _preview = '';
    });
    await _saveHistory();
  }

  void _showHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        decoration: const BoxDecoration(
          color: Color(0xFF141418),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(ctx).padding.bottom + 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: const Color(0xFF1E1E24), borderRadius: BorderRadius.circular(99)),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'История вычислений',
              style: TextStyle(color: Color(0xFFF5F3EE), fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: _history.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('История пока пуста', style: TextStyle(color: Color(0xFF9E9B93))),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _history.length,
                      itemBuilder: (_, i) {
                        final entry = _history[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(entry, style: const TextStyle(color: Color(0xFFF5F3EE), fontSize: 14)),
                          onTap: () {
                            final parts = entry.split(' = ');
                            setState(() {
                              _expr = parts.first;
                              _updatePreview();
                            });
                            Navigator.of(ctx).pop();
                          },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                onPressed: () async {
                  setState(() => _history.clear());
                  await _saveHistory();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E1E24),
                  foregroundColor: const Color(0xFFF5F3EE),
                  shape: const StadiumBorder(),
                ),
                child: const Text('Очистить историю'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF09090B);
    const card = Color(0xFF141418);
    const tint = Color(0xFF1E1E24);
    const ink = Color(0xFFF5F3EE);
    const sub = Color(0xFF9E9B93);
    const gold = Color(0xFFF5C84C);
    const onGold = Color(0xFF241900);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          title: const Text(
            'Калькулятор',
            style: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 18),
          ),
          actions: [
            IconButton(
              tooltip: 'Научный режим',
              onPressed: () => setState(() => _scientific = !_scientific),
              icon: Icon(
                Icons.science_outlined,
                color: _scientific ? gold : sub,
              ),
            ),
            IconButton(
              tooltip: 'История',
              onPressed: _showHistorySheet,
              icon: const Icon(Icons.history_rounded, color: sub),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Дисплей
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                  alignment: Alignment.bottomRight,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        child: Text(
                          _expr.isEmpty ? '0' : _expr,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 44,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _preview,
                        style: const TextStyle(
                          color: sub,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Научная панель
              if (_scientific)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          for (final s in [('sin', 'sin('), ('cos', 'cos('), ('tan', 'tan('), ('√', 'sqrt('), ('π', 'pi')])
                            Expanded(child: _sciKey(s.$1, () => _append(s.$2), card, sub)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final s in [('ln', 'ln('), ('log', 'log('), ('x²', '^2'), ('xʸ', '^'), ('(', '('), (')', ')')])
                            Expanded(child: _sciKey(s.$1, () => _append(s.$2), card, sub)),
                        ],
                      ),
                    ],
                  ),
                ),

              // Основная сетка кнопок
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                child: Column(
                  children: [
                    _row([
                      ('C', tint, const Color(0xFFFF827A), _clear),
                      ('⌫', tint, ink, _backspace),
                      ('%', tint, gold, () => _append('%')),
                      ('÷', tint, gold, () => _append('÷')),
                    ]),
                    const SizedBox(height: 10),
                    _row([
                      ('7', card, ink, () => _append('7')),
                      ('8', card, ink, () => _append('8')),
                      ('9', card, ink, () => _append('9')),
                      ('×', tint, gold, () => _append('×')),
                    ]),
                    const SizedBox(height: 10),
                    _row([
                      ('4', card, ink, () => _append('4')),
                      ('5', card, ink, () => _append('5')),
                      ('6', card, ink, () => _append('6')),
                      ('−', tint, gold, () => _append('-')),
                    ]),
                    const SizedBox(height: 10),
                    _row([
                      ('1', card, ink, () => _append('1')),
                      ('2', card, ink, () => _append('2')),
                      ('3', card, ink, () => _append('3')),
                      ('+', tint, gold, () => _append('+')),
                    ]),
                    const SizedBox(height: 10),
                    _row([
                      ('±', card, ink, _toggleSign),
                      ('0', card, ink, () => _append('0')),
                      ('.', card, ink, () => _append('.')),
                      ('=', gold, onGold, _onEquals),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sciKey(String label, VoidCallback onTap, Color bg, Color fg) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            height: 36,
            child: Center(
              child: Text(label, style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(List<(String, Color, Color, VoidCallback)> keys) {
    return Row(
      children: [
        for (final k in keys)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Material(
                color: k.$2,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: k.$4,
                  child: SizedBox(
                    height: 64,
                    child: Center(
                      child: k.$1 == '⌫'
                          ? Icon(Icons.backspace_outlined, color: k.$3, size: 22)
                          : Text(
                              k.$1,
                              style: TextStyle(
                                color: k.$3,
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// Безопасный рекурсивный парсер математических выражений (без eval!)
double? evaluateMathExpression(String raw) {
  final s = raw
      .replaceAll(' ', '')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll('pi', '${math.pi}')
      .replaceAll('%', '/100');
  if (s.isEmpty) return null;
  try {
    final p = _MathParser(s);
    final res = p.parseExpr();
    if (p.pos != s.length) return null;
    return res;
  } catch (_) {
    return null;
  }
}

class _MathParser {
  final String s;
  int pos = 0;
  _MathParser(this.s);

  String? _peek() => pos < s.length ? s[pos] : null;

  double parseExpr() {
    var v = parseTerm();
    while (_peek() == '+' || _peek() == '-') {
      final op = s[pos++];
      final r = parseTerm();
      v = op == '+' ? v + r : v - r;
    }
    return v;
  }

  double parseTerm() {
    var v = parsePower();
    while (_peek() == '*' || _peek() == '/') {
      final op = s[pos++];
      final r = parsePower();
      if (op == '*') {
        v *= r;
      } else {
        if (r == 0) throw Exception('div0');
        v /= r;
      }
    }
    return v;
  }

  double parsePower() {
    var v = parseUnary();
    if (_peek() == '^') {
      pos++;
      final exp = parsePower();
      v = math.pow(v, exp).toDouble();
    }
    return v;
  }

  double parseUnary() {
    if (_peek() == '-') {
      pos++;
      return -parseUnary();
    }
    if (_peek() == '+') {
      pos++;
      return parseUnary();
    }
    return parsePrimary();
  }

  double parsePrimary() {
    if (_peek() == '(') {
      pos++;
      final v = parseExpr();
      if (_peek() == ')') pos++;
      return v;
    }
    for (final fn in ['sqrt', 'sin', 'cos', 'tan', 'log', 'ln']) {
      if (s.startsWith(fn, pos)) {
        pos += fn.length;
        final arg = parsePrimary();
        return switch (fn) {
          'sqrt' => math.sqrt(arg),
          'sin' => math.sin(arg * math.pi / 180.0),
          'cos' => math.cos(arg * math.pi / 180.0),
          'tan' => math.tan(arg * math.pi / 180.0),
          'log' => math.log(arg) / math.ln10,
          'ln' => math.log(arg),
          _ => arg,
        };
      }
    }
    final start = pos;
    while (pos < s.length && (RegExp(r'[0-9.]').hasMatch(s[pos]))) {
      pos++;
    }
    if (pos == start) throw Exception('num');
    return double.parse(s.substring(start, pos));
  }
}
