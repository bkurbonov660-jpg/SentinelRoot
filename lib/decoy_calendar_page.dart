import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_state.dart';
import 'main.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'theme.dart';

// Полноценный реальный «Календарь» (Месяц + Список/Повестка + Поиск + Категории + Повторы).
// Секретный вход: нажмите 3 раза подряд на 5 февраля за 3 секунды.
class DecoyCalendarPage extends StatefulWidget {
  const DecoyCalendarPage({super.key});

  @override
  State<DecoyCalendarPage> createState() => _DecoyCalendarPageState();
}

class _DecoyCalendarPageState extends State<DecoyCalendarPage> {
  static const _notesKey = 'decoy_calendar_notes_v2';

  late DateTime _focusedMonth;
  late DateTime _selectedDate;
  String _viewMode = 'month'; // 'month' | 'agenda'
  String _searchQuery = '';
  bool _searching = false;
  List<CalendarNote> _events = [];

  int _feb5TapCount = 0;
  DateTime? _firstFeb5TapTime;
  int _failedPinAttempts = 0;

  static const _monthNames = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];
  static const _weekDays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  static const _catLabels = {
    'work': 'Работа',
    'personal': 'Личное',
    'health': 'Здоровье',
    'important': 'Важно',
  };

  static const _catColors = {
    'work': Color(0xFF1D4ED8),
    'personal': Color(0xFF0A6B4A),
    'health': Color(0xFF0D9488),
    'important': Color(0xFFB3261E),
  };

  static const _repeatLabels = {
    'none': 'Один раз',
    'daily': 'Каждый день',
    'weekly': 'Каждую неделю',
    'monthly': 'Каждый месяц',
  };

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDate = DateTime(now.year, now.month, now.day);
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw);
        if (list is List && mounted) {
          setState(() {
            _events = list.whereType<Map>().map((e) => CalendarNote.fromJson(e)).toList();
          });
          return;
        }
      } catch (_) {}
    }
    // Реалистичные стартовые события, чтобы календарь выглядел живым
    final now = DateTime.now();
    setState(() {
      _events = [
        CalendarNote(
          id: 'init_1',
          dateKey: dateKeyFromDate(now),
          time: '10:00',
          endTime: '11:00',
          title: 'Планёрка и задачи на день',
          note: 'Проверить почту и приоритеты',
          category: 'work',
        ),
        CalendarNote(
          id: 'init_2',
          dateKey: dateKeyFromDate(now.add(const Duration(days: 1))),
          time: '18:30',
          title: 'Тренировка / прогулка',
          note: 'Минимум 40 минут',
          category: 'health',
        ),
        CalendarNote(
          id: 'init_3',
          dateKey: dateKeyFromDate(now.add(const Duration(days: 3))),
          time: '14:00',
          title: 'Покупки на неделю',
          note: 'Список продуктов дома',
          category: 'personal',
        ),
      ];
    });
  }

  Future<void> _saveEvents() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notesKey, jsonEncode(_events.map((e) => e.toJson()).toList()));
  }

  bool _occursOn(CalendarNote ev, DateTime date) {
    final dk = dateKeyFromDate(date);
    if (ev.dateKey == dk) return true;
    final parts = ev.dateKey.split('-');
    if (parts.length != 3) return false;
    final start = DateTime(
      int.tryParse(parts[0]) ?? 2000,
      int.tryParse(parts[1]) ?? 1,
      int.tryParse(parts[2]) ?? 1,
    );
    if (date.isBefore(start)) return false;
    return switch (ev.repeat) {
      'daily' => true,
      'weekly' => date.weekday == start.weekday,
      'monthly' => date.day == start.day,
      _ => false,
    };
  }

  List<CalendarNote> _eventsForDay(DateTime d) {
    return _events.where((e) => _occursOn(e, d)).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  void _onDayTapped(DateTime date) {
    setState(() => _selectedDate = date);
    if (date.month == 2 && date.day == 5) {
      final now = DateTime.now();
      if (_firstFeb5TapTime == null ||
          now.difference(_firstFeb5TapTime!).inMilliseconds > 3000) {
        _firstFeb5TapTime = now;
        _feb5TapCount = 1;
      } else {
        _feb5TapCount += 1;
        if (_feb5TapCount >= 3) {
          _feb5TapCount = 0;
          _firstFeb5TapTime = null;
          _showNeutralSyncDialog();
        }
      }
    } else {
      _feb5TapCount = 0;
      _firstFeb5TapTime = null;
    }
  }

  Future<void> _openEventEditor({CalendarNote? existing}) async {
    final titleCtl = TextEditingController(text: existing?.title ?? '');
    final noteCtl = TextEditingController(text: existing?.note ?? '');
    var category = existing?.category ?? 'personal';
    var repeat = existing?.repeat ?? 'none';
    var startTime = const TimeOfDay(hour: 10, minute: 0);
    var endTime = const TimeOfDay(hour: 11, minute: 0);

    if (existing != null) {
      final tp = existing.time.split(':');
      if (tp.length == 2) {
        startTime = TimeOfDay(hour: int.tryParse(tp[0]) ?? 10, minute: int.tryParse(tp[1]) ?? 0);
      }
      final ep = existing.endTime.split(':');
      if (ep.length == 2) {
        endTime = TimeOfDay(hour: int.tryParse(ep[0]) ?? 11, minute: int.tryParse(ep[1]) ?? 0);
      }
    }

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 14,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECE8DF),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  existing == null ? 'Новое событие' : 'Редактировать событие',
                  style: const TextStyle(color: Color(0xFF111113), fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: titleCtl,
                          style: const TextStyle(color: Color(0xFF111113)),
                          decoration: InputDecoration(
                            hintText: 'Название события',
                            filled: true,
                            fillColor: const Color(0xFFF4F1EA),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: noteCtl,
                          maxLines: 2,
                          style: const TextStyle(color: Color(0xFF111113)),
                          decoration: InputDecoration(
                            hintText: 'Заметка или адрес (необязательно)',
                            filled: true,
                            fillColor: const Color(0xFFF4F1EA),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final t = await showTimePicker(context: ctx, initialTime: startTime);
                                  if (t != null) setS(() => startTime = t);
                                },
                                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                                icon: const Icon(Icons.schedule_rounded, size: 16),
                                label: Text('Начало ${pad2(startTime.hour)}:${pad2(startTime.minute)}'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final t = await showTimePicker(context: ctx, initialTime: endTime);
                                  if (t != null) setS(() => endTime = t);
                                },
                                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                                icon: const Icon(Icons.timelapse_rounded, size: 16),
                                label: Text('Конец ${pad2(endTime.hour)}:${pad2(endTime.minute)}'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text('Категория', style: TextStyle(color: Color(0xFF52504A), fontWeight: FontWeight.w700, fontSize: 12)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in _catLabels.entries)
                              ChoiceChip(
                                label: Text(e.value),
                                selected: category == e.key,
                                selectedColor: _catColors[e.key],
                                backgroundColor: const Color(0xFFECE8DF),
                                labelStyle: TextStyle(
                                  color: category == e.key ? Colors.white : const Color(0xFF111113),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                                shape: const StadiumBorder(),
                                onSelected: (_) => setS(() => category = e.key),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text('Повторение', style: TextStyle(color: Color(0xFF52504A), fontWeight: FontWeight.w700, fontSize: 12)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in _repeatLabels.entries)
                              ChoiceChip(
                                label: Text(e.value),
                                selected: repeat == e.key,
                                selectedColor: const Color(0xFF111113),
                                backgroundColor: const Color(0xFFECE8DF),
                                labelStyle: TextStyle(
                                  color: repeat == e.key ? Colors.white : const Color(0xFF111113),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                                shape: const StadiumBorder(),
                                onSelected: (_) => setS(() => repeat = e.key),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: () async {
                      final title = titleCtl.text.trim();
                      if (title.isEmpty) return;
                      final saved = CalendarNote(
                        id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                        dateKey: existing?.dateKey ?? dateKeyFromDate(_selectedDate),
                        time: '${pad2(startTime.hour)}:${pad2(startTime.minute)}',
                        endTime: '${pad2(endTime.hour)}:${pad2(endTime.minute)}',
                        title: title,
                        note: noteCtl.text.trim(),
                        category: category,
                        repeat: repeat,
                      );
                      setState(() {
                        if (existing != null) {
                          final idx = _events.indexWhere((x) => x.id == existing.id);
                          if (idx >= 0) _events[idx] = saved;
                        } else {
                          _events.add(saved);
                        }
                      });
                      await _saveEvents();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0A6B4A),
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Сохранить событие', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      titleCtl.dispose();
      noteCtl.dispose();
    }
  }

  Future<void> _showNeutralSyncDialog() async {
    final ctl = TextEditingController();
    String? errorMsg;
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Text('Синхронизация CalDAV', style: TextStyle(color: Color(0xFF111113), fontWeight: FontWeight.w800, fontSize: 17)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Введите ключ сервера:', style: TextStyle(color: Color(0xFF52504A), fontSize: 13)),
                const SizedBox(height: 10),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  style: const TextStyle(color: Color(0xFF111113), fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    hintText: '••••',
                    errorText: errorMsg,
                    filled: true,
                    fillColor: const Color(0xFFF4F1EA),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Отмена')),
              FilledButton(
                onPressed: () async {
                  final pin = ctl.text.trim();
                  final res = await appState.verifyPinCentralized(pin);
                  if (res == 'OWNER') {
                    _failedPinAttempts = 0;
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    if (!mounted) return;
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const CalmCommandShell()),
                    );
                  } else if (res == 'DURESS') {
                    _failedPinAttempts = 0;
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Сервер синхронизации временно недоступен')),
                      );
                    }
                  } else {
                    _failedPinAttempts += 1;
                    if (_failedPinAttempts >= 3) {
                      await NativeBridge.scheduleSelfDestruct(25 * 60 * 1000);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      SystemNavigator.pop();
                    } else {
                      setS(() {
                        ctl.clear();
                        errorMsg = 'Неверный ключ сервера';
                      });
                    }
                  }
                },
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0A6B4A), shape: const StadiumBorder()),
                child: const Text('Обновить'),
              ),
            ],
          ),
        ),
      );
    } finally {
      ctl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const bg = Color(0xFFF4F1EA);
    const card = Colors.white;
    const tint = Color(0xFFECE8DF);
    const ink = Color(0xFF111113);
    const sub = Color(0xFF52504A);
    const emerald = Color(0xFF0A6B4A);

    final daysInMonth = DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month);
    final firstDay = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final leadingBlanks = firstDay.weekday - 1;
    final dayEvents = _eventsForDay(_selectedDate);
    final searchMatches = _searchQuery.trim().isEmpty
        ? _events
        : _events.where((e) {
            final q = _searchQuery.trim().toLowerCase();
            return e.title.toLowerCase().contains(q) || e.note.toLowerCase().contains(q);
          }).toList();

    return Theme(
      data: ThemeData.light(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(seedColor: emerald),
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) SystemNavigator.pop();
        },
        child: Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: bg,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: _searching
                ? TextField(
                    autofocus: true,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(color: ink),
                    decoration: const InputDecoration(
                      hintText: 'Поиск событий…',
                      border: InputBorder.none,
                    ),
                  )
                : const Text('Календарь', style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 20)),
            actions: [
              IconButton(
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _searchQuery = '';
                }),
                icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: ink),
              ),
              IconButton(
                onPressed: () => setState(() {
                  _viewMode = _viewMode == 'month' ? 'agenda' : 'month';
                }),
                icon: Icon(
                  _viewMode == 'month' ? Icons.view_agenda_outlined : Icons.calendar_month_rounded,
                  color: ink,
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  _focusedMonth = DateTime(now.year, now.month, 1);
                  _selectedDate = DateTime(now.year, now.month, now.day);
                }),
                icon: const Icon(Icons.today_rounded, color: emerald),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            elevation: 0,
            backgroundColor: emerald,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            onPressed: () => _openEventEditor(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Событие', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: SafeArea(
            child: _searching || _viewMode == 'agenda'
                ? ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
                    itemCount: searchMatches.length,
                    itemBuilder: (_, i) => _eventCard(searchMatches[i], card, ink, sub),
                  )
                : Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(22)),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  onPressed: () => setState(() {
                                    _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
                                  }),
                                  icon: const Icon(Icons.chevron_left_rounded, color: ink),
                                ),
                                Text(
                                  '${_monthNames[(_focusedMonth.month - 1) % 12]} ${_focusedMonth.year}',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink),
                                ),
                                IconButton(
                                  onPressed: () => setState(() {
                                    _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
                                  }),
                                  icon: const Icon(Icons.chevron_right_rounded, color: ink),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                for (var i = 0; i < 7; i++)
                                  Expanded(
                                    child: Center(
                                      child: Text(
                                        _weekDays[i],
                                        style: TextStyle(
                                          color: i >= 5 ? const Color(0xFFB3261E) : sub,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: leadingBlanks + daysInMonth,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 7,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 4,
                                childAspectRatio: 1.12,
                              ),
                              itemBuilder: (_, idx) {
                                if (idx < leadingBlanks) return const SizedBox.shrink();
                                final day = idx - leadingBlanks + 1;
                                final date = DateTime(_focusedMonth.year, _focusedMonth.month, day);
                                final isSel = _selectedDate.year == date.year &&
                                    _selectedDate.month == date.month &&
                                    _selectedDate.day == date.day;
                                final isToday = now.year == date.year &&
                                    now.month == date.month &&
                                    now.day == date.day;
                                final evs = _eventsForDay(date);

                                return GestureDetector(
                                  onTap: () => _onDayTapped(date),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isSel
                                          ? emerald
                                          : (isToday ? tint : Colors.transparent),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '$day',
                                          style: TextStyle(
                                            color: isSel ? Colors.white : (isToday ? emerald : ink),
                                            fontWeight: isSel || isToday ? FontWeight.w800 : FontWeight.w600,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        if (evs.isNotEmpty)
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              for (final e in evs.take(3))
                                                Container(
                                                  margin: const EdgeInsets.only(top: 2, left: 1, right: 1),
                                                  width: 4,
                                                  height: 4,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: isSel
                                                        ? Colors.white
                                                        : (_catColors[e.category] ?? emerald),
                                                  ),
                                                ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                        child: Row(
                          children: [
                            Text(
                              '${_selectedDate.day} ${_monthNames[(_selectedDate.month - 1) % 12]} ${_selectedDate.year}',
                              style: const TextStyle(color: sub, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                            const Spacer(),
                            Text(
                              '${dayEvents.length} событ.',
                              style: const TextStyle(color: sub, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: dayEvents.isEmpty
                            ? const Center(
                                child: Text('На этот день ничего не запланировано', style: TextStyle(color: sub, fontSize: 13.5)),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(16, 6, 16, 92),
                                itemCount: dayEvents.length,
                                itemBuilder: (_, i) => _eventCard(dayEvents[i], card, ink, sub),
                              ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _eventCard(CalendarNote ev, Color card, Color ink, Color sub) {
    final col = _catColors[ev.category] ?? const Color(0xFF0A6B4A);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(18)),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openEventEditor(existing: ev),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 38,
                  decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(99)),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ev.time, style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: 13)),
                    if (ev.endTime.isNotEmpty)
                      Text(ev.endTime, style: TextStyle(color: sub, fontSize: 11)),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ev.title, style: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
                      if (ev.note.isNotEmpty)
                        Text(ev.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: sub, fontSize: 12)),
                      if (ev.repeat != 'none')
                        Text(_repeatLabels[ev.repeat] ?? '', style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () async {
                    setState(() => _events.removeWhere((x) => x.id == ev.id));
                    await _saveEvents();
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: sub, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
