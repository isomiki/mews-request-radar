import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../state/app_state.dart';

class SimulationScreen extends StatefulWidget {
  const SimulationScreen({super.key});

  @override
  State<SimulationScreen> createState() => _SimulationScreenState();
}

class _SimulationScreenState extends State<SimulationScreen> {
  // Form state for "add reservation"
  String _room = AppConfig.demoRooms.first;
  TimeOfDay _arrival = const TimeOfDay(hour: 14, minute: 0);
  final _textController = TextEditingController();
  bool _submitting = false;

  // Local slider value (in minutes since midnight). Synced with app.sim
  // unless the user is dragging.
  double _localSliderMinutes = 7 * 60.0;
  bool _draggingSlider = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  String _hhmm(int totalMinutes) {
    final m = totalMinutes.clamp(0, 1439);
    final h = (m ~/ 60).toString().padLeft(2, '0');
    final mm = (m % 60).toString().padLeft(2, '0');
    return '$h:$mm';
  }

  Future<void> _setSimMinutes(BuildContext context, int totalMinutes) async {
    final app = context.read<AppState>();
    try {
      await app.api.setSimTime(_hhmm(totalMinutes));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to set sim time: $e')));
    }
  }

  Future<void> _submit(BuildContext context) async {
    final app = context.read<AppState>();
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await app.api.createRequest(
        room: _room,
        arrivalToday:
            '${_arrival.hour.toString().padLeft(2, '0')}:'
            '${_arrival.minute.toString().padLeft(2, '0')}',
        text: text,
      );
      _textController.clear();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Reservation added.')));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, app, _) {
        final sim = app.sim;
        // Keep slider in sync with backend unless the user is mid-drag.
        if (sim != null && !_draggingSlider) {
          final d = DateTime.fromMillisecondsSinceEpoch(sim.simNowMs);
          _localSliderMinutes = (d.hour * 60 + d.minute).toDouble();
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Simulation')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Sim clock card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Simulated time',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const Spacer(),
                          if (sim != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: sim.paused
                                    ? Colors.grey.shade300
                                    : Colors.green.shade100,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                sim.paused ? 'PAUSED' : 'RUNNING',
                                style: TextStyle(
                                  color: sim.paused
                                      ? Colors.grey.shade800
                                      : Colors.green.shade900,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sim?.simNowHhmm ?? '\u2014\u2014:\u2014\u2014',
                        style: const TextStyle(
                          fontSize: 56,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Slider(
                        value: _localSliderMinutes,
                        min: 0,
                        max: 1439,
                        divisions: 1439,
                        label: _hhmm(_localSliderMinutes.round()),
                        onChangeStart: (_) {
                          setState(() => _draggingSlider = true);
                        },
                        onChanged: (v) {
                          setState(() => _localSliderMinutes = v);
                        },
                        onChangeEnd: (v) async {
                          setState(() => _draggingSlider = false);
                          await _setSimMinutes(context, v.round());
                        },
                      ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Back 1 minute',
                            icon: const Icon(Icons.chevron_left),
                            onPressed: () async {
                              final next = (_localSliderMinutes.round() - 1)
                                  .clamp(0, 1439);
                              setState(
                                () => _localSliderMinutes = next.toDouble(),
                              );
                              await _setSimMinutes(context, next);
                            },
                          ),
                          IconButton(
                            tooltip: 'Forward 1 minute',
                            icon: const Icon(Icons.chevron_right),
                            onPressed: () async {
                              final next = (_localSliderMinutes.round() + 1)
                                  .clamp(0, 1439);
                              setState(
                                () => _localSliderMinutes = next.toDouble(),
                              );
                              await _setSimMinutes(context, next);
                            },
                          ),
                          const Spacer(),
                          if (sim != null)
                            FilledButton.icon(
                              icon: Icon(
                                sim.paused ? Icons.play_arrow : Icons.pause,
                              ),
                              label: Text(sim.paused ? 'Play' : 'Pause'),
                              onPressed: () async {
                                if (sim.paused) {
                                  await app.api.simPlay();
                                } else {
                                  await app.api.simPause();
                                }
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Add reservation card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add reservation',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _room,
                              decoration: const InputDecoration(
                                labelText: 'Room',
                              ),
                              items: AppConfig.demoRooms
                                  .map(
                                    (r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(r),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _room = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _arrival,
                                  builder: (ctx, child) => MediaQuery(
                                    data: MediaQuery.of(
                                      ctx,
                                    ).copyWith(alwaysUse24HourFormat: true),
                                    child: child!,
                                  ),
                                );
                                if (picked != null) {
                                  setState(() => _arrival = picked);
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Arrival (today)',
                                ),
                                child: Text(
                                  '${_arrival.hour.toString().padLeft(2, '0')}:'
                                  '${_arrival.minute.toString().padLeft(2, '0')}',
                                  style: const TextStyle(fontSize: 16),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _textController,
                        decoration: const InputDecoration(
                          labelText: 'Request',
                          hintText:
                              'e.g. Severe shellfish allergy \u2014 brief F&B',
                          border: OutlineInputBorder(),
                        ),
                        minLines: 2,
                        maxLines: 4,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          icon: _submitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.add),
                          label: Text(_submitting ? 'Adding\u2026' : 'Add'),
                          onPressed: _submitting
                              ? null
                              : () => _submit(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
