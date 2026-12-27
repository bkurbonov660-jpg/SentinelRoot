import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_state.dart';
import 'main.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'theme.dart';

// Реалистичный светлый «Календарь» — настоящее прикрытие с локальными заметками!
// Открывается на ТЕКУЩЕМ месяце. Скрытый вход: 3 нажатия на 5 февраля за 3 секунды.
class DecoyCalendarPage extends StatefulWidget {
  const DecoyCalendarPage({super.key});

  @override
  State<DecoyCalendarPage> createState() => _DecoyCalendarPageState();
}

class _DecoyCalendarPageState extends State<DecoyCalendarPage> {
  static const _notesKey = 'decoy_calendar_notes_v1';

  late DateTime _focusedMonth;
  late DateTime _selectedDate;
  List<CalendarNote> _userNotes = [];

  int _feb5TapCount = 0;
  DateTime? _firstFeb5TapTime;
  int _failedPinAttempts = 0;

  static const List<String> _monthNames = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];

  static const List<String> _weekDays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Открываем ТЕКУЩИЙ месяц (не выдаём февраль!)
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDate = DateTime(now.year, now.month, now.day);
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is List && mounted) {
        setState(() {
          _userNotes = list
              .whereType<Map>()
              .map((e) => CalendarNote.fromJson(e))
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _saveNotes() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _notesKey,
      jsonEncode(_userNotes.map((e) => e.toJson()).toList()),
    );
  }

  List<CalendarNote> _notesForDay(DateTime d) {
    final key = dateKeyFromDate(d);
    final custom = _userNotes.where((n) => n.dateKey == key).toList();
    if (custom.isNotEmpty) return custom;
    final seed = d.day % 4;
    if (seed == 0) {
      return [
        CalendarNote(id: 's1', dateKey: key, time: '10:00', title: 'Планёрка с командой', note: 'Онлайн-встреча'),
        CalendarNote(id: 's2', dateKey: key, time: '18:30', title: 'Покупки / продукты', note: 'Список в заметках'),
      ];
    } else if (seed == 2) {
      return [
        CalendarNote(id: 's3', dateKey: key, time: '14:00', title: 'Рабочий созвон', note: 'Повестка дня'),
      ];
    }
    return const [];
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

  Future<void> _addEventDialog() async {
    final titleCtl = TextEditingController();
    final noteCtl = TextEditingController();
    var pickedTime = const TimeOfDay(hour: 12, minute: 0);
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            backgroundColor: SColor.calSurface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text(
              'Новое событие',
              style: TextStyle(color: SColor.calInk, fontWeight: FontWeight.w700),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtl,
                  style: const TextStyle(color: SColor.calInk),
                  decoration: const InputDecoration(
                    labelText: 'Название',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtl,
                  style: const TextStyle(color: SColor.calInk),
                  decoration: const InputDecoration(
                    labelText: 'Заметка (необязательно)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final t = await showTimePicker(context: ctx, initialTime: pickedTime);
                    if (t != null) setS(() => pickedTime = t);
                  },
                  icon: const Icon(Icons.access_time, size: 18),
                  label: Text('${pad2(pickedTime.hour)}:${pad2(pickedTime.minute)}'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () async {
                  final title = titleCtl.text.trim();
                  if (title.isEmpty) return;
                  final entry = CalendarNote(
                    id: DateTime.now().microsecondsSinceEpoch.toString(),
                    dateKey: dateKeyFromDate(_selectedDate),
                    time: '${pad2(pickedTime.hour)}:${pad2(pickedTime.minute)}',
                    title: title,
                    note: noteCtl.text.trim(),
                  );
                  setState(() => _userNotes.add(entry));
                  await _saveNotes();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                style: FilledButton.styleFrom(backgroundColor: SColor.calBlue),
                child: const Text('Сохранить'),
              ),
            ],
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
        barrierDismissible: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            backgroundColor: SColor.calSurface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text(
              'Синхронизация CalDAV',
              style: TextStyle(color: SColor.calInk, fontWeight: FontWeight.w700, fontSize: 17),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Укажите ключ сервера для обновления расписания:',
                  style: TextStyle(color: SColor.calSub, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  style: const TextStyle(
                    color: SColor.calInk,
                    fontSize: 20,
                    letterSpacing: 6,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: '••••',
                    errorText: errorMsg,
                    filled: true,
                    fillColor: SColor.calBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: SColor.calBorder),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Отмена', style: TextStyle(color: SColor.calSub)),
              ),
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
                      MaterialPageRoute(builder: (_) => const AstralCommandShell()),
                    );
                  } else if (res == 'DURESS') {
                    // При Duress PIN тихо чистим цели и ОСТАЁМСЯ в обычном календаре!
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
                        // Не раскрываем, сколько попыток осталось
                        errorMsg = 'Неверный ключ сервера';
                      });
                    }
                  }
                },
                style: FilledButton.styleFrom(backgroundColor: SColor.calBlue),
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
    final daysInMonth = DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month);
    final firstDay = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final leadingBlanks = firstDay.weekday - 1;
    final notes = _notesForDay(_selectedDate);

    return Theme(
      data: ThemeData.light(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: SColor.calBg,
        colorScheme: ColorScheme.fromSeed(seedColor: SColor.calBlue),
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) SystemNavigator.pop();
        },
        child: Scaffold(
          backgroundColor: SColor.calBg,
          appBar: AppBar(
            backgroundColor: SColor.calSurface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: const Text(
              'Календарь',
              style: TextStyle(color: SColor.calInk, fontWeight: FontWeight.w700, fontSize: 19),
            ),
            actions: [
              IconButton(
                tooltip: 'Сегодня',
                onPressed: () {
                  setState(() {
                    _focusedMonth = DateTime(now.year, now.month, 1);
                    _selectedDate = DateTime(now.year, now.month, now.day);
                  });
                },
                icon: const Icon(Icons.today_rounded, color: SColor.calBlue),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            backgroundColor: SColor.calBlue,
            foregroundColor: Colors.white,
            onPressed: _addEventDialog,
            child: const Icon(Icons.add_rounded),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: SColor.calSurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: SColor.calBorder),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            onPressed: () => setState(() {
                              _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
                            }),
                            icon: const Icon(Icons.chevron_left_rounded, color: SColor.calInk),
                          ),
                          Text(
                            '${_monthNames[(_focusedMonth.month - 1) % 12]} ${_focusedMonth.year}',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: SColor.calInk,
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
                            }),
                            icon: const Icon(Icons.chevron_right_rounded, color: SColor.calInk),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0; i < _weekDays.length; i++)
                            Expanded(
                              child: Center(
                                child: Text(
                                  _weekDays[i],
                                  style: TextStyle(
                                    color: i >= 5 ? const Color(0xFFDC2626) : SColor.calSub,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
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
                          childAspectRatio: 1.15,
                        ),
                        itemBuilder: (_, idx) {
                          if (idx < leadingBlanks) return const SizedBox.shrink();
                          final day = idx - leadingBlanks + 1;
                          final date = DateTime(_focusedMonth.year, _focusedMonth.month, day);
                          final isSelected = _selectedDate.year == date.year &&
                              _selectedDate.month == date.month &&
                              _selectedDate.day == date.day;
                          final isToday = now.year == date.year &&
                              now.month == date.month &&
                              now.day == date.day;
                          final hasUserNote = _userNotes.any((n) => n.dateKey == dateKeyFromDate(date));

                          return GestureDetector(
                            onTap: () => _onDayTapped(date),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? SColor.calBlue
                                    : (isToday ? SColor.calBlue.withValues(alpha: 0.12) : Colors.transparent),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$day',
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : (isToday ? SColor.calBlue : SColor.calInk),
                                      fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  if (hasUserNote)
                                    Container(
                                      margin: const EdgeInsets.only(top: 2),
                                      width: 4,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isSelected ? Colors.white : SColor.calBlue,
                                      ),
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
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  child: Row(
                    children: [
                      Text(
                        '${_selectedDate.day} ${_monthNames[(_selectedDate.month - 1) % 12]} ${_selectedDate.year}',
                        style: const TextStyle(
                          color: SColor.calSub,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: notes.isEmpty
                      ? const Center(
                          child: Text(
                            'Нет запланированных событий',
                            style: TextStyle(color: SColor.calSub, fontSize: 13),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                          itemCount: notes.length,
                          itemBuilder: (_, i) {
                            final ev = notes[i];
                            final isCustom = _userNotes.any((u) => u.id == ev.id);
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: SColor.calSurface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: SColor.calBorder),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: SColor.calBlue.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      ev.time,
                                      style: const TextStyle(
                                        color: SColor.calBlue,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ev.title,
                                          style: const TextStyle(
                                            color: SColor.calInk,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        if (ev.note.isNotEmpty)
                                          Text(
                                            ev.note,
                                            style: const TextStyle(color: SColor.calSub, fontSize: 12),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (isCustom)
                                    IconButton(
                                      onPressed: () async {
                                        setState(() => _userNotes.removeWhere((u) => u.id == ev.id));
                                        await _saveNotes();
                                      },
                                      icon: const Icon(Icons.delete_outline_rounded, color: SColor.calSub, size: 20),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
