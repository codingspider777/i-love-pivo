import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/features/map/models/map_building.dart';
import 'package:salamanca/features/settings/providers/settings_providers.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/tasks/widgets/priority_chips.dart';
import 'package:salamanca/features/tasks/task_attachments.dart';
import 'package:salamanca/shared/widgets/app_choice_chip.dart';
import 'package:salamanca/shared/widgets/custom_text_field.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

/// Редактор задачи. Если [taskId] задан — редактирование, иначе создание.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({
    super.key,
    this.inSheet = false,
    this.onDismissProgress,
    this.taskId,
    this.initialDate,
    this.initialTitle,
    this.initialBuildingId,
  });

  final bool inSheet;
  final ValueChanged<double>? onDismissProgress;
  final String? taskId;
  final DateTime? initialDate;
  final String? initialTitle;
  final String? initialBuildingId;

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  final _dateCtrl = TextEditingController();
  final _timeCtrl = TextEditingController();

  late final AnimationController _slide = AnimationController(vsync: this)
    ..addListener(() => widget.onDismissProgress?.call(_slide.value));
  double _dragStartY = 0;
  bool _draggingKeyboard = false;
  bool _dismissing = false;

  Task? _existing;
  late DateTime _date;
  TimeOfDay? _time;
  TaskPriority _priority = TaskPriority.medium;
  int _categoryId = 1;
  String? _buildingId;
  bool _formatted = false;
  bool _saving = false;

  bool get _isEditing => widget.taskId != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final id = int.tryParse(widget.taskId!);
      _existing = ref.read(tasksProvider).where((t) => t.id == id).firstOrNull;
    }
    final task = _existing;
    _titleCtrl = TextEditingController(
      text: task?.title ?? widget.initialTitle,
    );
    _descCtrl = TextEditingController(text: task?.description);
    _date = task?.date ?? widget.initialDate ?? dateOnly(DateTime.now());
    _time = task?.time;
    _priority = task?.priority ?? TaskPriority.medium;
    _categoryId = task?.categoryId ?? 1;
    _buildingId = task?.buildingId ?? widget.initialBuildingId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_formatted) {
      _formatted = true;
      _syncDate();
      _syncTime();
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    super.dispose();
  }

  void _syncDate() => _dateCtrl.text = formatLongDate(
    _date,
    Localizations.localeOf(context).toString(),
  );

  void _syncTime() => _timeCtrl.text = _time?.format(context) ?? '';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: kFirstDay,
      lastDate: kLastDay,
    );
    if (picked != null && mounted) {
      _date = dateOnly(picked);
      _syncDate();
      setState(() {});
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      _time = picked;
      _syncTime();
      setState(() {});
    }
  }

  Future<void> _pickBuilding() async {
    final q = _buildingId == null
        ? ''
        : '&building=${Uri.encodeComponent(_buildingId!)}';
    final id = await context.push<String>('/map?select=1$q');
    if (id != null && mounted) setState(() => _buildingId = id);
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final actions = ref.read(tasksActionsProvider);
    final title = _titleCtrl.text.trim();
    final description = _descCtrl.text.trim();
    final existing = _existing;

    try {
      if (existing != null) {
        await actions.update(
          existing.copyWith(
            title: title,
            description: description,
            date: _date,
            time: _time,
            clearTime: _time == null,
            priority: _priority,
            categoryId: _categoryId,
            buildingId: _buildingId,
            clearBuilding: _buildingId == null,
          ),
        );
      } else {
        await actions.add(
          Task(
            id: 0,
            title: title,
            description: description,
            date: _date,
            time: _time,
            priority: _priority,
            categoryId: _categoryId,
            buildingId: _buildingId,
          ),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить задачу')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить задачу?'),
        content: const Text('Это действие нельзя отменить.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final taskId = _existing!.id;
      await ref.read(tasksActionsProvider).remove(taskId);
      await discardTaskAttachments(taskId);
      if (mounted) Navigator.of(context).pop();
    }
  }

  String? _validateDate(String? _) {
    if (!_isEditing && _date.isBefore(dateOnly(DateTime.now()))) {
      return 'Дата не может быть в прошлом';
    }
    return null;
  }

  String? _validateTime(String? _) {
    final time = _time;
    if (time == null || _isEditing) return null;
    final now = DateTime.now();
    final isToday = _date == dateOnly(now);
    if (isToday && time.hour * 60 + time.minute < now.hour * 60 + now.minute) {
      return 'Это время уже прошло';
    }
    return null;
  }

  void _settleDrag(DragEndDetails? details) async {
    final velocity = details?.primaryVelocity ?? 0;
    final dismiss =
        details != null &&
        (velocity > 650 || (_slide.value > .15 && velocity > -350));
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!dismiss) {
      await _slide.animateTo(
        0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 295),
        curve: const Cubic(.2, .85, .3, 1.035),
      );
      return;
    }

    setState(() => _dismissing = true);
    FocusScope.of(context).unfocus();
    await _slide.animateTo(
      1,
      duration: reduceMotion
          ? Duration.zero
          : Duration(milliseconds: velocity > 650 ? 105 : 260),
      curve: velocity > 650
          ? Curves.easeOutCubic
          : const Cubic(.2, .85, .3, 1.035),
    );
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      _slide.value = 0;
      setState(() => _dismissing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isEditing && _existing == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Задача не найдена')),
      );
    }

    final theme = Theme.of(context);
    final categories = ref.watch(categoriesProvider);

    final appBar = AppBar(
      backgroundColor: widget.inSheet ? Colors.transparent : null,
      leading: IconButton(
        tooltip: 'Назад',
        icon: Icon(
          widget.inSheet ? Icons.close : Icons.arrow_back_ios_new_rounded,
          size: 20,
        ),
        onPressed: () => Navigator.of(context).pop(),
      ),
      titleSpacing: 0,
      title: Text(_isEditing ? 'Редактирование' : 'Новая задача'),
      bottom: _isEditing
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(18),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
      actions: [
        if (_isEditing)
          IconButton(
            tooltip: 'Удалить',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
      ],
    );

    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final editor = Scaffold(
      backgroundColor: widget.inSheet ? Colors.transparent : null,
      appBar: _isEditing
          ? appBar
          : PreferredSize(
              preferredSize: appBar.preferredSize,
              child: GestureDetector(
                key: const ValueKey('new-task-drag-handle'),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onVerticalDragStart: _saving || _dismissing
                    ? null
                    : (details) {
                        _draggingKeyboard = keyboardVisible;
                        if (_draggingKeyboard) {
                          FocusScope.of(context).unfocus();
                          return;
                        }
                        _slide.stop();
                        _dragStartY =
                            details.globalPosition.dy -
                            _slide.value * MediaQuery.sizeOf(context).height;
                      },
                onVerticalDragUpdate: _saving || _dismissing
                    ? null
                    : (details) {
                        if (_draggingKeyboard) return;
                        _slide.value =
                            ((details.globalPosition.dy - _dragStartY) /
                                    MediaQuery.sizeOf(context).height)
                                .clamp(0, 1);
                      },
                onVerticalDragEnd: _saving || _dismissing
                    ? null
                    : (details) {
                        if (!_draggingKeyboard) _settleDrag(details);
                      },
                onVerticalDragCancel: _saving || _dismissing
                    ? null
                    : () => _settleDrag(null),
                child: appBar,
              ),
            ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CustomTextField(
                controller: _titleCtrl,
                label: 'Название *',
                hint: 'Например: сдать лабораторную',
                maxLength: 100,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return 'Введите название задачи';
                  if (text.length < 3) return 'Минимум 3 символа';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _descCtrl,
                label: 'Описание',
                maxLength: 500,
                minLines: 3,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _dateCtrl,
                label: 'Дата *',
                readOnly: true,
                onTap: _pickDate,
                prefixIcon: const Icon(Icons.event),
                validator: _validateDate,
              ),
              if (!_isEditing)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (label, days) in const [
                      ('Сегодня', 0),
                      ('Завтра', 1),
                    ])
                      ActionChip(
                        label: Text(label),
                        onPressed: () {
                          final now = DateTime.now();
                          setState(
                            () => _date = DateTime(
                              now.year,
                              now.month,
                              now.day + days,
                            ),
                          );
                          _syncDate();
                        },
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _timeCtrl,
                label: 'Время (необязательно)',
                hint: 'Не задано',
                readOnly: true,
                onTap: _pickTime,
                prefixIcon: const Icon(Icons.schedule),
                suffixIcon: _time == null
                    ? null
                    : IconButton(
                        tooltip: 'Убрать время',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _time = null;
                          _syncTime();
                          setState(() {});
                        },
                      ),
                validator: _validateTime,
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text(
                  'Место (необязательно)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickBuilding,
                child: InputDecorator(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.place_outlined),
                    suffixIcon: _buildingId == null
                        ? const Icon(Icons.chevron_right)
                        : IconButton(
                            tooltip: 'Убрать место',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _buildingId = null),
                          ),
                  ),
                  child: Text(
                    _buildingId == null
                        ? 'Не выбрано'
                        : (ref
                                  .watch(buildingByIdProvider(_buildingId!))
                                  ?.name ??
                              'Здание'),
                    style: _buildingId == null
                        ? TextStyle(color: theme.colorScheme.onSurfaceVariant)
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'Приоритет',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              PriorityChips(
                value: _priority,
                onChanged: (p) => setState(() => _priority = p),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'Категория',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in categories)
                    AppChoiceChip(
                      label: c.name,
                      icon: c.icon,
                      selected: c.id == _categoryId,
                      onSelected: (_) => setState(() => _categoryId = c.id),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Сохранить'),
          ),
        ),
      ),
    );

    final panel = widget.inSheet
        ? ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: GlassPanel(radius: 30, child: editor),
          )
        : editor;
    if (_isEditing) return panel;
    return AnimatedBuilder(
      animation: _slide,
      child: IgnorePointer(ignoring: _dismissing, child: panel),
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _slide.value * MediaQuery.sizeOf(context).height),
        child: child,
      ),
    );
  }
}
